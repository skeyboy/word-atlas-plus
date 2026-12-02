import 'dart:async';
import 'dart:io';

/// 资产缓存统计（文件数与占用字节）。
class BooksAssetStats {
  const BooksAssetStats({required this.count, required this.bytes});

  final int count;
  final int bytes;

  static const BooksAssetStats empty = BooksAssetStats(count: 0, bytes: 0);
}

/// Books 二进制资产（封面 / 场景插画）的磁盘缓存（W3）。
///
/// 与 storage 包 [书籍章节缓存]（`books-cache/`）共用同一根目录体系，
/// 资产落在 `books-cache/assets/` 下；宿主清空章节缓存时随根目录一起清除。
///
/// - 纯 Dart，无 Flutter 依赖：下载逻辑通过注入的 [fetch] 函数提供
///   （宿主用 Dio 的 `ResponseType.bytes` 实现，测试用假实现）。
/// - [fetchAsset]：磁盘命中直接返回文件；未命中下载后落盘；
///   任何失败返回 null，由调用方降级（封面回退占位、离线包标记失败）。
/// - 同一资产并发下载去重；路径按远程 `index.json` 资产规则严格校验。
class BooksAssetCache {
  BooksAssetCache(
    this._fetch, {
    Future<Directory> Function()? cacheDirectory,
  }) : _cacheDirectory = cacheDirectory ?? fallbackCacheDirectory;

  final Future<List<int>> Function(String path) _fetch;
  final Future<Directory> Function() _cacheDirectory;

  final Map<String, Future<File?>> _inflight = <String, Future<File?>>{};

  /// 未注入目录时的兜底：系统临时目录下的 books-cache，
  /// 与 CachedBooksSource 的兜底保持一致；宿主应传入应用支持目录。
  static Future<Directory> fallbackCacheDirectory() async {
    final dir = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}word-atlas-books',
    );
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  /// 封面资产路径（thumb 为书架缩略图 cover-480.webp）。
  static String coverPath(String bookId, {bool thumb = false}) =>
      'books/$bookId/${thumb ? 'cover-480.webp' : 'cover.webp'}';

  /// 获取资产并落盘，返回本地文件；失败（含离线）返回 null。
  Future<File?> fetchAsset(String path) {
    if (!isValidAssetPath(path)) return Future<File?>.value(null);
    return _inflight.putIfAbsent(path, () => _download(path))
      ..whenComplete(() => _inflight.remove(path));
  }

  /// 封面便捷方法。
  Future<File?> cover(String bookId, {bool thumb = false}) =>
      fetchAsset(coverPath(bookId, thumb: thumb));

  /// 资产是否已在磁盘上（只查不下载）。
  Future<bool> exists(String path) async {
    if (!isValidAssetPath(path)) return false;
    final file = await _fileFor(path);
    return file.existsSync();
  }

  /// 当前缓存统计。
  Future<BooksAssetStats> stats() async {
    final dir = await _assetsDir();
    if (!dir.existsSync()) return BooksAssetStats.empty;
    var count = 0;
    var bytes = 0;
    for (final entity in dir.listSync(recursive: true)) {
      if (entity is! File) continue;
      final length = entity.lengthSync();
      if (length <= 0) continue;
      count++;
      bytes += length;
    }
    return BooksAssetStats(count: count, bytes: bytes);
  }

  /// 删除指定书的全部资产（封面 / 插画 / 场景图），返回删除的文件数。
  ///
  /// 仅接受合法书籍 ID，避免目录穿越；IO 失败（如文件占用）返回 0，不抛异常。
  Future<int> deleteBookAssets(String bookId) async {
    if (!RegExp(r'^[a-z0-9][a-z0-9-]*$').hasMatch(bookId)) return 0;
    try {
      final dir = Directory(
        '${(await _assetsDir()).path}${Platform.pathSeparator}books'
        '${Platform.pathSeparator}$bookId',
      );
      if (!dir.existsSync()) return 0;
      var count = 0;
      for (final entity in dir.listSync(recursive: true)) {
        if (entity is File) count++;
      }
      await dir.delete(recursive: true);
      return count;
    } on Object {
      return 0;
    }
  }

  /// 指定书是否仍有资产在磁盘（删除后校验用）。
  Future<bool> hasBookAssets(String bookId) async {
    if (!RegExp(r'^[a-z0-9][a-z0-9-]*$').hasMatch(bookId)) return false;
    try {
      final dir = Directory(
        '${(await _assetsDir()).path}${Platform.pathSeparator}books'
        '${Platform.pathSeparator}$bookId',
      );
      return dir.existsSync() &&
          dir.listSync(recursive: true).any((entity) => entity is File);
    } on Object {
      return false;
    }
  }

  /// 清空资产缓存。
  Future<void> clear() async {
    final dir = await _assetsDir();
    if (dir.existsSync()) {
      try {
        await dir.delete(recursive: true);
      } on Object {
        // 删除失败忽略，下次写入会覆盖。
      }
    }
  }

  /// 远程资产路径规则（与 BooksIndexDto._asset 一致）：仅限
  /// `books/` 下的小写字母数字路径，webp/png/jpg/mp3/wav/ogg，禁止 `..`。
  static bool isValidAssetPath(String path) {
    if (!RegExp(r'^books/[a-z0-9][a-z0-9/_-]*\.(webp|png|jpg|mp3|wav|ogg)$')
        .hasMatch(path)) {
      return false;
    }
    return !path.contains('..');
  }

  // —— 内部实现 ——

  Future<File?> _download(String path) async {
    try {
      final existing = await _fileFor(path);
      if (existing.existsSync()) return existing;
      final bytes = await _fetch(path);
      if (bytes.isEmpty) return null;
      await existing.writeAsBytes(bytes, flush: false);
      return existing;
    } on Object {
      // 下载失败（离线 / 4xx / IO）：调用方降级，下次再试。
      return null;
    }
  }

  Future<Directory> _assetsDir() async {
    final support = await _cacheDirectory();
    return Directory(
      '${support.path}${Platform.pathSeparator}books-cache'
      '${Platform.pathSeparator}assets',
    );
  }

  Future<File> _fileFor(String path) async {
    final dir = await _assetsDir();
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final parts = path.split('/');
    final sub = Directory(
      '${dir.path}${Platform.pathSeparator}${parts.take(parts.length - 1).join(Platform.pathSeparator)}',
    );
    if (!sub.existsSync()) sub.createSync(recursive: true);
    return File(
      '${sub.path}${Platform.pathSeparator}${parts.last}',
    );
  }
}
