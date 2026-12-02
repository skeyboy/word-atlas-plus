import 'dart:async';
import 'dart:io';

/// 短文缓存统计（文件数与占用字节）。
class ReadingAssetStats {
  const ReadingAssetStats({required this.count, required this.bytes});

  final int count;
  final int bytes;

  static const ReadingAssetStats empty = ReadingAssetStats(count: 0, bytes: 0);
}

/// Reading 磁盘缓存当前的容量上限（篇数与字节数）。
class ReadingCacheCapacity {
  const ReadingCacheCapacity({required this.maxArticles, required this.maxBytes});

  final int maxArticles;
  final int maxBytes;

  @override
  String toString() =>
      'ReadingCacheCapacity(maxArticles: $maxArticles, maxBytes: $maxBytes)';
}

class _DiskEntry {
  _DiskEntry({
    required this.id,
    required this.entity,
    required this.bytes,
    required this.modified,
  });

  final String id;
  final FileSystemEntity entity;
  final int bytes;
  final DateTime modified;
}

/// Reading 短文静态 JSON 的磁盘缓存（roadmap §13 候选）。
///
/// 与 BooksAssetCache 同风格：纯 Dart、无 Flutter 依赖，下载逻辑通过注入的
/// [fetch] 函数提供（宿主用 Dio 的 `ResponseType.bytes`，测试用假实现）。
/// 文件落在缓存根目录下的 `reading/<id>.json`，id 严格校验以防目录穿越。
///
/// - [fetchArticle]：磁盘命中直接返回文件并刷新访问时间；未命中下载后落盘；
///   任何失败返回 null，由调用方降级。
/// - 同一 id 的并发下载去重。
/// - 磁盘缓存有篇数 / 字节双上限；每次写入后按文件修改时间（= 最近访问时间）
///   淘汰最旧的文章，刚写入的文章在本次裁剪中受保护。
/// - [ensureOfflinePackCapacity] / [restoreDefaultCapacity] 对标 Books 的
///   整书离线包范式，只增不减地扩容并在清理后回落。
class ReadingAssetCache {
  ReadingAssetCache(
    this._fetch, {
    Future<Directory> Function()? cacheDirectory,
    int maxArticles = defaultMaxArticles,
    int maxBytes = defaultMaxBytes,
  })  : _defaultMaxArticles = maxArticles,
        _defaultMaxBytes = maxBytes,
        _maxArticles = maxArticles,
        _maxBytes = maxBytes,
        _cacheDirectory = cacheDirectory ?? fallbackCacheDirectory;

  /// 默认最多保留的文章数。
  static const int defaultMaxArticles = 100;

  /// 默认最多占用的磁盘字节数（16 MiB）。
  static const int defaultMaxBytes = 16 * 1024 * 1024;

  /// 扩容时默认的单篇字节估算（64 KiB）。
  static const int defaultEstimatedBytesPerArticle = 64 * 1024;

  final Future<List<int>> Function(String path) _fetch;
  final Future<Directory> Function() _cacheDirectory;

  final int _defaultMaxArticles;
  final int _defaultMaxBytes;
  int _maxArticles;
  int _maxBytes;

  /// 当前篇数上限（可被 [ensureOfflinePackCapacity] 上调、
  /// [restoreDefaultCapacity] 回落）。
  int get maxArticles => _maxArticles;

  /// 当前字节上限（可被 [ensureOfflinePackCapacity] 上调、
  /// [restoreDefaultCapacity] 回落）。
  int get maxBytes => _maxBytes;

  /// 当前容量的只读快照，便于测试与 UI 查询。
  ReadingCacheCapacity get capacity =>
      ReadingCacheCapacity(maxArticles: _maxArticles, maxBytes: _maxBytes);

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

  /// 为离线包扩容磁盘 LRU：只增不减、幂等，不改变默认容量。
  ///
  /// 篇数上限取当前值与 [articles] 的较大者；字节上限取当前值与
  /// `articles * estimatedBytesPerArticle` 的较大者。返回是否发生了真实上调。
  bool ensureOfflinePackCapacity({
    required int articles,
    int estimatedBytesPerArticle = defaultEstimatedBytesPerArticle,
  }) {
    if (articles <= 0) return false;
    final perArticle = estimatedBytesPerArticle > 0
        ? estimatedBytesPerArticle
        : defaultEstimatedBytesPerArticle;
    final targetArticles = articles > _maxArticles ? articles : _maxArticles;
    final targetBytes = articles > _maxBytes ~/ perArticle
        ? articles * perArticle
        : _maxBytes;
    final expanded = targetArticles > _maxArticles || targetBytes > _maxBytes;
    _maxArticles = targetArticles;
    _maxBytes = targetBytes;
    return expanded;
  }

