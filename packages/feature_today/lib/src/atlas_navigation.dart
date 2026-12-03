import 'package:auto_route/auto_route.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart';

/// 图鉴在主 shell `AutoTabsRouter` 中的下标。
///
/// 必须与 `apps/*/lib/src/shell.dart` 的 tab 顺序（Today, Atlas, Read,
/// Practice, Me）保持一致；改 tab 顺序时同步这里。
const int atlasTabIndex = 1;

/// 切到「图鉴」tab，并把本次筛选带过去。
///
/// 为什么不是 `pushPath('/atlas?...')`：图鉴是 `MainShell` 的 tab 子路由，
/// 按 path push 时 auto_route 匹配到的顶层链是 `[MainShell(children: Atlas)]`，
/// 会给根栈再压一层新的 `MainShell`（pageCount 1→2）：返回键要多按一次、
/// 同一个 tab 出现两份实例、页面状态错乱。
///
/// 为什么不是 `navigatePath`：它第一次能复用 shell，但图鉴 tab 的 page key
/// 会随 query 改变，第二次起 `_navigateAll` 找不到同 key 的页面就静默不跳
/// （实测连续点两个话题只有第一个生效）。所以这里用 tab 控制器切页 + 一条
/// 显式请求交给 `AtlasPage`，既能重复生效，也不动根栈。
///
/// 独立挂载本包（没有 shell）时 /atlas 是根路由，直接 push 让页面从 query
/// 初始化即可。
void openAtlasTab(
  BuildContext context, {
  String? topic,
  String? level,
  String? view,
}) {
  final tabs = TabsRouterScope.of(context);
  if (tabs == null) {
    context.router.pushPath(_atlasPath(topic: topic, level: level, view: view));
    return;
  }
  ProviderScope.containerOf(context, listen: false)
      .read(atlasNavRequestProvider.notifier)
      .request(view: view, topic: topic, level: level);
  tabs.controller.setActiveIndex(atlasTabIndex);
}

String _atlasPath({String? topic, String? level, String? view}) {
  final query = <String>[
    if (topic != null && topic.isNotEmpty) 'topic=${Uri.encodeComponent(topic)}',
    if (level != null && level.isNotEmpty) 'level=${Uri.encodeComponent(level)}',
    if (view != null && view.isNotEmpty) 'view=${Uri.encodeComponent(view)}',
  ].join('&');
  return query.isEmpty ? '/atlas' : '/atlas?$query';
}
