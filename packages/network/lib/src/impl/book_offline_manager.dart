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
/// 已知限制：CachedBooksSource 的磁盘 LRU（默认 12 章 / 3 MiB）可能后续
/// 淘汰部分章节，标记不会自动失效；如需精确覆盖状态，需上游提供按书查询。
class BookOfflineManager {
  BookOfflineManager(this._source, this._assets, {Future<Directory> Function()? cacheDirectory})
    : _cacheDirectory = cacheDirectory ?? BooksAssetCache.fallbackCacheDirectory;

  final BooksSource _source;
  final BooksAssetCache _assets;
  final Future<Directory> Function() _cacheDirectory;

  /// 资产缓存（封面 / 插画），供 UI 单独使用。
  BooksAssetCache get assets => _assets;

  /// 是否已为该书生成离线包。
  Future<BookOfflineStatus> status(String bookId) async {
    final file = await _markerFile(bookId);
    if (file == null || !file.existsSync()) return BookOfflineStatus.notReady;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return BookOfflineStatus.notReady;
      final chapters = decoded['chapters'];
      final assets = decoded['assets'];
      final at = decoded['at'];
      return BookOfflineStatus(
        ready: true,
        chapters: chapters is int ? chapters : 0,
        assets: assets is int ? assets : 0,
        at: at is int ? DateTime.fromMillisecondsSinceEpoch(at) : null,
      );
    } on Object {
      // 标记损坏按未就绪处理。
      return BookOfflineStatus.notReady;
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
      var assets = 0;
      await _download(book.cover);
      await _download(book.coverSmall);
      assets += 2;
      for (final meta in book.chapters) {
        final plate = meta.plate;
        if (plate == null) continue;
        await _download(plate);
        assets++;
      }
      await _writeMarker(book.id, chapters: total, assets: assets);
      return BookOfflineResult.success(done: total, total: total);
    } on Object catch (e) {
      return BookOfflineResult.failure(done: done, total: total, error: e);
    }
  }

  // —— 内部实现 ——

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
  }) async {
    final file = await _markerFile(bookId);
    if (file == null) return;
    try {
      await file.writeAsString(
        jsonEncode(<String, dynamic>{
          'book': bookId,
          'chapters': chapters,
          'assets': assets,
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
