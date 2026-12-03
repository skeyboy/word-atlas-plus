import 'package:drift/backends.dart';
import 'package:word_atlas_core/core.dart';

import 'cache_database.dart';
import 'cache_rows.dart';

/// 离线缓存的轻量 DAO：只有 SQL，没有 UI、没有网络。
///
/// 设计约束（见 `docs/offline-cache-plan.md`）：
/// - **进度与设置不在这里**：`Progress` / `AppSettings` 继续留在
///   `shared_preferences`，本类只管可重建缓存。
/// - **媒体只登记不存二进制**：图片/音频落磁盘，`media` 表登记
///   `(word_id, kind) → rel_path + bytes + cached_at + last_used`；
///   [evictToLimit] 只删行并回传 `rel_path`，文件由调用方删。
/// - **授权红线**：任何 extras（paraphrase / confusables）写入前后都要过
///   `ContentPolicy.remoteCopyrightedEnabled`，未授权构建的 extras 必须为空。
class OfflineCacheStore {
  OfflineCacheStore(this._db, {bool Function()? copyrightGate})
      : remoteEnabled = copyrightGate ?? _contentPolicyGate;

  static bool _contentPolicyGate() => ContentPolicy.remoteCopyrightedEnabled;

  final CacheDatabase _db;

  /// 授权判定。默认读 [ContentPolicy.remoteCopyrightedEnabled]；
  /// 仅供测试覆盖（与 `RemoteParaphraseSource.remoteEnabled` 同一模式）。
  bool Function() remoteEnabled;

  // ---------------------------------------------------------------- dataset

  /// 写入 / 更新词库元信息（幂等）。
  Future<void> upsertDataset(DatasetRow row) async {
    await _db.ensureOpen();
    await _db.executor.runCustom(
      'INSERT INTO ${CacheDatabase.datasetTable} '
      '(id, name, word_count, chunk_size, cefr_table, topics, license, fetched_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(id) DO UPDATE SET '
      'name = excluded.name, word_count = excluded.word_count, '
      'chunk_size = excluded.chunk_size, cefr_table = excluded.cefr_table, '
      'topics = excluded.topics, license = excluded.license, '
      'fetched_at = excluded.fetched_at',
      <Object?>[
        row.id,
        row.name,
        row.wordCount,
        row.chunkSize,
        row.cefrTable,
        row.topics,
        row.license,
        row.fetchedAt,
      ],
    );
  }

