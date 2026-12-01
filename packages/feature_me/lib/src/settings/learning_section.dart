import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import '../me_controller.dart';
import 'settings_format.dart';
import 'settings_widgets.dart';

/// 话题列表：(key, 显示名)。来自词库索引 topics；失败时为空列表。
final topicListProvider = FutureProvider<List<(String, String)>>((ref) async {
  final info = await ref.watch(atlasSourceProvider).loadIndex();
  // 每项为 (话题索引, 展示名)。索引与 `WordRef.topic` 同一套下标，
  // `AppSettings.routeTopic` 持久化索引字符串，core 据此过滤取新词。
  return [
    for (var i = 0; i < info.topics.length; i++)
      (
        '$i',
        info.topics[i].length > 1
            ? info.topics[i][1]
            : (info.topics[i].isNotEmpty ? info.topics[i][0] : ''),
      ),
  ];
});

/// ME-05/08 学习设置：起点、路线+话题、回想、自动播放、口音、拼写、
/// 每日新词（1–200 + 预设）、复习目标（85/90/95 三档）。
class LearningSection extends ConsumerWidget {
  const LearningSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final settings = ref.watch(appSettingsProvider);
    final actions = ref.read(meActionsProvider.notifier);
    final planLocked = settings.planAuto && settings.examDate.isNotEmpty;

    return Card(
      child: Column(
        children: [
          // 学习起点：0–5 六档，显示 A1..C2。
          ChoiceRow(
            icon: Icons.stairs,
            title: t.me.startLevel,
            hint: t.me.startLevelHint,
            value: cefrLabel(settings.startLevel),
            options: [
              for (var i = 0; i < cefrLabels.length; i++) ('$i', cefrLabels[i]),
            ],
            onChanged: (v) => actions.setStartLevel(int.parse(v)),
          ),
          _routeTile(context, ref, settings, actions, t),
          SwitchTile(
            icon: Icons.visibility_off,
            title: t.me.recall,
            subtitle: t.me.recallHint,
            value: settings.recall,
            onChanged: actions.setRecall,
          ),
          SwitchTile(
            icon: Icons.record_voice_over,
            title: t.me.autoplay,
            value: settings.autoplay,
            onChanged: actions.setAutoplay,
          ),
          // GAL-05 点亮动画：会话结尾 / 今日页的逐一点亮。
          SwitchTile(
            icon: Icons.auto_awesome,
            title: t.me.starLit,
            subtitle: t.me.starLitHint,
            value: settings.starLit,
            onChanged: (v) async {
              final store = ref.read(progressStoreProvider);
              await store.saveSettings(settings.copyWith(starLit: v));
              ref.invalidate(appSettingsProvider);
            },
          ),
          // 发音口音：英式 / 美式。
          ChoiceRow(
            icon: Icons.record_voice_over,
            title: t.me.accent,
            value: settings.accent,
            options: [
              (Accent.uk, 'UK'),
              (Accent.us, 'US'),
            ],
            onChanged: actions.setAccent,
          ),
          SwitchTile(
            icon: Icons.spellcheck,
            title: t.quiz.spell,
            value: settings.spell,
            onChanged: actions.setSpell,
          ),
          _dailyNewTile(context, ref, settings, planLocked),
          _retentionTile(context, ref, settings, t),
        ],
      ),
    );
  }

  /// 学习路线：难度顺序 / 按话题成组；选话题时附话题选择器。
  Widget _routeTile(BuildContext context, WidgetRef ref, AppSettings settings,
      MeActions actions, Translations t) {
    return Column(
      children: [
        ChoiceRow(
          icon: Icons.alt_route,
          title: t.me.route,
          hint: t.me.routeHint,
          value: settings.route,
          options: [
            ('sequential', t.me.routeSequential),
            ('topic', t.me.routeTopic),
          ],
          onChanged: actions.setRoute,
        ),
        if (settings.route == 'topic') _topicTile(context, ref, settings, actions, t),
      ],
    );
  }

  /// 话题选择：不限话题（''）+ 词库话题；加载失败静默，只显示「不限话题」。
  Widget _topicTile(BuildContext context, WidgetRef ref, AppSettings settings,
      MeActions actions, Translations t) {
    final topics =
        ref.watch(topicListProvider).asData?.value ?? const <(String, String)>[];
    final options = <(String, String)>[
      ('', t.me.routeTopicNone),
      ...topics.where((e) => e.$1.isNotEmpty),
    ];
    return ListTile(
      leading: const Icon(Icons.category),
      title: Text(t.me.routeTopic),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (v, label) in options)
              ChoiceChip(
                label: Text(label),
                selected: settings.routeTopic == v,
                onSelected: (_) => actions.setRouteTopic(v),
              ),
          ],
        ),
      ),
    );
  }

  /// 每日新词：1–200 + 预设；自动计划接管时仅禁用持久化写入。
  Widget _dailyNewTile(
      BuildContext context, WidgetRef ref, AppSettings settings, bool locked) {
    final t = Translations.of(context);
    final actions = ref.read(meActionsProvider.notifier);
    return ListTile(
      leading: const Icon(Icons.auto_stories),
      title: Text(t.me.dailyNew),
      isThreeLine: true,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Slider(
            value: settings.dailyNew.clamp(1, 200).toDouble(),
            min: 1,
            max: 200,
            label: '${settings.dailyNew}',
            onChanged:
                locked ? null : (v) => actions.setDailyNew(v.round().clamp(1, 200)),
          ),
          Row(
            children: [
              for (final preset in const [5, 10, 20, 30])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('$preset'),
                    selected: settings.dailyNew == preset,
                    onSelected: locked ? null : (_) => actions.setDailyNew(preset),
                  ),
                ),
              const Spacer(),
              Text(locked ? t.me.planLocked : '${settings.dailyNew}'),
            ],
          ),
        ],
      ),
    );
  }

  /// ME-08 复习目标：85% / 90% / 95% 三档 SegmentedButton，写回 retention。
  Widget _retentionTile(
      BuildContext context, WidgetRef ref, AppSettings settings, Translations t) {
    const options = [0.85, 0.90, 0.95];
    final retention = settings.retention;
    double current = options.first;
    for (final v in options) {
      if ((retention - v).abs() < (retention - current).abs()) current = v;
    }
    return ListTile(
      leading: const Icon(Icons.psychology),
      title: Text(t.me.retention),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.me.retentionHint, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          SegmentedButton<double>(
            segments: [
              for (final v in options)
                ButtonSegment(value: v, label: Text('${(v * 100).toStringAsFixed(0)}%')),
            ],
            selected: {current},
            onSelectionChanged: (selection) =>
                ref.read(meActionsProvider.notifier).setRetention(selection.first),
          ),
        ],
      ),
    );
  }
}
