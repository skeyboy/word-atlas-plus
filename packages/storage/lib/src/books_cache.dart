import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:word_atlas_core/core.dart';

/// 章节缓存的磁盘索引项。
class _DiskEntry {
  _DiskEntry({
    required this.key,
    required this.book,
    required this.chapter,
    required this.bytes,
    required this.lastUsed,
  });

  factory _DiskEntry.fromJson(Map<String, dynamic> json) => _DiskEntry(
        key: json['key'] as String,
        book: json['book'] as String,
        chapter: json['ch'] as int,
        bytes: json['bytes'] as int,
        lastUsed: DateTime.fromMillisecondsSinceEpoch(json['lastUsed'] as int),
      );

  final String key;
  final String book;
  final int chapter;
  final int bytes;
  DateTime lastUsed;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'book': book,
        'ch': chapter,
        'bytes': bytes,
        'lastUsed': lastUsed.millisecondsSinceEpoch,
      };
}

/// Books 数据源缓存装饰器（BK-18）。
///
/// 分层：内存 LRU（默认 4 章）→ 磁盘（默认 12 章 / 3 MiB）→ 网络。
/// - [loadChapter]：内存 → 磁盘 → 网络；网络失败但有磁盘副本时返回缓存（离线可读）。
/// - [prefetch]：只落磁盘、不占内存、不抛异常，同章并发去重。
/// - 磁盘淘汰按最近最少使用（[index.json] 记录 lastUsed）。
/// - [ensureOfflinePackCapacity]：整书离线包场景临时扩容磁盘 LRU（只增不减）；
/// - [restoreDefaultCapacity]：清理完离线包后回落到构造时的默认上限，
///   默认容量与行为保持不变，旧测试与调用方无需修改。
class CachedBooksSource implements BooksSource {
  CachedBooksSource(
    this._inner, {
    Future<Directory> Function()? cacheDirectory,
    this.memoryLimit = 4,
    int diskLimitChapters = 12,
    int diskLimitBytes = 3 * 1024 * 1024,
  })  : _defaultDiskLimitChapters = diskLimitChapters,
        _defaultDiskLimitBytes = diskLimitBytes,
        _diskLimitChapters = diskLimitChapters,
        _diskLimitBytes = diskLimitBytes,
        _cacheDirectory = cacheDirectory ?? _fallbackCacheDirectory;

  /// 整书离线包专用容量基线：64 章 / 24 MiB。
  ///
  /// 依据：现有书目最长约 27 章（《小王子》），单章 JSON 实测远小于 1 MiB，
  /// 64 章留 2 倍以上章节余量，24 MiB 按 384 KiB/章折算留同等字节余量。
  static const int offlinePackDiskLimitChapters = 64;
  static const int offlinePackDiskLimitBytes = 24 * 1024 * 1024;

  final BooksSource _inner;
  final Future<Directory> Function() _cacheDirectory;

  /// 内存中最多保留的章节数。
  final int memoryLimit;

  /// 构造时传入的默认磁盘上限，[restoreDefaultCapacity] 回落到此处，
  /// 不写死 12/3MiB（调用方可能自定义）。
  final int _defaultDiskLimitChapters;
  final int _defaultDiskLimitBytes;

  int _diskLimitChapters;
  int _diskLimitBytes;

  /// 磁盘最多保留的章节数（可被 [ensureOfflinePackCapacity] 上调、
  /// [restoreDefaultCapacity] 回落）。
  int get diskLimitChapters => _diskLimitChapters;

  /// 磁盘最多占用的字节数（可被 [ensureOfflinePackCapacity] 上调、
  /// [restoreDefaultCapacity] 回落）。
  int get diskLimitBytes => _diskLimitBytes;

