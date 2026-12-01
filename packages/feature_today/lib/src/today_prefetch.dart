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
  await WordPrefetcher(source: ref.read(atlasSourceProvider)).warm(
    refs: state.wordRefs,
    ids: ids,
    chunkSize: state.info.chunk,
  );
}
