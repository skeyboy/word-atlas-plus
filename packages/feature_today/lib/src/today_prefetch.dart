import 'package:cached_network_image/cached_network_image.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'today_controller.dart';

part 'today_prefetch.g.dart';

/// 进入 Today 页后的后台预取：预热今日 due/new 词所在的数据 chunk。
/// 延迟 800ms 让首帧渲染优先，异常全部静默，不阻塞、不影响 UI。
@riverpod
Future<void> todayPrefetch(Ref ref) async {
  final state = await ref.watch(todayControllerProvider.future);
  final ids = prefetchWordIds(due: state.dueIds, fresh: state.newIds);
  if (ids.isEmpty) return;
  await Future<void>.delayed(const Duration(milliseconds: 800));
  if (!ref.mounted) return;
  // 预取按当前插画风格取 URL：切到 classic 后预取的也是 classic 图。
  await WordPrefetcher(
    source: ref.read(atlasSourceProvider),
    thumbnail: (id) => CachedNetworkImageProvider(
      ref.read(illusImageUrlProvider((id: id, thumb: true))),
    ),
  ).warm(
    refs: state.wordRefs,
    ids: ids,
    chunkSize: state.info.chunk,
  );
}
