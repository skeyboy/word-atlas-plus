import 'package:flutter/material.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import '../today_controller.dart';

/// Journey 卡上的动作，由页面负责导航。
enum JourneyAction { resume, start, reviewOnly, extraFive, viewLearned }

/// Journey 三态主卡：本轮未完成 / 今日学习 / 今日已完成。
///
/// 一张圆角卡承载文案、关键统计与 CTA，避免六宫格 StatCard 的信息噪音。
class JourneyCard extends StatelessWidget {
  const JourneyCard({super.key, required this.state, required this.onAction});

  final TodayState state;
  final ValueChanged<JourneyAction> onAction;

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;

    final title = switch ((state.resume, state.done)) {
      (true, _) => t.today.stateResume.replaceAll('{n}', '${state.remaining}'),
      (_, true) => t.today.stateDone,
      _ =>
        t.today.stateToday
            .replaceAll('{due}', '${state.dueIds.length}')
            .replaceAll('{fresh}', '${state.newIds.length}')
            .replaceAll('{minutes}', '${state.minutes}'),
    };
    final subtitle = state.done ? t.today.empty : null;

    final primary = switch ((state.resume, state.done)) {
      (true, _) => JourneyAction.resume,
      (_, true) => JourneyAction.viewLearned,
      _ => JourneyAction.start,
    };
    final primaryLabel = switch (primary) {
      JourneyAction.resume => t.today.kContinue,
      JourneyAction.viewLearned => t.today.viewLearned,
      _ => t.today.start,
    };
    final primaryIcon = switch (primary) {
      JourneyAction.resume || JourneyAction.start => Icons.play_arrow_rounded,
      _ => Icons.grid_view_rounded,
    };

    final secondary = switch ((state.resume, state.done)) {
      (true, _) => JourneyAction.viewLearned,
      (_, true) => state.canAddFive ? JourneyAction.extraFive : null,
      _ => state.dueIds.isNotEmpty ? JourneyAction.reviewOnly : null,
    };
    final secondaryLabel = switch (secondary) {
      JourneyAction.viewLearned => t.today.viewLearned,
      JourneyAction.extraFive => t.today.extraFive,
      JourneyAction.reviewOnly => t.today.reviewOnly,
      _ => '',
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AppPalette.of(
            context,
          ).accent.withValues(alpha: dark ? 0.42 : 0.5),
        ),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [
                  AppPalette.of(context).accent.withValues(alpha: 0.18),
                  theme.cardColor,
                ]
              : [
                  AppPalette.of(context).accentSoft.withValues(alpha: 0.5),
                  theme.cardColor,
                ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 16,
                color: AppPalette.of(context).accentText,
              ),
              const SizedBox(width: 6),
              Text(t.today.title, style: theme.textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: 10),
          Text(title, style: theme.textTheme.headlineMedium),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(subtitle, style: theme.textTheme.bodySmall),
          ],
          if (state.resume) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: state.sessionSteps == 0
                    ? 0
                    : (state.sessionSteps - state.remaining) /
                          state.sessionSteps,
                minHeight: 5,
                backgroundColor: AppPalette.of(
                  context,
                ).accent.withValues(alpha: 0.18),
                color: AppPalette.of(context).accentText,
              ),
            ),
          ],
          if (!state.resume) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                _Metric(value: '${state.dueIds.length}', label: t.today.review),
                _Metric(
                  value: '${state.newIds.length}',
                  label: t.today.newWords,
                ),
                _Metric(value: '${state.streak}', label: t.me.streak),
              ],
            ),
          ],
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => onAction(primary),
              icon: Icon(primaryIcon),
              label: Text(primaryLabel),
            ),
          ),
          if (secondary != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => onAction(secondary),
                child: Text(secondaryLabel),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 卡内单行统计：数值 + 说明，等宽分布，窄屏不溢出。
class _Metric extends StatelessWidget {
  const _Metric({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              color: AppPalette.of(context).accentText,
            ),
          ),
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
