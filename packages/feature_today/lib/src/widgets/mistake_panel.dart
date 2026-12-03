import 'package:flutter/material.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import '../mistake_stats.dart';

/// 错词统计面板：今日 / 累计错词数与正确率（DayStat 口径），并作为重练入口。
class MistakePanel extends StatelessWidget {
  const MistakePanel({super.key, required this.stats, required this.onRetry});

  final MistakeStats stats;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.replay_rounded,
                  size: 16,
                  color: AppPalette.of(context).accentText,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    t.today.mistakePanelTitle,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Text(
                  '${stats.mistakeBookCount}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppPalette.of(context).accentText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _Stat(
                  value: '${stats.todayWrong}',
                  label: t.today.mistakeToday,
                ),
                _Stat(
                  value: '${stats.totalWrong}',
                  label: t.today.mistakeTotal,
                ),
                _Stat(
                  value: '${stats.todayAccuracy}%',
                  label: t.today.mistakeAccuracyToday,
                ),
                _Stat(value: '${stats.totalAccuracy}%', label: t.me.accuracy),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonal(
                onPressed: stats.canRetry ? onRetry : null,
                child: Text(
                  stats.canRetry
                      ? t.today.mistakeRetry.replaceAll(
                          '{n}',
                          '${stats.retryIds.length}',
                        )
                      : t.today.mistakeEmpty,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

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
