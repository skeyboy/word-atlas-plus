import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import '../exam_banner_data.dart';
import '../exam_banner_logic.dart';
import '../today_logic.dart';

/// Sheet 关闭结果：供横幅决定是否提示「已清除」。
enum ExamSheetResult { saved, cleared }

/// 考试计划设置弹层：日期、目标分、自动计划。
///
/// 桌面端（宽屏）同样使用底部弹层：约束 480 宽，内容居中。
Future<ExamSheetResult?> showExamSettingsSheet(BuildContext context) =>
    showModalBottomSheet<ExamSheetResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (_) => const ExamSettingsSheet(),
    );

class ExamSettingsSheet extends ConsumerStatefulWidget {
  const ExamSettingsSheet({super.key});

  @override
  ConsumerState<ExamSettingsSheet> createState() => _ExamSettingsSheetState();
}

class _ExamSettingsSheetState extends ConsumerState<ExamSettingsSheet> {
  static const List<double> _bands = [5.5, 6, 6.5, 7, 7.5, 8];

  late String _examDate;
  late double _band;
  late bool _auto;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(progressStoreProvider).settings;
    _examDate = settings.examDate;
    _band = settings.targetBand;
    _auto = settings.planAuto;
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final theme = Theme.of(context);
    final settings = ref.read(progressStoreProvider).settings;
    final plan = ref.watch(examPlanDataProvider).value;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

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
              Text(t.today.examSheetTitle, style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(t.today.examSheetHint, style: theme.textTheme.bodySmall),
              const SizedBox(height: 16),
              _dateTile(context, t),
              const SizedBox(height: 8),
              Text(t.today.examTarget, style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final band in _bands)
                    ChoiceChip(
                      label: Text(bandLabel(band)),
                      selected: _band == band,
                      onSelected: (_) => setState(() => _band = band),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.auto_graph),
                title: Text(t.me.planAuto),
                subtitle: Text(_autoHint(t, settings, plan?.daily)),
                value: _auto,
                onChanged: (v) => setState(() => _auto = v),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(t.today.examCancel),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _save,
                      child: Text(t.today.examSave),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dateTile(BuildContext context, Translations t) {
    final parsed = parseExamDate(_examDate);
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.event),
      title: Text(t.me.examDate),
      subtitle: Text(
        parsed == null ? t.me.notSet : examDateLabel(parsed, zh: zh),
      ),
      trailing: parsed == null
          ? null
          : IconButton(
              icon: const Icon(Icons.close),
              tooltip: t.common.close,
              onPressed: _clearDate,
            ),
      onTap: _pickDate,
    );
  }

  /// 开关提示：关闭时说明当前固定额度；开启时给出反推结果或待设置提示。
  String _autoHint(Translations t, AppSettings settings, int? daily) {
    if (!_auto) {
      return t.today.examFixedHint.replaceAll('{n}', '${settings.dailyNew}');
    }
    if (_examDate.isEmpty) return t.me.planNoDate;
    if (daily == null) return t.me.planAuto;
    return t.me.planAutoOn.replaceAll('{n}', '$daily');
  }

  Future<void> _pickDate() async {
    final initial = parseExamDate(_examDate) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(initial.year - 5),
      lastDate: DateTime(initial.year + 10),
    );
    if (picked != null && mounted) {
      setState(() => _examDate = dayKeyOf(picked));
    }
  }

  Future<void> _save() async {
    final settings = ref.read(progressStoreProvider).settings;
    await persistExamSettings(
      ref,
      settings.copyWith(examDate: _examDate, targetBand: _band, planAuto: _auto),
    );
    if (mounted) Navigator.of(context).pop(ExamSheetResult.saved);
  }

  /// 清除日期：写回空串并关闭（与保存一样立即持久化）。
  Future<void> _clearDate() async {
    final settings = ref.read(progressStoreProvider).settings;
    await persistExamSettings(ref, settings.copyWith(examDate: ''));
    if (mounted) Navigator.of(context).pop(ExamSheetResult.cleared);
  }
}
