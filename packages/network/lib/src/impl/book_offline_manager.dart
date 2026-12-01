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
  BookOfflineManager(this._source, this._assets, {Future<Directory> Function()? cacheDirectory})
    : _cacheDirectory = cacheDirectory ?? BooksAssetCache.fallbackCacheDirectory;

  final BooksSource _source;
  final BooksAssetCache _assets;
  final Future<Directory> Function() _cacheDirectory;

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
        return BookOfflineResult.failure(
          done: done,
          total: total,
          error: BooksOfflineRefreshException(
            '修复后仍有 ${verified.cachedCount}/$total 章在磁盘，请重试',
          ),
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
    var done = 0;
    try {
      for (var n = 1; n <= total; n++) {
        await _source.loadChapter(book.id, n);
        done = n;
        onProgress?.call(n, total);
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
  Future<List<int>> _cachedChapters(String bookId) async {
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
    return const <int>[];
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
    if (!RegExp(r'^[a-z0-9][a-z0-9-]*$').hasMatch(bookId)) return null;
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