  /// 为整书离线包扩容磁盘 LRU：只增不减、幂等，不改变默认容量。
  ///
  /// [chapters] 为待打包书籍章节数；扩容后至少可容纳该章数，
  /// 且不低于 [offlinePackDiskLimitChapters]/[offlinePackDiskLimitBytes]。
  /// 字节上限按 384 KiB/章同比放大，避免章节数多时字节上限先触发淘汰。
  /// 返回是否发生了真实上调。
  bool ensureOfflinePackCapacity({required int chapters}) {
    if (chapters <= 0) return false;
    final targetChapters = chapters > offlinePackDiskLimitChapters
        ? chapters
        : offlinePackDiskLimitChapters;
    final scaledBytes =
        (offlinePackDiskLimitBytes / offlinePackDiskLimitChapters * targetChapters)
            .round();
    final targetBytes = scaledBytes > offlinePackDiskLimitBytes
        ? scaledBytes
        : offlinePackDiskLimitBytes;
    final expanded = targetChapters > _diskLimitChapters ||
        targetBytes > _diskLimitBytes;
    if (targetChapters > _diskLimitChapters) {
      _diskLimitChapters = targetChapters;
    }
    if (targetBytes > _diskLimitBytes) {
      _diskLimitBytes = targetBytes;
    }
    return expanded;
  }

  /// 把磁盘 LRU 上限回落到构造时传入的默认值（与 [ensureOfflinePackCapacity] 对称）。
  ///
  /// [deleteOverflow=false]（默认）：只调整上限，已落盘章节暂不删除，
  /// 由后续 [_writeDisk] 触发 [_prune] 时自然淘汰；
  /// [deleteOverflow=true]：立刻按新上限清理超限在盘章节（复用 [_prune]）
  /// 并刷新磁盘索引。返回值表示是否发生了真实回落（幂等调用返回 false）。
  Future<bool> restoreDefaultCapacity({bool deleteOverflow = false}) async {
    final changed = _diskLimitChapters != _defaultDiskLimitChapters ||
        _diskLimitBytes != _defaultDiskLimitBytes;
    _diskLimitChapters = _defaultDiskLimitChapters;
    _diskLimitBytes = _defaultDiskLimitBytes;
    if (deleteOverflow) {
      await _ensureDiskLoaded();
      await _prune();
      await _flushIndex();
    }
    return changed;
  }

  /// 访问顺序 LRU：最近访问的 key 在末尾。
  final LinkedHashMap<String, Chapter> _memory = LinkedHashMap<String, Chapter>();
  final Map<String, _DiskEntry> _disk = <String, _DiskEntry>{};
  final Set<String> _inflight = <String>{};

  BooksIndex? _index;
  Future<void>? _diskLoading;
  File? _indexFile;
  Directory? _root;
  bool _lastServedFromCache = false;

  /// 最近一次 [loadChapter] 是否命中了内存 / 磁盘（供 UI 显示离线徽标）。
  bool get lastLoadServedFromCache => _lastServedFromCache;

  @override
  Future<BooksIndex> loadIndex() async {
    final cached = _index;
    if (cached != null) return cached;
    final index = await _inner.loadIndex();
    _index = index;
    return index;
  }

  @override
  Future<Chapter> loadChapter(String bookId, int chapter) async {
    final key = _keyOf(bookId, chapter);
    final memoryHit = _memory.remove(key);
    if (memoryHit != null) {
      _memory[key] = memoryHit;
      _lastServedFromCache = true;
      // 内存副本仍在但磁盘副本可能已被 LRU 淘汰：补写磁盘，
      // 让上层「修复离线包」能仅靠 loadChapter 恢复真实覆盖度。
      await _ensureDiskLoaded();
      if (!_disk.containsKey(key)) {
        await _writeDisk(bookId, chapter, key, memoryHit);
      }
      return memoryHit;
    }

    await _ensureDiskLoaded();
    final diskHit = await _readDiskEntry(key);
    if (diskHit != null) {
      _touch(key);
      _putMemory(key, diskHit);
      _lastServedFromCache = true;
      unawaited(_flushIndex());
      return diskHit;
    }

    try {
      final chapterValue = await _inner.loadChapter(bookId, chapter);
      _lastServedFromCache = false;
      _putMemory(key, chapterValue);
      await _writeDisk(bookId, chapter, key, chapterValue);
      return chapterValue;
    } on Object {
      // 网络失败：若磁盘仍有副本（例如索引丢失但文件在）则回退。
      final fallback = await _readDiskEntry(key);
      if (fallback != null) {
        _lastServedFromCache = true;
        _putMemory(key, fallback);
        return fallback;
      }
      _lastServedFromCache = false;
      rethrow;
    }
  }

