import 'dart:io';

import 'package:drift/backends.dart';
import 'package:drift/drift.dart' show OpeningDetails;
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../recovery_snapshot.dart';

/// 离线缓存的本地数据库（schema v1）。
///
/// 只承载「可重建的缓存」：词表、词条正文、短文索引、媒体登记、章节登记、
/// 缓存选择。用户进度与设置仍在 `shared_preferences`（见
/// `docs/offline-cache-plan.md` §3.2），DB 打不开就当缓存未命中回源网络。
///
/// ## 为什么是手写 SQL 而不是 drift 代码生成
///
/// 本仓的依赖组合受一条硬约束限制：**构建期不得联网**。drift 从 2.32.0 起改为
/// 依赖 `sqlite3 3.x`，后者用构建期 hooks 从 GitHub Releases 下载预编译原生库；
/// 因此这里固定 `drift 2.31.0`（最后一条 `sqlite3 ^2.6.0` 分支）。
/// 而 `drift_dev` 只有 ≤2.31.0 才不要求 `sqlite3 ^3.0.0`，2.31.0 又与工作区的
/// `analyzer 13.3.0`（freezed 4.x 要求）和 `melos`（要求 `cli_util ^0.5`）冲突：
///
/// ```text
/// Because drift_dev 2.31.0 depends on cli_util ^0.4.0 ...
/// And because melos 8.10.1 depends on cli_util >=0.5.0 <0.7.0 ...
/// ```
///
/// 所以 v1 用「drift 的 QueryExecutor + 手写 DDL」承载 schema：保留 `NativeDatabase`
/// （测试用内存库）与 `driftDatabase`（宿主用文件库）的跨平台能力，schema 与
/// 文档 §4 的 SQL 逐字对应；等 `sqlite3 3.x` 的 hooks 依赖可接受时再补上代码生成，
/// 生成物会落在同一批表名/列名上，不需要迁移。
class CacheDatabase {
  CacheDatabase(this._executor);

  /// 内存库，仅供测试与一次性统计使用。
  CacheDatabase.memory() : this(NativeDatabase.memory());

  /// 打开持久隐藏根目录下 `offline/offline.sqlite`。
  ///
  /// 该根由 [persistentRootDirectory] 提供（`<Documents>/.word-atlas`）：
  /// 桌面端 app 删除后离线库保留，重装可直接复用；移动端仍在沙盒内。
  /// 目录与 `books-cache/` 平级、独立成根，避免被 `CachedBooksSource.clearCache`
  /// 整删（见方案 §3.4）。宿主 DI 注册在 P2 落地，本批次只提供工厂。
  factory CacheDatabase.open({
    String fileName = 'offline.sqlite',
    Future<Directory> Function()? rootDirectory,
  }) {
    return CacheDatabase(
      driftDatabase(
        name: fileName,
        native: DriftNativeOptions(
          databaseDirectory: () async {
            final root = await (rootDirectory ?? persistentRootDirectory)();
            final dir = Directory(
              '${root.path}${Platform.pathSeparator}offline',
            );
            if (!dir.existsSync()) await dir.create(recursive: true);
            return dir;
          },
        ),
      ),
    );
  }

  /// 当前 schema 版本；与 `PRAGMA user_version` 一致。
  static const int schemaVersion = 1;

  /// 表名（与文档 §4 一致）。
  static const String metaTable = 'meta';
  static const String datasetTable = 'dataset';
  static const String wordTable = 'word';
  static const String entryTable = 'entry';
  static const String mediaTable = 'media';
  static const String readingTable = 'reading';
  static const String bookChapterTable = 'book_chapter';
  static const String cacheSelectionTable = 'cache_selection';

  /// v1 全部表名，顺序与建表顺序一致。
  static const List<String> tables = <String>[
    metaTable,
    datasetTable,
    wordTable,
    entryTable,
    mediaTable,
    readingTable,
    bookChapterTable,
    cacheSelectionTable,
  ];

  /// v1 索引名。
  static const List<String> indexes = <String>[
    'idx_word_cefr',
    'idx_word_ord',
    'idx_entry_chunk',
    'idx_media_kind_used',
  ];

