import 'domain/atlas.dart';
import 'domain/books.dart';
import 'domain/confusables.dart';
import 'domain/paraphrase.dart';
import 'domain/progress.dart';
import 'domain/reading.dart';

/// 词库数据源端口（网络实现位于 word_atlas_network）。
abstract interface class AtlasSource {
  Future<AtlasInfo> loadIndex();
  Future<List<WordRef>> loadWordRefs();
  Future<List<WordEntry>> loadChunk(int chunkIndex);
  String imageUrl(String id, {bool thumb = false});
  String? audioUrl(String id, String kind, int mediaFlags);
}

/// 学习进度端口（本地实现位于 word_atlas_storage）。
abstract interface class ProgressStore {
  Progress get progress;
  AppSettings get settings;
  Future<void> saveProgress(Progress progress);
  Future<void> saveSettings(AppSettings settings);
  Future<void> clear();

  /// 导出当前词库的进度备份（单库格式）。
  String exportBackup();

  /// 导出全部已知词库的进度备份（分组格式，`progresses` 字段）。
  String exportAllBackups();

  /// 导入备份，兼容单库与分组两种格式；结构非法返回 false。
  bool importBackup(String json);

  /// 最近一次成功导入涉及的词库数：分组为词库个数，单库为 1，未导入为 0。
  int importedDatasetCount();
}

/// 本地私有词库原始 JSON 的存储端口（实现位于 storage）。
abstract interface class WordbookStore {
  Future<String?> read();
  Future<void> write(String json);
  Future<void> clear();
}

/// Books 缓存概览（章数与占用字节）。
class BooksCacheInfo {
  const BooksCacheInfo({required this.chapters, required this.bytes});

  final int chapters;
  final int bytes;

  static const BooksCacheInfo empty = BooksCacheInfo(chapters: 0, bytes: 0);
}

/// Books 数据源端口（领域模型由网络包转换）。
abstract interface class BooksSource {
  Future<BooksIndex> loadIndex();
  Future<Chapter> loadChapter(String bookId, int chapter);
  String coverUrl(String bookId, {bool thumb = false});
  String? audioUrl(String bookId, int chapter, String pid, {bool zh = false});

  /// 后台预取某一章；实现必须吞掉异常，不得影响阅读。
  Future<void> prefetch(String bookId, int chapter);

  /// 当前缓存概览。
  Future<BooksCacheInfo> cacheInfo();

  /// 清空缓存（内存 + 磁盘）。
  Future<void> clearCache();
}

/// Reading 数据源端口（领域模型由网络包转换）。
abstract interface class ReadingSource {
  Future<List<ReadingMeta>> loadReadingIndex();
  Future<ReadingDetail> loadReading(String id);
}

/// 同义替换数据源端口（网络实现位于 word_atlas_network）。
abstract interface class ParaphraseSource {
  Future<List<ParaphraseLevel>> load();

  /// 清掉内存缓存以便下次拉取；无缓存的实现可为空操作。
  void invalidate();
}

/// 易混词数据源端口（网络实现位于 word_atlas_network）。
abstract interface class ConfusableSource {
  Future<List<ConfusableGroup>> load();

  /// 清掉内存缓存以便下次拉取；无缓存的实现可为空操作。
  void invalidate();
}
