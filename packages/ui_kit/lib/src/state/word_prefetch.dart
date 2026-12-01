import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:word_atlas_core/core.dart';

/// 选出需要预取的词 id：due 取前 [dueLimit] 个、fresh 取前 [freshLimit] 个，
/// 去重保序，due 排在 fresh 之前。
List<String> prefetchWordIds({
  required List<String> due,
  required List<String> fresh,
  int dueLimit = 4,
  int freshLimit = 6,
}) {
  final result = <String>[];
  final seen = <String>{};
  void collect(Iterable<String> ids, int limit) {
    for (final id in ids.take(limit)) {
      if (seen.add(id)) result.add(id);
    }
  }

  collect(due, dueLimit);
  collect(fresh, freshLimit);
  return result;
}

/// 由词的 order 计算需要预取的 chunk 索引集合（同 chunk 去重）；
/// [chunkSize] <= 0 时返回空集。
Set<int> prefetchChunkIndexes(Iterable<int> orders, int chunkSize) {
  if (chunkSize <= 0) return const <int>{};
  return orders.map((order) => order ~/ chunkSize).toSet();
}

/// 今日词数据与缩略图预取器：所有异常静默吞掉，不得影响 UI。
class WordPrefetcher {
  WordPrefetcher({
    required this.source,
    ImageProvider<Object> Function(String id)? thumbnail,
  }) : thumbnail =
           thumbnail ?? ((String id) => CachedNetworkImageProvider(source.imageUrl(id, thumb: true)));

  final AtlasSource source;

  /// 由词 id 生成预取图片（默认为缩略图）。
  final ImageProvider<Object> Function(String id) thumbnail;

  /// 按 [ids] 在 [refs] 中找到对应 order → 计算 chunk 索引 → 每个 chunk
  /// 只请求一次 [AtlasSource.loadChunk]；随后可选地用 [precacheImage]
  /// 预热缩略图（需要调用方传入 [context]，provider 层无 context 时仅预热数据）。
  Future<void> warm({
    BuildContext? context,
    required List<WordRef> refs,
    required List<String> ids,
    required int chunkSize,
    bool precacheImages = true,
  }) async {
    if (ids.isEmpty) return;
    final idSet = ids.toSet();
    final orders = [
      for (final ref in refs)
        if (idSet.contains(ref.id)) ref.order,
    ];
    try {
      final chunks = prefetchChunkIndexes(orders, chunkSize);
      await Future.wait(chunks.map(source.loadChunk));
    } catch (_) {
      // 数据预热失败静默，不影响 UI。
      return;
    }
    if (!precacheImages || context == null || !context.mounted) return;
    try {
      await Future.wait(ids.map((id) => precacheImage(thumbnail(id), context)));
    } catch (_) {
      // 图片预热失败静默，不影响 UI。
    }
  }

  /// 只预热缩略图，不加载 chunk：对每个 id 调 [precacheImage]，逐个 try/catch
  /// 静默；[context] 为空或未 mounted 时跳过，[ids] 为空或 [precache] 为
  /// false 时直接返回。
  Future<void> warmThumbnails(
    BuildContext? context, {
    required List<String> ids,
    bool precache = true,
  }) async {
    if (ids.isEmpty || !precache) return;
    for (final id in ids) {
      if (context == null || !context.mounted) return;
      try {
        await precacheImage(thumbnail(id), context);
      } catch (_) {
        // 缩略图预热失败静默，不影响 UI。
      }
    }
  }
}