  /// 读取词库元信息；没有则返回 null。
  Future<DatasetRow?> dataset(String id) async {
    await _db.ensureOpen();
    final rows = await _db.executor.runSelect(
      'SELECT id, name, word_count, chunk_size, cefr_table, topics, license, '
      'fetched_at FROM ${CacheDatabase.datasetTable} WHERE id = ?',
      <Object?>[id],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return DatasetRow(
      id: row['id']! as String,
      name: row['name']! as String,
      wordCount: _int(row['word_count']),
      chunkSize: _int(row['chunk_size']),
      cefrTable: row['cefr_table']! as String,
      topics: row['topics']! as String,
      license: row['license'] as String?,
      fetchedAt: _int(row['fetched_at']),
    );
  }

  // ------------------------------------------------------------------- word

  /// 批量写入词索引（单事务，重复导入幂等）。
  Future<void> putWords(String datasetId, List<WordRow> rows) async {
    if (rows.isEmpty) return;
    await _writeTransaction((tx) async {
      for (final row in rows) {
        await tx.runCustom(
          'INSERT INTO ${CacheDatabase.wordTable} '
          '(dataset_id, id, word, zh, ipa, cefr, topic, media, ord) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) '
          'ON CONFLICT(dataset_id, id) DO UPDATE SET '
          'word = excluded.word, zh = excluded.zh, ipa = excluded.ipa, '
          'cefr = excluded.cefr, topic = excluded.topic, '
          'media = excluded.media, ord = excluded.ord',
          <Object?>[
            datasetId,
            row.id,
            row.word,
            row.zh,
            row.ipa,
            row.cefr,
            row.topic,
            row.media,
            row.ord,
          ],
        );
      }
    });
  }

  /// 按 `ord` 升序读取词索引；[cefrLevels] 非空时只返回对应等级。
  Future<List<WordRow>> words({
    required String datasetId,
    List<int>? cefrLevels,
  }) async {
    await _db.ensureOpen();
    final levels = cefrLevels;
    final where = StringBuffer('WHERE dataset_id = ?');
    final args = <Object?>[datasetId];
    if (levels != null && levels.isNotEmpty) {
      where.write(' AND cefr IN (${List<String>.filled(levels.length, '?').join(', ')})');
      args.addAll(levels);
    }
    final rows = await _db.executor.runSelect(
      'SELECT id, word, zh, ipa, cefr, topic, media, ord '
      'FROM ${CacheDatabase.wordTable} $where ORDER BY ord ASC, id ASC',
      args,
    );
    return <WordRow>[
      for (final row in rows)
        WordRow(
          id: row['id']! as String,
          word: row['word']! as String,
          zh: row['zh']! as String,
          ipa: row['ipa']! as String,
          cefr: _int(row['cefr']),
          topic: _int(row['topic']),
          media: _int(row['media']),
          ord: _int(row['ord']),
        ),
    ];
  }

  // ------------------------------------------------------------------ entry

  /// 批量写入词条正文（一个 chunk，单事务）。
  ///
  /// [idToPayloadJson] 的值是 `WordEntry.toJson` 的原文，不做结构解析：
  /// 领域模型演进时无需二次迁移。
  Future<void> putEntries(
    String datasetId,
    int chunk,
    Map<String, String> idToPayloadJson,
  ) async {
    if (idToPayloadJson.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    await _writeTransaction((tx) async {
      for (final entry in idToPayloadJson.entries) {
        await tx.runCustom(
          'INSERT INTO ${CacheDatabase.entryTable} '
          '(dataset_id, word_id, chunk, payload, cached_at) '
          'VALUES (?, ?, ?, ?, ?) '
          'ON CONFLICT(dataset_id, word_id) DO UPDATE SET '
          'chunk = excluded.chunk, payload = excluded.payload, '
          'cached_at = excluded.cached_at',
          <Object?>[datasetId, entry.key, chunk, entry.value, now],
        );
      }
    });
  }

  /// 读取词条正文 JSON；没有则返回 null。
  Future<String?> entryPayload(String datasetId, String wordId) async {
    await _db.ensureOpen();
    final rows = await _db.executor.runSelect(
      'SELECT payload FROM ${CacheDatabase.entryTable} '
      'WHERE dataset_id = ? AND word_id = ?',
      <Object?>[datasetId, wordId],
    );
    if (rows.isEmpty) return null;
    return rows.first['payload'] as String?;
  }

  // ------------------------------------------------------------------ media

  /// 登记一个已落盘的媒体文件（幂等）。
  ///
  /// [relPath] 必须命中 [isValidMediaPath] 的白名单，否则抛 [ArgumentError]：
  /// 任何越出 `offline/` 根的路径都不允许进表。
  Future<void> registerMedia(
    String wordId,
    MediaKind kind,
    String relPath,
    int bytes,
    int now,
  ) async {
    if (wordId.isEmpty) {
      throw ArgumentError.value(wordId, 'wordId', '不能为空');
    }
    if (bytes < 0) {
      throw ArgumentError.value(bytes, 'bytes', '不能为负');
    }
    if (!isValidMediaPath(relPath, kind: kind)) {
      throw ArgumentError.value(relPath, 'relPath', '不在媒体路径白名单内');
    }
    await _db.ensureOpen();
    await _db.executor.runCustom(
      'INSERT INTO ${CacheDatabase.mediaTable} '
      '(word_id, kind, rel_path, bytes, cached_at, last_used) '
      'VALUES (?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(word_id, kind) DO UPDATE SET '
      'rel_path = excluded.rel_path, bytes = excluded.bytes, '
      'cached_at = excluded.cached_at, last_used = excluded.last_used',
      <Object?>[wordId, kind.name, relPath, bytes, now, now],
    );
  }

  /// 命中登记的媒体行；没有则返回 null。
  Future<MediaRow?> media(String wordId, MediaKind kind) async {
    await _db.ensureOpen();
    final rows = await _db.executor.runSelect(
      'SELECT word_id, kind, rel_path, bytes, cached_at, last_used '
      'FROM ${CacheDatabase.mediaTable} WHERE word_id = ? AND kind = ?',
      <Object?>[wordId, kind.name],
    );
    if (rows.isEmpty) return null;
    return _mediaRow(rows.first);
  }

  /// 媒体登记总字节数。
  Future<int> totalMediaBytes() async {
    await _db.ensureOpen();
    final rows = await _db.executor.runSelect(
      'SELECT COALESCE(SUM(bytes), 0) AS total '
      'FROM ${CacheDatabase.mediaTable}',
      const <Object?>[],
    );
    if (rows.isEmpty) return 0;
    return _int(rows.first['total']);
  }

  /// 按 `last_used` 升序淘汰到 [maxBytes] 以内。
  ///
  /// 只删 `media` 行，**不碰文件**：返回结果里的 [EvictionResult.removed]
  /// 带着 `rel_path`，调用方据此删除磁盘文件（删文件失败的行的处理由调用方决定，
  /// 典型做法是保留行等下次重试）。
  Future<EvictionResult> evictToLimit(int maxBytes) async {
    if (maxBytes < 0) {
      throw ArgumentError.value(maxBytes, 'maxBytes', '不能为负');
    }
    final total = await totalMediaBytes();
    if (total <= maxBytes) return EvictionResult.empty;

    await _db.ensureOpen();
    final rows = await _db.executor.runSelect(
      'SELECT word_id, kind, rel_path, bytes, cached_at, last_used '
      'FROM ${CacheDatabase.mediaTable} '
      'ORDER BY last_used ASC, cached_at ASC, word_id ASC',
      const <Object?>[],
    );

    final victims = <MediaRow>[];
    var freed = 0;
    for (final row in rows) {
      if (total - freed <= maxBytes) break;
      final media = _mediaRow(row);
      if (media.bytes <= 0) continue;
      victims.add(media);
      freed += media.bytes;
    }
    if (victims.isEmpty) return EvictionResult.empty;

    await _writeTransaction((tx) async {
      for (final victim in victims) {
        await tx.runDelete(
          'DELETE FROM ${CacheDatabase.mediaTable} '
          'WHERE word_id = ? AND kind = ?',
          <Object?>[victim.wordId, victim.kind],
        );
      }
    });
    return EvictionResult(bytesFreed: freed, removed: victims);
  }

  /// 媒体相对路径白名单（与 `BooksAssetCache.isValidAssetPath` 同一做法）。
  ///
  /// 允许：
  /// - `media/img/{id}.webp`、`media/thumb/{id}.webp`
  /// - `media/audio/{uk|us|ex|ex2}/{id}.mp3`
  ///
  /// 文件名只允许小写字母数字与 `-_.`，且必须以字母数字开头；任何 `..`、
  /// 绝对路径、反斜杠、大写字母一律拒绝。
  static bool isValidMediaPath(String relPath, {MediaKind? kind}) {
    if (relPath.isEmpty) return false;
    if (relPath.contains('..')) return false;
    if (relPath.contains(r'\')) return false;
    if (relPath.startsWith('/')) return false;
    if (!_mediaPathPattern.hasMatch(relPath)) return false;
    if (kind != null && !relPath.startsWith('${mediaDirectoryOf(kind)}/')) {
      return false;
    }
    return true;
  }

  // ----------------------------------------------------------------- extras

  /// 写入未授权私有数据（paraphrase / confusables）。
  ///
  /// 未授权构建直接抛 [StateError]，**不写任何行**；extras 存放于 `meta` 表的
  /// `extras:*` 键，不额外建表。
  Future<void> putExtras(ExtrasKind kind, String payloadJson) async {
    if (!remoteEnabled()) {
      throw StateError(
        '未授权构建不得写入 ${kind.name}'
        '（ContentPolicy.remoteCopyrightedEnabled == false）',
      );
    }
    await _db.ensureOpen();
    await _db.executor.runCustom(
      'INSERT INTO ${CacheDatabase.metaTable} (key, value) VALUES (?, ?) '
      'ON CONFLICT(key) DO UPDATE SET value = excluded.value',
      <Object?>[kind.metaKey, payloadJson],
    );
  }

  /// 读取 extras 原文；没有则返回 null。
  Future<String?> extrasPayload(ExtrasKind kind) async {
    await _db.ensureOpen();
    final rows = await _db.executor.runSelect(
      'SELECT value FROM ${CacheDatabase.metaTable} WHERE key = ?',
      <Object?>[kind.metaKey],
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  /// 启动时的防御式清理：未授权就把 extras 残留删干净，返回删除的行数；
  /// 已授权时返回 0 且不做任何写入。
  Future<int> purgeExtrasIfUnauthorized() async {
    if (remoteEnabled()) return 0;
    await _db.ensureOpen();
    return _db.executor.runDelete(
      'DELETE FROM ${CacheDatabase.metaTable} WHERE key LIKE ?',
      <Object?>['extras:%'],
    );
  }

  // ------------------------------------------------------------------ 维护

  /// 清空全部缓存数据（保留 schema）。
  Future<void> clear() async {
    await _writeTransaction((tx) async {
      for (final table in <String>[
        CacheDatabase.wordTable,
        CacheDatabase.entryTable,
        CacheDatabase.mediaTable,
        CacheDatabase.readingTable,
        CacheDatabase.bookChapterTable,
        CacheDatabase.cacheSelectionTable,
        CacheDatabase.datasetTable,
        CacheDatabase.metaTable,
      ]) {
        await tx.runCustom('DELETE FROM $table');
      }
      await tx.runCustom(
        'INSERT INTO ${CacheDatabase.metaTable} (key, value) VALUES (?, ?)',
        <Object?>['schema_version', '${CacheDatabase.schemaVersion}'],
      );
    });
  }

  /// 关闭连接。
  Future<void> close() => _db.close();

  // -------------------------------------------------------------- 内部实现

  static final RegExp _mediaPathPattern = RegExp(
    r'^media/(?:img|thumb)/[a-z0-9][a-z0-9._-]*\.webp$'
    r'|^media/audio/(?:uk|us|ex|ex2)/[a-z0-9][a-z0-9._-]*\.mp3$',
  );

  Future<T> _writeTransaction<T>(
    Future<T> Function(TransactionExecutor tx) action,
  ) async {
    await _db.ensureOpen();
    final tx = await _db.beginTransaction();
    try {
      final result = await action(tx);
      await tx.send();
      return result;
    } on Object {
      await tx.rollback();
      rethrow;
    }
  }

  static int _int(Object? value) => (value as num?)?.toInt() ?? 0;

  static MediaRow _mediaRow(Map<String, Object?> row) => MediaRow(
        wordId: row['word_id']! as String,
        kind: row['kind']! as String,
        relPath: row['rel_path']! as String,
        bytes: _int(row['bytes']),
        cachedAt: _int(row['cached_at']),
        lastUsed: _int(row['last_used']),
      );
}