  /// 预取到磁盘，不写内存、不抛异常。
  @override
  Future<void> prefetch(String bookId, int chapter) async {
    final key = _keyOf(bookId, chapter);
    if (_memory.containsKey(key)) return;
    await _ensureDiskLoaded();
    if (_disk.containsKey(key)) {
      _touch(key);
      unawaited(_flushIndex());
      return;
    }
    if (!_inflight.add(key)) return;
    try {
      final value = await _inner.loadChapter(bookId, chapter);
      await _writeDisk(bookId, chapter, key, value);
    } on Object {
      // 预取失败静默，等待真正进入章节时再回源。
    } finally {
      _inflight.remove(key);
    }
  }

  @override
  Future<BooksCacheInfo> cacheInfo() async {
    await _ensureDiskLoaded();
    var bytes = 0;
    for (final entry in _disk.values) {
      bytes += entry.bytes;
    }
    return BooksCacheInfo(chapters: _disk.length, bytes: bytes);
  }

  /// 已缓存到磁盘的章节数。
  Future<int> cachedChapterCount() async => (await cacheInfo()).chapters;

  /// 指定书籍当前真实在磁盘的章节号（升序）。
  ///
  /// 以磁盘索引为准：索引中记录但文件已被外部删除的条目会从索引剔除，
  /// 使整书离线包等上层消费者拿到的覆盖度与实际可读状态一致。
  Future<List<int>> cachedChapterKeysFor(String bookId) async {
    await _ensureDiskLoaded();
    final root = await _ensureRoot();
    final separator = Platform.pathSeparator;
    final result = <int>[];
    final missing = <String>[];
    for (final entry in _disk.values) {
      if (entry.book != bookId) continue;
      final file = File(
        '${root.path}$separator${entry.book}$separator'
        'ch-${entry.chapter}.json',
      );
      if (file.existsSync()) {
        result.add(entry.chapter);
      } else {
        missing.add(entry.key);
      }
    }
    if (missing.isNotEmpty) {
      for (final key in missing) {
        _disk.remove(key);
      }
      await _flushIndex();
    }
    result.sort();
    return result;
  }

  @override
  Future<void> clearCache() async {
    _memory.clear();
    _disk.clear();
    _index = null;
    _lastServedFromCache = false;
    try {
      final root = await _ensureRoot();
      if (root.existsSync()) {
        await root.delete(recursive: true);
      }
      _root = null;
      _indexFile = null;
      _diskLoading = null;
    } on Object {
      // 磁盘清理失败不影响阅读，内存已清空。
    }
    try {
      await _inner.clearCache();
    } on Object {
      // 远程实现清空失败忽略。
    }
  }

  @override
  String coverUrl(String bookId, {bool thumb = false}) =>
      _inner.coverUrl(bookId, thumb: thumb);

  @override
  String? audioUrl(String bookId, int chapter, String pid, {bool zh = false}) =>
      _inner.audioUrl(bookId, chapter, pid, zh: zh);

  // —— 内部实现 ——

  static String _keyOf(String bookId, int chapter) => '$bookId:$chapter';