  /// 把容量上限回落到构造时传入的默认值（与扩容对称）。
  ///
  /// [deleteOverflow=false]（默认）：只调整上限，已落盘文章暂不删除，
  /// 由后续写入触发裁剪时自然淘汰；
  /// [deleteOverflow=true]：立即按新上限裁剪在盘文章。
  /// 返回值表示是否发生了真实回落（幂等调用返回 false）。
  Future<bool> restoreDefaultCapacity({bool deleteOverflow = false}) async {
    final changed = _maxArticles != _defaultMaxArticles ||
        _maxBytes != _defaultMaxBytes;
    _maxArticles = _defaultMaxArticles;
    _maxBytes = _defaultMaxBytes;
    if (deleteOverflow) await _prune();
    return changed;
  }

  /// 获取文章 JSON 并落盘，返回本地文件；失败（离线 / 非法 id / IO）返回 null。
  Future<File?> fetchArticle(String id) {
    if (!isValidId(id)) return Future<File?>.value(null);
    return _inflight.putIfAbsent(id, () => _download(id))
      ..whenComplete(() => _inflight.remove(id));
  }

  /// 文章是否已在磁盘上（只查不下载、不刷新 LRU 时间）。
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
      if (existing.existsSync()) {
        _touch(existing);
        return existing;
      }
      final bytes = await _fetch(articlePath(id));
      if (bytes.isEmpty) return null;
      await existing.writeAsBytes(bytes, flush: false);
      await _prune(protectId: id);
      return existing;
    } on Object {
      // 下载失败（离线 / 4xx / IO）：调用方降级，下次再试。
      return null;
    }
  }

  /// 磁盘命中等价于一次访问：刷新修改时间作为 LRU 依据。
  static void _touch(File file) {
    try {
      file.setLastModifiedSync(DateTime.now());
    } on Object {
      // 刷新访问时间失败不影响正文读取。
    }
  }

  /// 按文件修改时间升序淘汰最旧文章，直到同时满足篇数与字节上限。
  ///
  /// [protectId] 在本次裁剪中永不被淘汰；即使它单篇就超过 [maxBytes]，
  /// 也只淘汰其它文章，避免刚下载的内容被删掉导致离线包失效。
  /// 删除失败（文件占用 / 权限）静默跳过，不影响主流程。
  Future<void> _prune({String? protectId}) async {
    try {
      final dir = await _readingDir();
      if (!dir.existsSync()) return;
      final entries = <_DiskEntry>[];
      for (final entity in dir.listSync(followLinks: false)) {
        final name = entity.path.split(Platform.pathSeparator).last;
        if (!name.endsWith('.json')) continue;
        final id = name.substring(0, name.length - '.json'.length);
        if (!isValidId(id)) continue;
        try {
          final stat = entity.statSync();
          // 零字节文件等同于未缓存；异常实体（如与文章同名的非空目录）
          // 仍纳入候选，删除失败时静默跳过即可。
          if (stat.size <= 0 && entity is! Directory) continue;
          entries.add(_DiskEntry(
            id: id,
            entity: entity,
            bytes: stat.size,
            modified: stat.modified,
          ));
        } on Object {
          // 元数据读取失败（损坏链接等）跳过该条目。
        }
      }
      if (entries.isEmpty) return;
      entries.sort((a, b) => a.modified.compareTo(b.modified));
      var count = entries.length;
      var bytes = entries.fold<int>(0, (sum, entry) => sum + entry.bytes);
      for (final entry in entries) {
        if (entry.id == protectId) continue;
        final overCount = _maxArticles > 0 && count > _maxArticles;
        final overBytes = _maxBytes > 0 && bytes > _maxBytes;
        if (!overCount && !overBytes) break;
        if (!await _deleteWithRetry(entry.entity)) continue;
        count--;
        bytes -= entry.bytes;
      }
    } on Object {
      // 裁剪异常（列目录失败等）不得影响下载主流程。
    }
  }

  /// Windows 下文件删除偶发竞态（杀软 / 索引服务占用），重试 5 次。
  static Future<bool> _deleteWithRetry(FileSystemEntity entity) async {
    for (var attempt = 0; attempt < 5; attempt++) {
      try {
        if (!entity.existsSync()) return true;
        await entity.delete();
        return true;
      } on Object {
        if (attempt == 4) return false;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
    return false;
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
