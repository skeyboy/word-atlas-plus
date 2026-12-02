import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 阅读活跃度数据源：手写 provider，避免新增生成物。
///
/// 读数来自 ProgressStore.progress.drills；progressStream 是一次性 Stream，
/// 答题写回后由对应 controller invalidate，这里 watch 它以触发重算。
final readingStatsProvider = Provider<ReadingStats>((ref) {
  final store = ref.watch(progressStoreProvider);
  ref.watch(progressStreamProvider);
  return computeReadingStats(
    drills: store.progress.drills,
    now: DateTime.now().millisecondsSinceEpoch,
  );
});

/// 阅读活跃度统计卡：复用 Me 页的 StatCard / RingProgress / SectionHeader 风格。
class ReadingActivitySection extends ConsumerWidget {
  const ReadingActivitySection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final stats = ref.watch(readingStatsProvider);
    final textTheme = Theme.of(context).textTheme;
    final percent = '${(stats.perfectRate * 100).toStringAsFixed(0)}%';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: t.me.readingActivity),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Column(
                      children: [
                        RingProgress(
                          value: stats.perfectRate,
                          center: Text(percent, style: textTheme.titleSmall),
                        ),
                        const SizedBox(height: 4),
                        Text(t.me.readingPerfectRate, style: textTheme.bodySmall),
                      ],
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${t.me.readingLevel} · ${_levelLabel(t, stats.level)}',
                              style: textTheme.titleMedium),
                          const SizedBox(height: 4),
                          Text(t.me.readingLevelHint, style: textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: StatCard(
                          value: '${stats.articlesPracticed}',
                          label: t.me.readingArticles),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: StatCard(
                          value: '${stats.rounds}', label: t.me.readingRounds),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: StatCard(
                          value: '${stats.perfectRounds}',
                          label: t.me.readingPerfectRounds),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: StatCard(
                          value: '${stats.activeDays7}',
                          label: t.me.readingActiveDays7),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: StatCard(
                        value: '${stats.streak} ${t.me.days}',
                        label: t.me.readingStreak,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${t.me.readingLastPractice}：${stats.lastPracticeAt == 0 ? t.me.noRecord : _formatAt(stats.lastPracticeAt)}',
                  style: textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

String _levelLabel(Translations t, ReadingActivityLevel level) => switch (level) {
      ReadingActivityLevel.none => t.me.readingLevelNone,
      ReadingActivityLevel.light => t.me.readingLevelLight,
      ReadingActivityLevel.steady => t.me.readingLevelSteady,
      ReadingActivityLevel.avid => t.me.readingLevelAvid,
    };

String _formatAt(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}
