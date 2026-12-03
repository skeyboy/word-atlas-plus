/// 离线缓存的行模型（纯数据，无 drift 生成代码）。
///
/// 列名与 `docs/offline-cache-plan.md` §4 一一对应，时间字段统一 epoch 毫秒。
library;

/// 媒体类型，取值与 `media.kind` 列一致。
///
/// 位标记见 `MediaFlag`（1 插画 / 2 英音 / 4 美音 / 8 例句 / 16 第二例句）。
enum MediaKind {
  /// 词条插画 `media/img/{id}.webp`。
  img,

  /// 列表缩略图 `media/thumb/{id}.webp`。
  thumb,

  /// 单词英音 `media/audio/uk/{id}.mp3`。
  uk,

  /// 单词美音 `media/audio/us/{id}.mp3`。
  us,

  /// 例句朗读 `media/audio/ex/{id}.mp3`。
  ex,

  /// 第二例句朗读 `media/audio/ex2/{id}.mp3`。
  ex2;

  /// 从 `media.kind` 列值解析；未知值返回 null（表可能被更新版本写入）。
  static MediaKind? tryParse(String value) {
    for (final kind in MediaKind.values) {
      if (kind.name == value) return kind;
    }
    return null;
  }

  bool get isAudio => this == uk || this == us || this == ex || this == ex2;

  /// 相对 `offline/` 根的文件扩展名。
  String get extension => isAudio ? 'mp3' : 'webp';
}

/// 媒体文件所在的相对目录（不含文件名），相对 `offline/` 根。
String mediaDirectoryOf(MediaKind kind) =>
    kind.isAudio ? 'media/audio/${kind.name}' : 'media/${kind.name}';

/// 未授权私有数据（paraphrase / confusables），只允许写进 `meta` 表的
/// `extras:*` 键，未授权构建必须为空（方案 §9）。
enum ExtrasKind {
  /// `atlas/extras/paraphrase.json`。
  paraphrase,

  /// `atlas/extras/confusables.json`。
  confusables;

  String get metaKey => 'extras:$name';
}

/// `dataset` 表的一行。
class DatasetRow {
  const DatasetRow({
    required this.id,
    required this.name,
    required this.wordCount,
    required this.chunkSize,
    required this.cefrTable,
    required this.topics,
    required this.fetchedAt,
    this.license,
  });

  /// `word-atlas-open` / `word-atlas-private`，与进度键同一 id 空间。
  final String id;
  final String name;
  final int wordCount;
  final int chunkSize;

  /// JSON 原文，如 `["A1","A2","B1","B2","C1","C2"]`。
  final String cefrTable;

  /// JSON 原文（话题列表）。
  final String topics;
  final String? license;

  /// 拉取时间，epoch 毫秒（TTL 判定用）。
  final int fetchedAt;
}

/// `word` 表的一行（索引级，不含词条正文）。
class WordRow {
  const WordRow({
    required this.id,
    required this.word,
    required this.zh,
    required this.ipa,
    required this.cefr,
    required this.topic,
    required this.media,
    required this.ord,
  });

  final String id;
  final String word;
  final String zh;
  final String ipa;

  /// 0..5，对应 dataset.cefr_table 的下标。
  final int cefr;
  final int topic;

  /// `MediaFlag` 位标记。
  final int media;

  /// 词库内原始顺序（列表展示与稳定排序用）。
  final int ord;
}

/// `media` 表的一行（文件本体在磁盘，这里只登记）。
class MediaRow {
  const MediaRow({
    required this.wordId,
    required this.kind,
    required this.relPath,
    required this.bytes,
    required this.cachedAt,
    required this.lastUsed,
  });

  final String wordId;
  final String kind;

  /// 相对 `offline/` 根的路径，永不越出该根。
  final String relPath;
  final int bytes;
  final int cachedAt;
  final int lastUsed;
}

/// 容量淘汰的结果。
class EvictionResult {
  const EvictionResult({required this.bytesFreed, required this.removed});

  static const EvictionResult empty =
      EvictionResult(bytesFreed: 0, removed: <MediaRow>[]);

  /// 删掉的登记字节数（= 调用方需要删除的文件大小之和）。
  final int bytesFreed;

  /// 被删掉的行，调用方据此删除 `relPath` 指向的文件。
  final List<MediaRow> removed;

  bool get isEmpty => removed.isEmpty;
}
