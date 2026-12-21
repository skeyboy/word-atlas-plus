import 'domain/atlas.dart';
import 'domain/books.dart';
import 'domain/confusables.dart';
import 'domain/paraphrase.dart';
import 'domain/progress.dart';
import 'domain/reading.dart';
import 'domain/update.dart';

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

/// 更新元数据端口（网络实现位于 word_atlas_network）。
abstract interface class UpdateSource {
  /// 拉取最新可用版本；无网络或无 Release 时返回 null。
  /// 当前版本本身是预发布时才允许 [includePrerelease]，避免正式用户被推向 rc 包。
  Future<UpdateRelease?> fetchLatest({bool includePrerelease});
}

/// 更新包下载端口（实现位于 word_atlas_storage）。
abstract interface class UpdateDownloader {
  /// 下载并校验资产，返回本地文件路径；校验失败必须抛异常。
  Future<String> download(
    UpdateAsset asset, {
    void Function(int received, int total)? onProgress,
  });
}

/// 已下载安装包的持久化登记端口。
///
/// 安装包下载到持久目录（重启后仍有效），在此登记「资产 → 目标版本 → 路径」。
/// 复用与清理都以版本为准：仅当本地包校验通过且目标版本高于当前版本时才复用；
/// 仅当当前版本已不低于包版本（说明对应版本已装上）时才清理。
abstract interface class UpdateArtifactRegistry {
  /// 找一个可复用、校验通过的已下载包路径；没有返回 null。
  ///
  /// [currentVersion] 是当前运行版本，用于避免复用已安装版本对应的旧包。
  Future<String?> findReusable(
    UpdateAsset asset,
    String currentVersion,
  );

  /// 登记一个下载完成并通过校验的包。
  Future<void> record(UpdateAsset asset, String version, String path);

  /// 清理「当前版本已不低于其目标版本」的旧包，返回清理的文件数。
  ///
  /// 安装成功后 app 会被替换/重启，新版本启动时调用本方法，
  /// 即可删掉那些确实已安装对应的安装包。
  Future<int> cleanupInstalled(String currentVersion);

  /// 登记包与实际文件不符（损坏/缺失）时丢弃，避免后续误用。
  Future<void> discard(String path);
}

/// 更新检测日期与「忽略此版本」的本地持久化端口。
abstract interface class UpdatePreferences {
  /// 上次检测日期 `yyyy-MM-dd`，空串表示从未检测。
  String get lastCheckDate;

  /// 用户选择忽略的版本号，空串表示未忽略。
  String get skippedVersion;

  /// 尚未 getInstance 时也能异步读取上次检测日期。
  Future<String> readLastCheckDate();

  Future<void> markChecked(String date);

  Future<void> setSkippedVersion(String version);
}

/// 平台安装动作端口（桌面与 mobile 各自实现）。
abstract interface class UpdateInstaller {
  /// 用本地安装包执行安装；实现负责平台特有的权限与善后。
  Future<UpdateInstallOutcome> install(String filePath, UpdateRelease release);

  /// 打开应用商店页面（iOS 与权限被永久拒绝时的引导）。
  Future<void> openStore();
}

/// 更新检测失败原因，UI 用于给出可执行的提示。
enum UpdateFailure {
  network,
  noAsset,
  download,
  checksum,
  install,
  permission,
}

/// 安装动作结束后的善后提示。
enum UpdateInstallOutcome {
  /// 已完成，无需额外操作（如打开商店页）。
  done,

  /// 安装包已交给系统，需用户关闭并重开应用。
  needsRestart,

  /// iOS 等平台只能引导用户去商店/发布页。
  openedStore,

  /// 需要用户先授予安装权限（Android 特殊权限，只能跳系统设置页）。
  /// 实现负责在用户授权返回应用后继续安装，无需用户重走更新流程。
  needsPermission,
}