  /// 建表 / 建索引语句（幂等，逐字对应文档 §4）。
  ///
  /// 时间字段统一 epoch 毫秒 INTEGER。
  static const List<String> createStatements = <String>[
    'CREATE TABLE IF NOT EXISTS $metaTable ('
        'key TEXT PRIMARY KEY, '
        'value TEXT NOT NULL)',
    'CREATE TABLE IF NOT EXISTS $datasetTable ('
        'id TEXT PRIMARY KEY, '
        'name TEXT NOT NULL, '
        'word_count INTEGER NOT NULL, '
        'chunk_size INTEGER NOT NULL, '
        'cefr_table TEXT NOT NULL, '
        'topics TEXT NOT NULL, '
        'license TEXT, '
        'fetched_at INTEGER NOT NULL)',
    'CREATE TABLE IF NOT EXISTS $wordTable ('
        'dataset_id TEXT NOT NULL REFERENCES $datasetTable(id) ON DELETE CASCADE, '
        'id TEXT NOT NULL, '
        'word TEXT NOT NULL, '
        'zh TEXT NOT NULL, '
        'ipa TEXT NOT NULL, '
        'cefr INTEGER NOT NULL, '
        'topic INTEGER NOT NULL, '
        'media INTEGER NOT NULL, '
        'ord INTEGER NOT NULL, '
        'PRIMARY KEY (dataset_id, id))',
    'CREATE INDEX IF NOT EXISTS idx_word_cefr ON $wordTable(dataset_id, cefr)',
    'CREATE INDEX IF NOT EXISTS idx_word_ord ON $wordTable(dataset_id, ord)',
    'CREATE TABLE IF NOT EXISTS $entryTable ('
        'dataset_id TEXT NOT NULL, '
        'word_id TEXT NOT NULL, '
        'chunk INTEGER NOT NULL, '
        'payload TEXT NOT NULL, '
        'cached_at INTEGER NOT NULL, '
        'PRIMARY KEY (dataset_id, word_id))',
    'CREATE INDEX IF NOT EXISTS idx_entry_chunk ON $entryTable(dataset_id, chunk)',
    'CREATE TABLE IF NOT EXISTS $mediaTable ('
        'word_id TEXT NOT NULL, '
        'kind TEXT NOT NULL, '
        'rel_path TEXT NOT NULL, '
        'bytes INTEGER NOT NULL, '
        'cached_at INTEGER NOT NULL, '
        'last_used INTEGER NOT NULL, '
        'PRIMARY KEY (word_id, kind))',
    'CREATE INDEX IF NOT EXISTS idx_media_kind_used ON $mediaTable(kind, last_used)',
    'CREATE TABLE IF NOT EXISTS $readingTable ('
        'id TEXT PRIMARY KEY, '
        'title TEXT NOT NULL, '
        'title_zh TEXT NOT NULL, '
        'topic TEXT NOT NULL, '
        'cefr INTEGER NOT NULL, '
        'word_ids TEXT NOT NULL, '
        'payload TEXT, '
        'cached_at INTEGER)',
    'CREATE TABLE IF NOT EXISTS $bookChapterTable ('
        'book_id TEXT NOT NULL, '
        'chapter INTEGER NOT NULL, '
        'bytes INTEGER NOT NULL DEFAULT 0, '
        'cached_at INTEGER NOT NULL, '
        'PRIMARY KEY (book_id, chapter))',
    'CREATE TABLE IF NOT EXISTS $cacheSelectionTable ('
        'dataset_id TEXT NOT NULL, '
        'cefr INTEGER NOT NULL, '
        'enabled INTEGER NOT NULL, '
        'PRIMARY KEY (dataset_id, cefr))',
  ];

  final QueryExecutor _executor;
  final _CacheSchemaUser _user = _CacheSchemaUser();
  bool _opened = false;

  /// 底层执行器；DAO 用它发 SQL。
  QueryExecutor get executor => _executor;

  /// 打开连接并按需建表；重复调用无副作用。
  Future<void> ensureOpen() async {
    if (_opened) return;
    await _executor.ensureOpen(_user);
    _opened = true;
  }

  /// `PRAGMA user_version`，用于验证 schema 版本。
  Future<int> userVersion() async {
    await ensureOpen();
    final rows = await _executor.runSelect('PRAGMA user_version', const []);
    final value = rows.isEmpty ? null : rows.first.values.first;
    return (value as num?)?.toInt() ?? 0;
  }

  /// 开启一个已 ensureOpen 的事务执行器；调用方负责 `send()` / `rollback()`。
  Future<TransactionExecutor> beginTransaction() async {
    await ensureOpen();
    final tx = _executor.beginTransaction();
    await tx.ensureOpen(_user);
    return tx;
  }

  Future<void> close() async {
    await _executor.close();
    _opened = false;
  }
}

class _CacheSchemaUser implements QueryExecutorUser {
  @override
  int get schemaVersion => CacheDatabase.schemaVersion;

  @override
  Future<void> beforeOpen(QueryExecutor executor, OpeningDetails details) async {
    // drift 传给 beforeOpen 的是 _BeforeOpeningExecutor：必须先 ensureOpen
    // 才能发语句（drift 的 Migrator 内部也是这么做的）。
    await executor.ensureOpen(this);
    for (final statement in CacheDatabase.createStatements) {
      await executor.runCustom(statement);
    }
    await executor.runCustom(
      'INSERT INTO ${CacheDatabase.metaTable} (key, value) VALUES (?, ?) '
      'ON CONFLICT(key) DO UPDATE SET value = excluded.value',
      <Object?>['schema_version', '${CacheDatabase.schemaVersion}'],
    );
    await executor.runCustom(
      'INSERT INTO ${CacheDatabase.metaTable} (key, value) VALUES (?, ?) '
      'ON CONFLICT(key) DO NOTHING',
      <Object?>['created_at', '${DateTime.now().millisecondsSinceEpoch}'],
    );
  }
}
