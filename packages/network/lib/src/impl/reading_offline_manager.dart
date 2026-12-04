import 'package:word_atlas_core/core.dart';

import 'reading_asset_cache.dart';

/// Reading 离线包批量预下载结果。
///
/// 单篇失败不影响其它文章；[succeeded] / [failed] 保持输入顺序（去重后）。
class ReadingOfflinePackResult {
  const ReadingOfflinePackResult({
    this.succeeded = const <String>[],
    this.failed = const <String>[],
    this.bytes = 0,
    this.errors = const <String, String>{},
  });

  final List<String> succeeded;
  final List<String> failed;

  /// 本次实际落盘的字节总数。
  final int bytes;

  /// 失败文章 id → 失败原因。
  final Map<String, String> errors;

  int get total => succeeded.length + failed.length;

  bool get success => failed.isEmpty;

  static const ReadingOfflinePackResult empty = ReadingOfflinePackResult();
}

/// Reading 离线包对指定文章的覆盖度。
class ReadingOfflineCoverage {
  const ReadingOfflineCoverage({
    required this.cached,
    required this.total,
    this.bytes = 0,
  });

  /// 已缓存篇数。
  final int cached;

  /// 查询的文章总数。
  final int total;

  /// 已缓存文章占用的字节数。
  final int bytes;

  bool get complete => total > 0 && cached == total;

  static const ReadingOfflineCoverage empty =
      ReadingOfflineCoverage(cached: 0, total: 0);
}

/// Reading 离线短文包预下载（roadmap §13 候选）。
///
/// 逐篇确认线上可读（[ReadingSource.loadReading] 同时预热数据源内存缓存），
/// 再由 [ReadingAssetCache] 把静态 JSON 落盘；已缓存文章直接跳过。
/// 所有 IO / 网络 / 解析异常按单篇失败汇总，方法本身不抛出。
class ReadingOfflineManager {
  ReadingOfflineManager(this._cache, this._source);

  final ReadingAssetCache _cache;
  final ReadingSource _source;

  /// 资产缓存本身，供 UI 单独查询 / 渲染。
  ReadingAssetCache get cache => _cache;

  /// 单篇预下载：已缓存（磁盘已落盘）直接成功返回 null；
  /// 未缓存则在线校验（[ReadingSource.loadReading] 同时预热数据源内存缓存）
  /// 并由 [ReadingAssetCache] 落盘。
  ///
  /// 成功返回 null；任何 IO / 网络 / 解析异常返回失败原因字符串，方法本身
  /// 不抛出。失败不是永久状态：调用方（批量循环、进程级下载协调器的
  /// 后台续传）可随时对同一篇重试，已落盘的篇目会经磁盘存在性检查跳过。
  Future<String?> ensureOfflineArticle(String id) async {
    try {
      if (!ReadingAssetCache.isValidId(id)) {
        throw FormatException('非法文章 id：$id');
      }
      if (!await _cache.exists(id)) {
        // 在线校验并预热详情内存缓存；失败即按单篇失败处理。
        await _source.loadReading(id);
        final file = await _cache.fetchArticle(id);
        if (file == null) throw StateError('文章 JSON 落盘失败：$id');
      }
      return null;
    } on Object catch (e) {
      return '$e';
    }
  }

  /// 批量预下载；[onProgress] 在每篇处理完成后回调（done 含当前篇）。
  Future<ReadingOfflinePackResult> ensureOfflinePack(
    List<String> ids, {
    void Function(int done, int total)? onProgress,
  }) async {
    final unique = <String>{};
    for (final id in ids) {
      unique.add(id);
    }
    final total = unique.length;
    // 批量打包前先把磁盘 LRU 上限抬高到本次文章数，避免逐篇写入时
    // 把同批刚下好的文章淘汰掉；只增不减，失败不影响打包。
    _cache.ensureOfflinePackCapacity(articles: ids.length);
    final succeeded = <String>[];
    final failed = <String>[];
    final errors = <String, String>{};
    var bytes = 0;
    var done = 0;

    for (final id in unique) {
      final error = await ensureOfflineArticle(id);
      if (error == null) {
        bytes += await _cache.bytesOf(id);
        succeeded.add(id);
      } else {
        failed.add(id);
        errors[id] = error;
      }
      done++;
      try {
        onProgress?.call(done, total);
      } on Object {
        // 进度回调异常不影响打包。
      }
    }

    return ReadingOfflinePackResult(
      succeeded: succeeded,
      failed: failed,
      bytes: bytes,
      errors: errors,
    );
  }

  /// 当前已缓存的文章 id（升序）。
  Future<List<String>> cachedIds() => _cache.cachedIds();

  /// 指定文章是否已缓存。
  Future<bool> isCached(String id) => _cache.exists(id);

  /// 指定文章集合的离线覆盖度；重复 id 只计一次。
  Future<ReadingOfflineCoverage> coverage(List<String> ids) async {
    final unique = <String>{};
    for (final id in ids) {
      unique.add(id);
    }
    var cached = 0;
    var bytes = 0;
    for (final id in unique) {
      if (!await _cache.exists(id)) continue;
      cached++;
      bytes += await _cache.bytesOf(id);
    }
    return ReadingOfflineCoverage(cached: cached, total: unique.length, bytes: bytes);
  }

  /// 删除单篇离线缓存，返回是否真的删除了文件。
  Future<bool> deletePack(String id) => _cache.delete(id);

  /// 清空全部离线缓存，并把容量回落到缓存构造时的默认值。
  Future<void> clearAll() async {
    await _cache.clear();
    await _cache.restoreDefaultCapacity(deleteOverflow: true);
  }
}
