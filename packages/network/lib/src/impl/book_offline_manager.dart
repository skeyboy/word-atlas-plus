import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:word_atlas_core/core.dart';

import 'books_asset_cache.dart';

/// 整书离线包状态。
class BookOfflineStatus {
  const BookOfflineStatus({
    required this.ready,
    this.chapters = 0,
    this.assets = 0,
    this.at,
  });

  final bool ready;

  /// 打包时的章节数（含全部正文）。
  final int chapters;

  /// 打包时的插画 + 封面资产数。
  final int assets;

  final DateTime? at;

  static const BookOfflineStatus notReady = BookOfflineStatus(ready: false);
}

/// 整书离线包的真实覆盖度：标记只记录打包时的章节总数，
/// 实际可读章节需结合 CachedBooksSource 的按书磁盘查询。
class BookOfflineCoverage {
  const BookOfflineCoverage({
    required this.marked,
    this.cachedChapters = const <int>[],
    this.totalChapters = 0,
    this.complete = false,
  });

  /// 是否存在离线包标记（旧格式同样可读）。
  final bool marked;

  /// 当前真实在磁盘的章节号（升序）。
  final List<int> cachedChapters;

  /// 标记记录的打包章节数；未标记时为 0。
  final int totalChapters;

  /// 标记存在且 1..totalChapters 全部在磁盘。
  final bool complete;

  int get cachedCount => cachedChapters.length;

  /// 有标记但不完整；UI 据此展示「部分缓存」与续传入口。
  bool get partial => marked && !complete;

  static const BookOfflineCoverage empty = BookOfflineCoverage(marked: false);
}

/// 整书离线包执行结果。
class BookOfflineResult {
  const BookOfflineResult._({
    required this.success,
    required this.done,
    required this.total,
    this.error,
  });

  const BookOfflineResult.success({required int done, required int total})
    : this._(success: true, done: done, total: total);

  const BookOfflineResult.failure({
    required int done,
    required int total,
    Object? error,
  }) : this._(success: false, done: done, total: total, error: error);

  final bool success;

  /// 已完成的章节数（成功时等于章节数）。
  final int done;

  /// 总章节数。
  final int total;

  final Object? error;
}

/// 整书离线包删除结果（Y2）。
class BookOfflineDeleteResult {
  const BookOfflineDeleteResult._({
    required this.success,
    required this.markerRemoved,
    required this.assetsRemoved,
    required this.capacityReleased,
    this.reason,
  });

  const BookOfflineDeleteResult.success({
    bool markerRemoved = false,
    int assetsRemoved = 0,
    bool capacityReleased = true,
  }) : this._(
          success: true,
          markerRemoved: markerRemoved,
          assetsRemoved: assetsRemoved,
          capacityReleased: capacityReleased,
        );

  const BookOfflineDeleteResult.failure({
    required String reason,
    bool markerRemoved = false,
    int assetsRemoved = 0,
    bool capacityReleased = true,
  }) : this._(
          success: false,
          markerRemoved: markerRemoved,
          assetsRemoved: assetsRemoved,
          capacityReleased: capacityReleased,
          reason: reason,
        );

  /// 标记 / 资产删除是否成功（重复删除视为成功）。
  final bool success;

  /// 本次是否真的删除了离线标记。
  final bool markerRemoved;

  /// 本次删除的资产文件数。
  final int assetsRemoved;

  /// 容量释放回调是否成功；未注入回调时视为 true。
  final bool capacityReleased;

  /// 失败原因（中文，内联过渡）；成功时为 null。
  final String? reason;
}

