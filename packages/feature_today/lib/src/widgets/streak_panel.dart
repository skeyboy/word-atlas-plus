import 'dart:math';

import 'package:flutter/material.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import '../today_controller.dart';

/// Streak 面板：近 7 天作答柱状 + 今日答题环形 + mini-stats，全部取自 Progress。
class StreakPanel extends StatelessWidget {
  const StreakPanel({super.key, required this.state});

  final TodayState state;

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final theme = Theme.of(context);
    final target = max(1, state.answeredTarget);
    final ratio = (state.todayAnswered / target).clamp(0.0, 1.0);
    final scale = max(
      40,
      state.weekBars.fold<int>(0, (m, b) => max(m, b.answered)),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    t.today.streakPanel.replaceAll('{n}', '${state.streak}'),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Text(t.today.streakWeek, style: theme.textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 100,
                  child: Column(
                    children: [
                      RingProgress(
                        value: ratio,
                        size: 92,
                        stroke: 9,
                        center: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${state.todayAnswered}',
                              style: theme.textTheme.titleMedium,
                            ),
                            Text(
                              '/$target',
                              style: theme.textTheme.bodySmall,
                              maxLines: 1,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        t.today.todayGoal,
                        style: theme.textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: _bars(context, scale)),
              ],
            ),
            const SizedBox(height: 14),
            Divider(height: 1, color: theme.dividerColor),
            const SizedBox(height: 14),
            Row(
              children: [
                _MiniStat(value: '${state.totalLearned}', label: t.me.learned),
                _MiniStat(value: '${state.mastered}', label: t.me.mastered),
                _MiniStat(
                  value: '${state.totalWords}',
                  label: Localizations.localeOf(context).languageCode == 'zh'
                      ? '全部词汇'
                      : 'All words',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _bars(BuildContext context, int scale) {
    final theme = Theme.of(context);
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    return SizedBox(
      height: 84,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final bar in state.weekBars)
            Expanded(
              child: Semantics(
                label: '${bar.day.month}/${bar.day.day}: ${bar.answered}',
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      bar.answered == 0 ? '' : '${bar.answered}',
                      style: theme.textTheme.bodySmall?.copyWith(fontSize: 10),
                      maxLines: 1,
                    ),
                    const SizedBox(height: 2),
                    Container(
                      height: max(4, 38 * (bar.answered / scale)),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: bar.isToday
                            ? AppPalette.of(context).accent
                            : AppPalette.of(context).accentSoft,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      _weekday(bar.day.weekday, zh: zh),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10,
                        color: bar.isToday
                            ? AppPalette.of(context).accentText
                            : null,
                      ),
                      maxLines: 1,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _weekday(int weekday, {required bool zh}) {
    const zhLabels = ['一', '二', '三', '四', '五', '六', '日'];
    const enLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return (zh ? zhLabels : enLabels)[weekday - 1];
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: theme.textTheme.titleMedium),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
