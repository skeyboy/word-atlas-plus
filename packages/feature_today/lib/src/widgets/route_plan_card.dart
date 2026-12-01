import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import '../exam_banner_data.dart';
import '../route_plan.dart';
import 'learning_prefs_sheet.dart';

/// 学习路线六站：每站双进度（已学 / 掌握），旗标标记当前起点，点击跳图鉴对应级别。
class RoutePlanCard extends ConsumerStatefulWidget {
  const RoutePlanCard({super.key, required this.cefrLabels});

  /// `AtlasInfo.cefr`（下标即级别序号）。
  final List<String> cefrLabels;

  @override
  ConsumerState<RoutePlanCard> createState() => _RoutePlanCardState();
}

class _RoutePlanCardState extends ConsumerState<RoutePlanCard> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// 打开学习偏好弹层：话题与 CEFR 标签取自图鉴索引，
  /// 自动计划开启时起点档位受计划起点约束（不可下调）。
  Future<void> _openPrefs() async {
    final settings = ref.read(progressStoreProvider).settings;
    final info = await ref.read(atlasInfoProvider.future);
    if (!mounted) return;
    await showLearningPrefs(
      context,
      ref,
      topics: info.topics,
      cefrLabels: cefrLabelsOf(widget.cefrLabels),
      planAuto: settings.planAuto,
      planAutoFrom: settings.planAuto
          ? settings.startLevel.clamp(0, 5).toInt()
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final theme = Theme.of(context);
    final refs = ref.watch(wordRefsProvider);
    final cards =
        ref.watch(progressStreamProvider).value?.cards ??
        const <String, CardState>{};
    final currentLevel = currentLevelOf(ref.watch(appSettingsProvider));

    return switch (refs) {
      AsyncData(:final value) when value.isEmpty => const SizedBox.shrink(),
      AsyncError() => const SizedBox.shrink(),
      AsyncData(:final value) => _panel(
        context,
        t,
        theme,
        buildLevelStats(
          refs: value,
          cards: cards,
          cefrLabels: cefrLabelsOf(widget.cefrLabels),
        ),
        currentLevel,
      ),
      _ => _skeleton(theme),
    };
  }

  /// 加载中的骨架：固定高度占位，避免内容跳动。
  Widget _skeleton(ThemeData theme) => Container(
    height: 128,
    decoration: BoxDecoration(
      color: theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: theme.colorScheme.outline.withValues(alpha: 0.3),
      ),
    ),
  );

  Widget _panel(
    BuildContext context,
    Translations t,
    ThemeData theme,
    List<LevelStat> stats,
    int currentLevel,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: t.today.routePlan,
            trailing: IconButton(
              icon: const Icon(Icons.tune, size: 20),
              tooltip: t.today.prefsTitle,
              onPressed: _openPrefs,
            ),
          ),
          Text(t.today.routeHint, style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              // 窄屏横向滚动（滚动条本身即滑动提示）；宽屏等分六站。
              if (constraints.maxWidth < 560) {
                return Scrollbar(
                  controller: _scroll,
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    controller: _scroll,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        for (final stat in stats)
                          SizedBox(
                            width: 104,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: _station(context, stat, currentLevel),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < stats.length; i++)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: i == stats.length - 1 ? 0 : 8,
                        ),
                        child: _station(context, stats[i], currentLevel),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _station(BuildContext context, LevelStat stat, int currentLevel) {
    final t = Translations.of(context);
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final current = stat.level == currentLevel;
    final track = theme.colorScheme.outline.withValues(alpha: 0.22);

    return Semantics(
      button: true,
      label: current ? '${stat.label}, ${t.today.routeCurrent}' : stat.label,
      hint: t.today.routeTap,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => context.router.pushPath(
            '/atlas?level=${Uri.encodeComponent(stat.label)}',
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        stat.label,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: current ? accent : null,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (current) ...[
                      const SizedBox(width: 4),
                      Icon(Icons.flag_rounded, size: 14, color: accent),
                    ],
                  ],
                ),
                SizedBox(
                  height: 16,
                  child: current
                      ? Text(
                          t.today.routeCurrent,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: accent,
                            fontSize: 10,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        )
                      : null,
                ),
                _Meter(
                  label: t.today.routeSeen,
                  value: stat.seen,
                  total: stat.total,
                  color: accent.withValues(alpha: 0.55),
                  track: track,
                ),
                const SizedBox(height: 8),
                _Meter(
                  label: t.today.routeMastered,
                  value: stat.mastered,
                  total: stat.total,
                  color: accent,
                  track: track,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 单条进度：标签 + `已/总` + 细进度条。
class _Meter extends StatelessWidget {
  const _Meter({
    required this.label,
    required this.value,
    required this.total,
    required this.color,
    required this.track,
  });

  final String label;
  final int value;
  final int total;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(fontSize: 10);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                label,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              '$value/$total',
              style: style?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
              ),
              maxLines: 1,
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : (value / total).clamp(0.0, 1.0),
            minHeight: 4,
            backgroundColor: track,
            color: color,
          ),
        ),
      ],
    );
  }
}