/// 整书离线包预生成（W3）。
///
/// 逐章调用 [BooksSource.loadChapter] 预热章节缓存（CachedBooksSource 装饰器
/// 会写入磁盘，且离线时磁盘副本仍可返回——天然覆盖"断网已缓存章节"场景），
/// 再把封面与各章场景插画下载到 [BooksAssetCache]，全部成功后写离线标记。
///
/// 标记文件位于章节缓存根目录 `books-cache/offline/<bookId>.json`，
/// 宿主清空章节缓存（删除 books-cache 根）时随之清除。
///
/// CachedBooksSource 的磁盘 LRU（默认 12 章 / 3 MiB）可能淘汰部分章节，
/// 因此 [offlineCoverage] 以磁盘实际章节为准，[refreshOfflinePack] 负责续传。
class BookOfflineManager {
  BookOfflineManager(
    this._source,
    this._assets, {
    Future<Directory> Function()? cacheDirectory,

    /// 整书离线包预生成 / 续传前的容量扩容钩子（X3）。
    ///
    /// network 不依赖 storage：由宿主把 [BooksSource] 的离线专用容量能力
    /// （如 CachedBooksSource.ensureOfflinePackCapacity）绑定到本回调。
    /// 两个参数分别为「本书章节数」与「建议字节上限」；未注入时保持旧行为。
    Future<void> Function(int chapters, int bytes)? configureCapacity,

    /// 整书离线包删除后的容量释放钩子（Y2）。
    ///
    /// network 不依赖 storage：由宿主把章节缓存的容量回落能力
    /// （如 CachedBooksSource.restoreDefaultCapacity）绑定到本回调。
    /// 未注入时删除仅移除标记与资产，不影响容量。
    Future<void> Function()? releaseOfflineCapacity,
  })  : _cacheDirectory = cacheDirectory ?? BooksAssetCache.fallbackCacheDirectory,
        _configureCapacity = configureCapacity,
        _releaseOfflineCapacity = releaseOfflineCapacity;

  final BooksSource _source;
  final BooksAssetCache _assets;
  final Future<Directory> Function() _cacheDirectory;
  final Future<void> Function(int chapters, int bytes)? _configureCapacity;
  final Future<void> Function()? _releaseOfflineCapacity;

  /// 离线专用容量基线（与 storage CachedBooksSource 保持一致）。
  static const int offlinePackDiskLimitChapters = 64;
  static const int offlinePackDiskLimitBytes = 24 * 1024 * 1024;

  /// 传给 [configureCapacity] 的单章字节预算：24 MiB / 64 章 = 384 KiB。
  static const int offlinePackBytesPerChapter = 384 * 1024;

  /// 标记文件名即书籍 ID，限制为小写字母数字与连字符，避免目录穿越。
  static final RegExp _bookIdPattern = RegExp(r'^[a-z0-9][a-z0-9-]*$');

  /// 资产缓存（封面 / 插画），供 UI 单独使用。
  BooksAssetCache get assets => _assets;

  /// 是否已为该书生成离线包（只读旧标记，格式保持不变）。
  Future<BookOfflineStatus> status(String bookId) async {
    final marker = await _readMarker(bookId);
    if (marker == null) return BookOfflineStatus.notReady;
    final chapters = marker['chapters'];
    final assets = marker['assets'];
    final at = marker['at'];
    return BookOfflineStatus(
      ready: true,
      chapters: chapters is int ? chapters : 0,
      assets: assets is int ? assets : 0,
      at: at is int ? DateTime.fromMillisecondsSinceEpoch(at) : null,
    );
  }

  /// 离线包真实覆盖度：标记 + 按书磁盘章节查询。
  ///
  /// 未注入支持按书查询的数据源（旧 BooksSource）时 cachedChapters 为空，
  /// 此时 marked 但 complete 为 false，交由 UI 提示修复而非误报「已就绪」。
  Future<BookOfflineCoverage> offlineCoverage(String bookId) async {
    final status = await this.status(bookId);
    final cached = await _cachedChapters(bookId);
    if (!status.ready) {
      return BookOfflineCoverage(marked: false, cachedChapters: cached);
    }
    final total = status.chapters;
    final cachedSet = cached.toSet();
    var complete = total > 0;
    for (var n = 1; n <= total; n++) {
      if (!cachedSet.contains(n)) {
        complete = false;
        break;
      }
    }
    return BookOfflineCoverage(
      marked: true,
      cachedChapters: cached,
      totalChapters: total,
      complete: complete,
    );
  }

  /// 当前已打包（存在离线标记）的书籍 ID，升序；非法标记文件名忽略。
  Future<List<String>> packagedBookIds() async {
    final support = await _cacheDirectory();
    final dir = Directory(
      '${support.path}${Platform.pathSeparator}books-cache'
      '${Platform.pathSeparator}offline',
    );
    if (!dir.existsSync()) return const <String>[];
    final ids = <String>[];
    for (final entity in dir.listSync(followLinks: false)) {
      if (entity is! File) continue;
      final name = entity.path.split(Platform.pathSeparator).last;
      if (!name.endsWith('.json')) continue;
      final id = name.substring(0, name.length - '.json'.length);
      if (!_bookIdPattern.hasMatch(id)) continue;
      ids.add(id);
    }
    ids.sort();
    return ids;
  }