  /// 未注入目录时的兜底：系统临时目录下的 books-cache。
  /// 宿主应传入 path_provider 的应用支持目录（见 books_cache_host.dart）。
  static Future<Directory> _fallbackCacheDirectory() async {
    final dir = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}word-atlas-books',
    );
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  void _putMemory(String key, Chapter chapter) {
    _memory.remove(key);
    _memory[key] = chapter;
    while (_memory.length > memoryLimit && memoryLimit > 0) {
      _memory.remove(_memory.keys.first);
    }
  }

  Future<Directory> _ensureRoot() async {
    final cached = _root;
    if (cached != null) return cached;
    final support = await _cacheDirectory();
    final root = Directory('${support.path}${Platform.pathSeparator}books-cache');
    if (!root.existsSync()) root.createSync(recursive: true);
    _indexFile = File('${root.path}${Platform.pathSeparator}index.json');
    _root = root;
    return root;
  }

  Future<void> _ensureDiskLoaded() {
    return _diskLoading ??= _loadDiskIndex();
  }

  Future<void> _loadDiskIndex() async {
    try {
      await _ensureRoot();
      final indexFile = _indexFile;
      if (indexFile == null || !indexFile.existsSync()) return;
      final raw = await indexFile.readAsString();
      if (raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          final entry = _DiskEntry.fromJson(Map<String, dynamic>.from(item));
          if (_fileFor(entry.book, entry.chapter).existsSync()) {
            _disk[entry.key] = entry;
          }
        } on Object {
          // 单条损坏忽略，后续会重新落盘。
        }
      }
      await _prune();
    } on Object {
      // 索引损坏：当作空缓存，回源即可。
      _disk.clear();
    }
  }

  File _fileFor(String book, int chapter) {
    final root = _root!;
    final separator = Platform.pathSeparator;
    final dir = Directory('${root.path}$separator$book');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return File('${dir.path}${separator}ch-$chapter.json');
  }

  Future<Chapter?> _readDiskEntry(String key) async {
    final entry = _disk[key];
    if (entry == null) return null;
    File? file;
    try {
      await _ensureRoot();
      file = _fileFor(entry.book, entry.chapter);
      if (!file.existsSync()) {
        _disk.remove(key);
        return null;
      }
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        await _dropCorrupt(key, file);
        return null;
      }
      return Chapter.fromJson(decoded);
    } on Object {
      // JSON 损坏或读盘失败：静默删除，回源。
      if (file != null) {
        await _dropCorrupt(key, file);
      } else {
        _disk.remove(key);
      }
      return null;
    }
  }

  Future<void> _dropCorrupt(String key, File file) async {
    _disk.remove(key);
    try {
      if (file.existsSync()) await file.delete();
    } on Object {
      // 删除失败忽略。
    }
    unawaited(_flushIndex());
  }

  Future<void> _writeDisk(
    String bookId,
    int chapter,
    String key,
    Chapter value,
  ) async {
    try {
      await _ensureRoot();
      final file = _fileFor(bookId, chapter);
      final encoded = jsonEncode(value.toJson());
      final bytes = utf8.encode(encoded).length;
      // 单章超过磁盘上限时直接放弃，避免写满后反复淘汰。
      if (diskLimitBytes > 0 && bytes > diskLimitBytes) return;
      await file.writeAsString(encoded, flush: false);
      _disk[key] = _DiskEntry(
        key: key,
        book: bookId,
        chapter: chapter,
        bytes: bytes,
        lastUsed: DateTime.now(),
      );
      await _prune();
      await _flushIndex();
    } on Object {
      // 磁盘写入失败不得影响阅读。
    }
  }

  void _touch(String key) {
    final entry = _disk[key];
    if (entry != null) entry.lastUsed = DateTime.now();
  }

  Future<void> _prune() async {
    if (_disk.isEmpty) return;
    final ordered = _disk.values.toList()
      ..sort((a, b) => a.lastUsed.compareTo(b.lastUsed));
    var totalBytes = ordered.fold<int>(0, (sum, e) => sum + e.bytes);
    var count = ordered.length;
    for (final entry in ordered) {
      final overCount = diskLimitChapters > 0 && count > diskLimitChapters;
      final overBytes = diskLimitBytes > 0 && totalBytes > diskLimitBytes;
      if (!overCount && !overBytes) break;
      _disk.remove(entry.key);
      count--;
      totalBytes -= entry.bytes;
      try {
        final file = _fileFor(entry.book, entry.chapter);
        if (file.existsSync()) await file.delete();
      } on Object {
        // 删除失败忽略，索引已剔除，不会再被命中。
      }
    }
  }

  Future<void> _flushIndex() async {
    try {
      final file = _indexFile;
      if (file == null) return;
      final payload = jsonEncode(
        _disk.values.map((e) => e.toJson()).toList(growable: false),
      );
      await file.writeAsString(payload, flush: false);
    } on Object {
      // 索引写入失败不影响正文缓存。
    }
  }
}
