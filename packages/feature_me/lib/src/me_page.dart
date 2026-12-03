import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'me_controller.dart';
import 'reading_activity_section.dart';
import 'settings/appearance_section.dart';
import 'settings/data_section.dart';
import 'settings/exam_section.dart';
import 'settings/learning_section.dart';

/// ME-11：Me 页只保留统计、热力图、复习预测与各设置 section 的组合；
/// 具体设置项分散在 lib/src/settings/ 下（外观/学习/考试/数据）。
@RoutePage()
class MePage extends ConsumerWidget {
  const MePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final stats = ref.watch(meStatsProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final maxF = stats.forecast.isEmpty
        ? 0
        : stats.forecast.reduce((a, b) => a > b ? a : b);

    return Scaffold(
      appBar: AppBar(title: Text(t.me.title)),
      body: ContentWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            Row(
              children: [
                Expanded(
                  child: StatCard(
                    value: '${stats.streak} ${t.me.days}',
                    label: t.me.streak,
                    color: AppPalette.of(context).success,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatCard(
                    value: '${stats.learned}',
                    label: t.me.learned,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatCard(
                    value: '${stats.mastered}',
                    label: t.me.mastered,
                    color: AppPalette.of(context).accentText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: StatCard(
                    value: stats.reviews == 0
                        ? t.me.noRecord
                        : '${(stats.accuracy * 100).toStringAsFixed(0)}%',
                    label: t.me.firstAccuracy,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatCard(
                    value: '${stats.minutes}',
                    label: t.me.minutes,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            SectionHeader(title: t.me.heatmap),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HeatmapGrid(
                      days: stats.days,
                      weeks: 20,
                      onDayTap: (key) {
                        final s = stats.days[key];
                        if (s == null || s.n + s.r + s.t == 0) return;
                        _showTip(
                          context,
                          '$key · ${t.today.newWords} ${s.n} · ${t.me.reviews} ${s.r}'
                          ' · ${t.me.minutes} ${s.t}',
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    Text(
                      t.me.heatmapHint,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            _forecastCard(context, t, stats, maxF, today),
            const SizedBox(height: 20),
            const ReadingActivitySection(),
            const SizedBox(height: 20),
            AppearanceSection(),
            const SizedBox(height: 8),
            LearningSection(),
            const SizedBox(height: 16),
            ExamSection(),
            const SizedBox(height: 16),
            DataSection(),
          ],
        ),
      ),
    );
  }

  /// 未来 7 天复习柱状预测。
  Widget _forecastCard(
    BuildContext context,
    Translations t,
    MeStats stats,
    int maxF,
    DateTime today,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: t.me.forecast),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: maxF == 0
                ? Text(
                    t.me.forecastEmpty,
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < stats.forecast.length; i++)
                        _forecastColumn(
                          context,
                          i == 0
                              ? t.me.today
                              : i == 1
                              ? t.me.tomorrow
                              : '${today.add(Duration(days: i)).month}/${today.add(Duration(days: i)).day}',
                          stats.forecast[i],
                          maxF,
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _forecastColumn(BuildContext context, String label, int n, int maxF) {
    return Column(
      children: [
        SizedBox(
          width: 28,
          height: 12 + (maxF == 0 ? 0.0 : n / maxF) * 70,
          child: Container(
            decoration: BoxDecoration(
              color: n == 0
                  ? AppPalette.of(context).muted.withValues(alpha: 0.3)
                  : AppPalette.of(context).accentText,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 10)),
      ],
    );
  }

  void _showTip(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}