  /// 删除整书离线包：移除 `offline/<bookId>.json` 标记与该书封面 / 插画资产。
  ///
  /// [releaseCapacity=true] 时通过 [releaseOfflineCapacity] 回调通知宿主回落
  /// 磁盘 LRU 上限；[releaseCapacity=false] 供宿主批量删除后统一释放。
  /// 重复删除视为成功；非法 ID、文件占用等一律返回明确结果，不抛异常。
  Future<BookOfflineDeleteResult> deleteOfflinePack(
    String bookId, {
    bool releaseCapacity = true,
  }) async {
    final markerFile = await _markerFile(bookId);
    if (markerFile == null) {
      final released = releaseCapacity ? await releaseOfflineCapacity() : true;
      return BookOfflineDeleteResult.failure(
        reason: '非法书籍 ID：$bookId',
        capacityReleased: released,
      );
    }
    var markerRemoved = false;
    var assetsRemoved = 0;
    String? failure;
    try {
      if (markerFile.existsSync()) {
        await markerFile.delete();
        markerRemoved = true;
      }
    } on Object catch (e) {
      failure = '删除离线包标记失败：$e';
    }
    try {
      assetsRemoved = await _assets.deleteBookAssets(bookId);
      if (await _assets.hasBookAssets(bookId)) {
        failure ??= '删除离线包资产失败：文件仍被占用';
      }
    } on Object catch (e) {
      failure ??= '删除离线包资产失败：$e';
    }
    final released = releaseCapacity ? await releaseOfflineCapacity() : true;
    if (failure != null) {
      return BookOfflineDeleteResult.failure(
        reason: failure,
        markerRemoved: markerRemoved,
        assetsRemoved: assetsRemoved,
        capacityReleased: released,
      );
    }
    return BookOfflineDeleteResult.success(
      markerRemoved: markerRemoved,
      assetsRemoved: assetsRemoved,
      capacityReleased: released,
    );
  }

  /// 通知宿主释放离线专用容量（宿主在 DI 中绑定到回落逻辑）。
  ///
  /// 未注入回调时返回 true（无需释放）；回调抛错时返回 false 而不抛异常。
  Future<bool> releaseOfflineCapacity() async {
    final callback = _releaseOfflineCapacity;
    if (callback == null) return true;
    try {
      await callback();
      return true;
    } on Object {
      return false;
    }
  }

  /// 修复 / 续传整书离线包：只补缺失章节与缺失资产，成功后重写标记。
  ///
  /// [book] 可选：提供时用其封面与插画路径补全资产（旧标记无 assetPaths 时
  /// 也能完整修复）；未提供时优先读标记中记录的资产路径，最后回退大小封面。
  /// 断网等失败一律返回 [BookOfflineResult.failure]，不抛异常。
  Future<BookOfflineResult> refreshOfflinePack(
    String bookId, {
    Book? book,
    void Function(int done, int total)? onProgress,
  }) async {
    final coverage = await offlineCoverage(bookId);
    if (!coverage.marked || coverage.totalChapters <= 0) {
      return BookOfflineResult.failure(
        done: 0,
        total: coverage.totalChapters,
        error: const BooksOfflineRefreshException('未找到有效的离线包标记'),
      );
    }
    final total = coverage.totalChapters;
    final capacityFailure = await _prepareCapacity(total);
    if (capacityFailure != null) return capacityFailure;
    final cached = coverage.cachedChapters.toSet();
    var done = 0;
    try {
      for (var n = 1; n <= total; n++) {
        if (!cached.contains(n)) {
          await _source.loadChapter(bookId, n);
        }
        done = n;
        onProgress?.call(done, total);
      }
      final paths = await _assetPaths(bookId, book: book);
      for (final path in paths) {
        if (await _assets.exists(path)) continue;
        await _download(path);
      }
      // 二次校验：确保章节确实落盘（内存命中但磁盘缺失时不会误报成功）。
      final verified = await offlineCoverage(bookId);
      if (!verified.complete) {
        final available = _capacityChapters();
        final Object error = available != null && available < total
            ? BooksOfflineCapacityException(required: total, available: available)
            : BooksOfflineRefreshException(
                '修复后仍有 ${verified.cachedCount}/$total 章在磁盘，请重试',
              );
        return BookOfflineResult.failure(
          done: done,
          total: total,
          error: error,
        );
      }
      await _writeMarker(
        bookId,
        chapters: total,
        assets: paths.length,
        assetPaths: paths,
      );
      return BookOfflineResult.success(done: total, total: total);
    } on Object catch (e) {
      return BookOfflineResult.failure(
        done: done,
        total: total,
        error: BooksOfflineRefreshException('修复失败：$e'),
      );
    }
  }

