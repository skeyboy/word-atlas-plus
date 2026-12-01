import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import '../exam_banner_data.dart';
import '../learning_prefs.dart';

/// 图鉴索引：话题列表与 CEFR 标签来源（`AtlasSource.loadIndex` 内部已缓存）。
final atlasInfoProvider = FutureProvider<AtlasInfo>(
  (ref) => ref.watch(atlasSourceProvider).loadIndex(),
);

/// 学习偏好弹层：起点级别、路线、话题。
///
/// 与考试设置弹层同一范式：底部弹层、宽屏约束 480 居中、保存写回
/// [progressStoreProvider] 并刷新派生数据。
Future<void> showLearningPrefs(
  BuildContext context,
  WidgetRef ref, {
  required List<List<String>> topics,
  required Map<int, String> cefrLabels,
  bool planAuto = false,
  int? planAutoFrom,
}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (_) => LearningPrefsSheet(
        topics: topics,
        cefrLabels: cefrLabels,
        planAuto: planAuto,
        planAutoFrom: planAutoFrom,
      ),
    );

class LearningPrefsSheet extends ConsumerStatefulWidget {
  const LearningPrefsSheet({
    super.key,
    required this.topics,
    required this.cefrLabels,
    this.planAuto = false,
    this.planAutoFrom,
  });

  /// `AtlasInfo.topics`（`[key, 显示名]` 列表的列表）。
  final List<List<String>> topics;

  /// 级别序号 → 标签（来自 `AtlasInfo.cefr`）。
  final Map<int, String> cefrLabels;

  /// 自动计划开启时起点档位受计划约束（低于 [planAutoFrom] 禁选）。
  final bool planAuto;
  final int? planAutoFrom;

  @override
  ConsumerState<LearningPrefsSheet> createState() => _LearningPrefsSheetState();
}

class _LearningPrefsSheetState extends ConsumerState<LearningPrefsSheet> {
  late int _startLevel;
  late String _route;
  late String _routeTopic;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(progressStoreProvider).settings;
    _startLevel = settings.startLevel.clamp(0, 5).toInt();
    _route = settings.route;
    _routeTopic = settings.routeTopic;
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    final startOptions = startLevelOptions(
      current: _startLevel,
      cefrLabels: widget.cefrLabels,
      currentNote: t.today.routeCurrent,
      planAuto: widget.planAuto,
      planAutoFrom: widget.planAutoFrom,
      planAutoNote: t.me.planAuto,
    );
    final routeOpts = routeOptions(
      sequentialLabel: t.today.prefsRouteSequential,
      topicLabel: t.today.prefsRouteTopic,
    );
    final topicOpts = topicOptions(
      topics: widget.topics,
      current: _routeTopic,
      anyLabel: t.today.prefsTopicAny,
      currentNote: t.today.routeCurrent,
    );

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(t.today.prefsTitle, style: theme.textTheme.titleLarge),
              ),
              const SizedBox(height: 16),
              _sectionLabel(theme, t.today.prefsStart),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in startOptions)
                    Semantics(
                      button: true,
                      label: option.note == null
                          ? option.label
                          : '${option.label}，${option.note}',
                      child: ChoiceChip(
                        label: Text(option.label),
                        selected: _startLevel == option.value,
                        onSelected: option.enabled
                            ? (_) => setState(() => _startLevel = option.value)
                            : null,
                      ),
                    ),
                ],
              ),
              if (widget.planAuto && startOptions.any((o) => !o.enabled))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${t.me.planAuto} · ${t.today.prefsStartHint}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              const SizedBox(height: 12),
              _sectionLabel(theme, t.today.prefsRoute),
              Wrap(
                spacing: 8,
                children: [
                  for (final option in routeOpts)
                    Semantics(
                      button: true,
                      label: option.label,
                      child: ChoiceChip(
                        label: Text(option.label),
                        selected: _route == option.value,
                        onSelected: (_) => setState(() {
                          _route = option.value;
                          if (_route != 'topic') _routeTopic = '';
                        }),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _sectionLabel(theme, t.today.prefsTopic),
              // 话题多时限高滚动，避免弹层撑满屏幕。
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final option in topicOpts)
                        Semantics(
                          button: true,
                          label: option.note == null
                              ? option.label
                              : '${option.label}，${option.note}',
                          child: ChoiceChip(
                            label: Text(option.label),
                            selected: _routeTopic == option.value,
                            onSelected: (_) =>
                                setState(() => _routeTopic = option.value),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(t.today.prefsStartHint, style: theme.textTheme.bodySmall),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _save,
                  child: Text(t.today.prefsDone),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(ThemeData theme, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Semantics(
          header: true,
          child: Text(text, style: theme.textTheme.titleSmall),
        ),
      );

  Future<void> _save() async {
    final settings = ref.read(progressStoreProvider).settings;
    final next = applyLearningPrefs(
      settings,
      startLevel: _startLevel,
      route: _route,
      routeTopic: _routeTopic,
    );
    await persistExamSettings(ref, next);
    if (mounted) Navigator.of(context).pop();
  }
}
