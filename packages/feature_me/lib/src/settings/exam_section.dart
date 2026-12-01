import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import '../me_controller.dart';

/// ME-11 考试计划：日期、目标分数、自动计划开关与 7 态状态文案（自 me_page 迁移）。
class ExamSection extends ConsumerWidget {
  const ExamSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final settings = ref.watch(appSettingsProvider);
    final actions = ref.read(meActionsProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: t.me.examPlan),
        Card(
          child: Column(
            children: [
              _examDateTile(context, ref, settings, actions, t),
              _bandTile(context, ref, settings, t),
              SwitchListTile(
                secondary: const Icon(Icons.auto_graph),
                title: Text(t.me.planAuto),
                value: settings.planAuto,
                onChanged: actions.setPlanAuto,
              ),
            ],
          ),
        ),
        _planHint(context, ref, t),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            t.me.planDisclaimer,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  /// 考试日期：选择 + 清除。
  Widget _examDateTile(BuildContext context, WidgetRef ref, AppSettings settings,
      MeActions actions, Translations t) {
    final parsed = parseExamDate(settings.examDate);
    return ListTile(
      leading: const Icon(Icons.event),
      title: Text(t.me.examDate),
      subtitle: Text(parsed == null ? t.me.notSet : HeatmapGrid.keyOf(parsed)),
      trailing: parsed == null
          ? null
          : IconButton(
              icon: const Icon(Icons.close),
              tooltip: t.common.cancel,
              onPressed: () => actions.setExamDate(''),
            ),
      onTap: () async {
        final initial = parsed ?? DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: initial,
          firstDate: DateTime(initial.year - 5),
          lastDate: DateTime(initial.year + 10),
        );
        if (picked != null) {
          await actions.setExamDate(HeatmapGrid.keyOf(picked));
        }
      },
    );
  }

  /// 目标分数：5.5 / 6 / 6.5 / 7 / 7.5 / 8。
  Widget _bandTile(BuildContext context, WidgetRef ref, AppSettings settings,
      Translations t) {
    const bands = [5.5, 6.0, 6.5, 7.0, 7.5, 8.0];
    String fmt(double v) => v == v.truncateToDouble() ? '${v.toInt()}' : '$v';
    return ListTile(
      leading: const Icon(Icons.flag),
      title: Text(t.me.targetBand),
      subtitle: Text(fmt(settings.targetBand)),
      onTap: () => showDialog(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: Text(t.me.targetBand),
          children: [
            for (final b in bands)
              SimpleDialogOption(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  ref.read(meActionsProvider.notifier).setTargetBand(b);
                },
                child: Text(fmt(b)),
              ),
          ],
        ),
      ),
    );
  }

  /// 状态提示：按 7 种分支取对应文案；自动计划接管时附「距考试 N 天」。
  Widget _planHint(BuildContext context, WidgetRef ref, Translations t) {
    final settings = ref.watch(appSettingsProvider);
    final plan = ref.watch(examPlanProvider).value;
    String? message;
    if (plan != null) {
      final planAuto = settings.planAuto;
      message = switch (plan.status) {
        ExamPlanStatus.none => planAuto ? t.me.planNoDate : t.me.planOff,
        ExamPlanStatus.passed => t.me.planPassed,
        ExamPlanStatus.today => t.me.planSprint,
        ExamPlanStatus.done => t.me.planDone,
        ExamPlanStatus.sprint => t.me.planSprint,
        ExamPlanStatus.behind => t.me.planBehind,
        ExamPlanStatus.ontrack => planAuto
            ? t.me.planAutoOn.replaceAll('{n}', '${plan.daily}')
            : t.me.planOff,
      };
    }
    final hasDate = settings.planAuto && settings.examDate.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasDate && plan?.left != null && plan!.left! >= 0)
          Padding(
            padding: const EdgeInsets.only(left: 16, top: 8),
            child: Text(
              t.me.daysLeft.replaceAll('{n}', '${plan.left}'),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.only(left: 16, top: 4, right: 16),
            child: Text(message, style: Theme.of(context).textTheme.bodySmall),
          )
        else
          const SizedBox(height: 8),
      ],
    );
  }
}