  /// 预生成整书离线包：全部章节 + 封面 + 场景插画。
  ///
  /// [onProgress] 在每章完成后回调（done 为已含当前章的完成数）。
  /// 任一章节或资产失败即中断并返回失败结果（不写标记）。
  Future<BookOfflineResult> prepare(
    Book book, {
    void Function(int done, int total)? onProgress,
  }) async {
    final total = book.chapterCount;
    final capacityFailure = await _prepareCapacity(total);
    if (capacityFailure != null) return capacityFailure;
    var done = 0;
    try {
      for (var n = 1; n <= total; n++) {
        await _source.loadChapter(book.id, n);
        done = n;
        onProgress?.call(n, total);
      }
      // 注入扩容钩子时二次校验真实落盘章节，避免磁盘 LRU 淘汰后误报成功。
      if (_configureCapacity != null) {
        final verified = await _queriedChapters(book.id);
        if (verified != null && verified.length < total) {
          final available = _capacityChapters();
          final Object error = available != null && available < total
              ? BooksOfflineCapacityException(required: total, available: available)
              : BooksOfflineRefreshException(
                  '预生成后仍有 ${verified.length}/$total 章在磁盘，请重试',
                );
          return BookOfflineResult.failure(
            done: done,
            total: total,
            error: error,
          );
        }
      }
      final assetPaths = await _assetPaths(book.id, book: book);
      for (final path in assetPaths) {
        await _download(path);
      }
      await _writeMarker(
        book.id,
        chapters: total,
        assets: assetPaths.length,
        assetPaths: assetPaths,
      );
      return BookOfflineResult.success(done: total, total: total);
    } on Object catch (e) {
      return BookOfflineResult.failure(done: done, total: total, error: e);
    }
  }

  // —— 内部实现 ——

