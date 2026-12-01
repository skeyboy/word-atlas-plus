import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_localization/localization.dart';

import 'galaxy_controller.dart';
import 'galaxy_view.dart';
import 'pending_learn_ids.dart';

/// 独立星图页（兼容壳）。
///
/// 绘制与交互已下沉到无业务依赖的 [GalaxyView]；本页仅负责提供宿主注入回调，
/// 未注入时用包内 [pendingLearnIdsProvider] + `/learn` 路由兜底，
/// 因此 feature_galaxy 不再依赖 feature_learn / feature_atlas。
@RoutePage()
class GalaxyPage extends ConsumerWidget {
  const GalaxyPage({
    super.key,
    this.onStartLearning,
    this.onWordTap,
  });

  /// 宿主可注入「送入学习」，传该话题尚未学习的词 id。
  final ValueChanged<List<String>>? onStartLearning;

  /// 宿主可注入词卡展示；未提供时用简单 bottom sheet 展示 word/zh。
  final ValueChanged<String>? onWordTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final startLearning = onStartLearning ?? (ids) {
      ref.read(pendingLearnIdsProvider.notifier).set(ids.join(','));
      context.router.pushPath('/learn');
    };
    final wordTap = onWordTap ?? (id) => _showSimpleWord(context, ref, id);

    return Scaffold(
      appBar: AppBar(title: Text(t.galaxy.title)),
      body: SafeArea(
        child: GalaxyView(
          showStats: true,
          onWordTap: wordTap,
          onStartLearning: startLearning,
        ),
      ),
    );
  }

  /// 无外部词卡能力时的最小兜底：从同包 galaxyController 取 word/zh 展示。
  void _showSimpleWord(BuildContext context, WidgetRef ref, String id) {
    Star? star;
    for (final s in ref.read(galaxyControllerProvider).value?.stars ?? const <Star>[]) {
      if (s.id == id) {
        star = s;
        break;
      }
    }
    final theme = Theme.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(star?.word ?? id, style: theme.textTheme.displaySmall),
              if (star != null) ...[
                const SizedBox(height: 8),
                Text(star.zh, style: theme.textTheme.bodyLarge),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
