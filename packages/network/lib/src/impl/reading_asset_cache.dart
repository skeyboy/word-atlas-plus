import 'dart:async';
import 'dart:io';

/// 短文缓存统计（文件数与占用字节）。
class ReadingAssetStats {
  const ReadingAssetStats({required this.count, required this.bytes});

  final int count;
  final int bytes;

  static const ReadingAssetStats empty = ReadingAssetStats(count: 0, bytes: 0);
}

/// Reading 短文静态 JSON 的磁盘缓存（roadmap §13 候选）。
///
/// 与 BooksAssetCache 同风格：纯 Dart、无 Flutter 依赖，下载逻辑通过注入的
/// [fetch] 函数提供（宿主用 Dio 的 `ResponseType.bytes`，测试用假实现）。
/// 文件落在缓存根目录下的 `reading/<id>.json`，id 严格校验以防目录穿越。
///
/// - [fetchArticle]：磁盘命中直接返回文件；未命中下载后落盘；
///   任何失败返回 null，由调用方降级。
/// - 同一 id 的并发下载去重。
class ReadingAssetCache {
  ReadingAssetCache(
    this._fetch, {
    Future<Directory> Function()? cacheDirectory,
  }) : _cacheDirectory = cacheDirectory ?? fallbackCacheDirectory;

  final Future<List<int>> Function(String path) _fetch;
  final Future<Directory> Function() _cacheDirectory;

  final Map<String, Future<File?>> _inflight = <String, Future<File?>>{};

  /// 未注入目录时的兜底：系统临时目录下的 word-atlas-reading。
  /// 宿主应传入应用支持目录以保证离线包持久。
  static Future<Directory> fallbackCacheDirectory() async {
    final dir = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}word-atlas-reading',
    );
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  /// 合法 id：小写字母数字开头，其余为小写字母数字 / 下划线 / 连字符。
  static final RegExp idPattern = RegExp(r'^[a-z0-9][a-z0-9_-]*$');

  /// 远程文章路径（与 ReadingApi 的 `atlas/extras/readings/{id}.json` 对应）。
  static String articlePath(String id) => 'reading/$id.json';

  static bool isValidId(String id) =>
      idPattern.hasMatch(id) && !id.contains('..');

  /// 获取文章 JSON 并落盘，返回本地文件；失败（离线 / 非法 id / IO）返回 null。
  Future<File?> fetchArticle(String id) {
    if (!isValidId(id)) return Future<File?>.value(null);
    return _inflight.putIfAbsent(id, () => _download(id))
      ..whenComplete(() => _inflight.remove(id));
  }

  /// 文章是否已在磁盘上（只查不下载）。
  Future<bool> exists(String id) async {
    if (!isValidId(id)) return false;
    final file = await _fileFor(id);
    return file.existsSync();
  }

  /// 当前已缓存的文章 id，升序；非法文件名忽略。
  Future<List<String>> cachedIds() async {
    final dir = await _readingDir();
    if (!dir.existsSync()) return const <String>[];
    final ids = <String>[];
    for (final entity in dir.listSync(followLinks: false)) {
      if (entity is! File) continue;
      final name = entity.path.split(Platform.pathSeparator).last;
      if (!name.endsWith('.json')) continue;
      final id = name.substring(0, name.length - '.json'.length);
      if (isValidId(id)) ids.add(id);
    }
    ids.sort();
    return ids;
  }

  /// 单篇文章在磁盘上的字节数；未缓存或非法 id 返回 0。
  Future<int> bytesOf(String id) async {
    if (!isValidId(id)) return 0;
    final file = await _fileFor(id);
    if (!file.existsSync()) return 0;
    try {
      return await file.length();
    } on Object {
      return 0;
    }
  }

  /// 当前缓存统计。
  Future<ReadingAssetStats> stats() async {
    final dir = await _readingDir();
    if (!dir.existsSync()) return ReadingAssetStats.empty;
    var count = 0;
    var bytes = 0;
    for (final entity in dir.listSync(recursive: true)) {
      if (entity is! File) continue;
      final length = entity.lengthSync();
      if (length <= 0) continue;
      count++;
      bytes += length;
    }
    return ReadingAssetStats(count: count, bytes: bytes);
  }

  /// 删除指定文章，返回是否真的删掉了文件。
  Future<bool> delete(String id) async {
    if (!isValidId(id)) return false;
    try {
      final file = await _fileFor(id);
      if (!file.existsSync()) return false;
      await file.delete();
      return true;
    } on Object {
      return false;
    }
  }

  /// 清空文章缓存。
  Future<void> clear() async {
    final dir = await _readingDir();
    if (dir.existsSync()) {
      try {
        await dir.delete(recursive: true);
      } on Object {
        // 删除失败忽略，下次写入会覆盖。
      }
    }
  }

  // —— 内部实现 ——

  Future<File?> _download(String id) async {
    try {
      final existing = await _fileFor(id);
      if (existing.existsSync()) return existing;
      final bytes = await _fetch(articlePath(id));
      if (bytes.isEmpty) return null;
      await existing.writeAsBytes(bytes, flush: false);
      return existing;
    } on Object {
      // 下载失败（离线 / 4xx / IO）：调用方降级，下次再试。
      return null;
    }
  }

  Future<Directory> _readingDir() async {
    final support = await _cacheDirectory();
    return Directory(
      '${support.path}${Platform.pathSeparator}reading',
    );
  }

  Future<File> _fileFor(String id) async {
    final dir = await _readingDir();
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return File('${dir.path}${Platform.pathSeparator}$id.json');
  }
}