  /// 只读标记；旧格式（book/chapters/assets/at）保持兼容。
  Future<Map<String, dynamic>?> _readMarker(String bookId) async {
    final file = await _markerFile(bookId);
    if (file == null || !file.existsSync()) return null;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return null;
      return Map<String, dynamic>.from(decoded);
    } on Object {
      return null;
    }
  }

  /// network 不依赖 storage 包：宿主注入的 CachedBooksSource 提供按书查询时
  /// 用鸭子类型读取真实磁盘章节，其余数据源按无缓存处理。
  Future<List<int>> _cachedChapters(String bookId) async =>
      await _queriedChapters(bookId) ?? const <int>[];

  /// 与 [_cachedChapters] 同源，但区分「不支持查询」（null）与「查询为空」。
  Future<List<int>?> _queriedChapters(String bookId) async {
    final dynamic source = _source;
    try {
      final value = await source.cachedChapterKeysFor(bookId);
      if (value is List) {
        return value.whereType<int>().toList()..sort();
      }
    } on NoSuchMethodError {
      // 旧 BooksSource 不支持按书查询。
    } on Object {
      // 查询失败按空覆盖处理，避免误报就绪。
    }
    return null;
  }

  /// 预生成 / 续传前调用宿主注入的扩容钩子；未注入时保持旧行为。
  /// 返回非 null 表示应直接以容量失败结束，不再下载章节。
  Future<BookOfflineResult?> _prepareCapacity(int total) async {
    final configure = _configureCapacity;
    if (configure == null) return null;
    try {
      await configure(total, total * offlinePackBytesPerChapter);
    } on Object catch (e) {
      return BookOfflineResult.failure(
        done: 0,
        total: total,
        error: BooksOfflineCapacityException(required: total, reason: '$e'),
      );
    }
    final available = _capacityChapters();
    if (available != null && available < total) {
      return BookOfflineResult.failure(
        done: 0,
        total: total,
        error: BooksOfflineCapacityException(required: total, available: available),
      );
    }
    return null;
  }

  /// 鸭子类型读取数据源的磁盘章节容量；非缓存数据源返回 null。
  int? _capacityChapters() {
    final dynamic source = _source;
    try {
      final value = source.diskLimitChapters;
      if (value is int) return value;
    } on NoSuchMethodError {
      // 非 CachedBooksSource 无磁盘容量概念。
    } on Object {
      // 容量读取失败按未知处理。
    }
    return null;
  }

  /// 修复所需资产路径：优先用 [book] 元数据，其次标记中记录的路径，
  /// 旧标记无记录时至少补两张封面。
  Future<List<String>> _assetPaths(String bookId, {Book? book}) async {
    if (book != null) {
      final paths = <String>[book.cover, book.coverSmall];
      for (final meta in book.chapters) {
        final plate = meta.plate;
        if (plate != null) paths.add(plate);
      }
      return paths;
    }
    final marker = await _readMarker(bookId);
    final stored = marker?['assetPaths'];
    if (stored is List) {
      final paths = stored
          .whereType<String>()
          .where(BooksAssetCache.isValidAssetPath)
          .toList();
      if (paths.isNotEmpty) return paths;
    }
    return <String>[
      BooksAssetCache.coverPath(bookId),
      BooksAssetCache.coverPath(bookId, thumb: true),
    ];
  }

  Future<File?> _markerFile(String bookId) async {
    if (!_bookIdPattern.hasMatch(bookId)) return null;
    final support = await _cacheDirectory();
    final dir = Directory(
      '${support.path}${Platform.pathSeparator}books-cache'
      '${Platform.pathSeparator}offline',
    );
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return File(
      '${dir.path}${Platform.pathSeparator}$bookId.json',
    );
  }

  Future<void> _download(String path) async {
    final file = await _assets.fetchAsset(path);
    if (file == null) {
      throw BooksOfflineAssetException(path);
    }
  }

  Future<void> _writeMarker(
    String bookId, {
    required int chapters,
    required int assets,
    List<String> assetPaths = const <String>[],
  }) async {
    final file = await _markerFile(bookId);
    if (file == null) return;
    try {
      await file.writeAsString(
        jsonEncode(<String, dynamic>{
          'book': bookId,
          'chapters': chapters,
          'assets': assets,
          'assetPaths': assetPaths,
          'at': DateTime.now().millisecondsSinceEpoch,
        }),
        flush: false,
      );
    } on Object {
      // 标记写入失败不影响章节缓存本身。
    }
  }
}

/// 离线包资产下载失败。
class BooksOfflineAssetException implements Exception {
  const BooksOfflineAssetException(this.path);

  final String path;

  @override
  String toString() => '离线包资产下载失败：$path';
}

/// 离线包修复失败（含断网、无标记、修复后仍不完整）。
class BooksOfflineRefreshException implements Exception {
  const BooksOfflineRefreshException(this.message);

  final String message;

  @override
  String toString() => '离线包修复失败：$message';
}

/// 离线包磁盘容量不足（扩容钩子失败或扩容后仍装不下整书，X3）。
class BooksOfflineCapacityException implements Exception {
  const BooksOfflineCapacityException({
    required this.required,
    this.available,
    this.reason,
  });

  /// 本书需要的章节数。
  final int required;

  /// 数据源当前最多可容纳的章节数；未知时为 null。
  final int? available;

  /// 扩容钩子自身失败的原因（可选）。
  final String? reason;

  /// 供 UI 直接显示的中文提示（内联过渡，待 i18n 回填）。
  String get hint => reason != null
      ? '离线专用容量配置失败：$reason，请重试或联系管理员'
      : '磁盘容量不足（最多 ${available ?? '未知'} 章，本书 $required 章），'
          '请开启离线专用容量后重试';

  @override
  String toString() =>
      '离线包磁盘容量不足：需要 $required 章，当前 ${available ?? '未知'} 章';
}
