import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import '../exam_banner_data.dart';
import '../exam_banner_logic.dart';
import 'exam_settings_sheet.dart';

/// 考试计划横幅：未设置 / 已过 / 当天 / 倒计时 四态。
///
/// 数据来自 [examPlanDataProvider]；加载中或失败时整体隐藏，
/// 不占用空间也不影响 Today 其它区块。
class ExamBanner extends ConsumerWidget {
  const ExamBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final settings = ref.watch(appSettingsProvider);

    // 未设置日期时无需等待词表：直接给入口，离线/词库加载失败也能设置。
    if (settings.examDate.isEmpty) {
      return _Shell(
        tooltip: t.today.examSetCta,
        onTap: () => _openSheet(context),
        child: _entryRow(context, t),
      );
    }

    final plan = ref.watch(examPlanDataProvider).value;
    if (plan == null) return const SizedBox.shrink();

    final scope = ref.watch(examScopeProvider).value;
    final zh = Localizations.localeOf(context).languageCode == 'zh';

    return switch (bannerKindOf(plan.status)) {
      ExamBannerKind.none => _Shell(
          tooltip: t.today.examSetCta,
          child: _entryRow(context, t),
          onTap: () => _openSheet(context),
        ),
      ExamBannerKind.passed => _Shell(
          status: plan.status,
          onTap: () => _openSheet(context),
          child: _passedBody(context, ref, t, plan),
        ),
      ExamBannerKind.today => _Shell(
          status: plan.status,
          onTap: () => _openSheet(context),
          child: _todayBody(context, t, settings, zh),
        ),
      ExamBannerKind.countdown => _Shell(
          status: plan.status,
          onTap: () => _openSheet(context),
          child: _countdownBody(context, t, settings, plan, scope),
        ),
    };
  }

  /// 打开 Sheet，清除时给出反馈。
  Future<void> _openSheet(BuildContext context) async {
    final result = await showExamSettingsSheet(context);
    if (result == ExamSheetResult.cleared && context.mounted) {
      final t = Translations.of(context);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t.today.examCleared)));
    }
  }

  /// 未设置：单行入口。
  Widget _entryRow(BuildContext context, Translations t) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(Icons.calendar_month_rounded, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            t.today.examSetCta,
            style: theme.textTheme.bodyMedium,
          ),
        ),
        const SizedBox(width: 8),
        Icon(Icons.chevron_right_rounded, color: theme.colorScheme.outline),
      ],
    );
  }

  /// 已过：过去 N 天 + 修改 / 清除。
  Widget _passedBody(
    BuildContext context,
    WidgetRef ref,
    Translations t,
    ExamPlan plan,
  ) {
    final theme = Theme.of(context);
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _eyebrow(theme, t, Icons.event_busy_rounded),
        const SizedBox(height: 8),
        Text(
          t.today.examPassed.replaceAll('{n}', '${-(plan.left ?? 0)}'),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(t.me.planPassed, style: theme.textTheme.bodySmall),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          alignment: WrapAlignment.end,
          children: [
            TextButton(
              onPressed: () => _openSheet(context),
              child: Text(t.today.examTapToEdit),
            ),
            TextButton(
              onPressed: () => _clearDate(context, ref),
              child: Text(zh ? '清除' : 'Clear'),
            ),
          ],
        ),
      ],
    );
  }

  /// 当天：日期 + 目标分 + 祝福语。
  Widget _todayBody(
    BuildContext context,
    Translations t,
    AppSettings settings,
    bool zh,
  ) {
    final theme = Theme.of(context);
    final date = parseExamDate(settings.examDate);
    final dateText = date == null ? '' : examDateLabel(date, zh: zh);
    final wish = zh ? '祝你顺利！' : 'Good luck!';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _eyebrow(theme, t, Icons.celebration_outlined),
        const SizedBox(height: 8),
        Text(
          t.today.examToday.replaceAll('{date}', dateText),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          '${t.me.targetBand} ${bandLabel(settings.targetBand)} · $wish',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        _disclaimer(theme, t),
      ],
    );
  }

  /// 倒计时：天数 + 标签 + 状态行 + 范围进度。
  Widget _countdownBody(
    BuildContext context,
    Translations t,
    AppSettings settings,
    ExamPlan plan,
    ExamScope? scope,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final left = plan.left ?? 0;
    final badges = examBadgesOf(plan);
    final accent = switch (plan.status) {
      ExamPlanStatus.behind => scheme.error,
      ExamPlanStatus.sprint => scheme.tertiary,
      _ => scheme.primary,
    };

    final statusLine = plan.status == ExamPlanStatus.done
        ? t.me.planDone
        : settings.planAuto
            ? t.today.examAutoHint.replaceAll('{n}', '${plan.daily}')
            : t.today.examFixedHint.replaceAll('{n}', '${settings.dailyNew}');
    final extraHint = switch (plan.status) {
      ExamPlanStatus.sprint => t.today.examSprintHint,
      ExamPlanStatus.behind => t.today.examBehindHint,
      _ => null,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _eyebrow(theme, t, Icons.event_available_rounded),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              t.today.examCountdown.replaceAll('{n}', '$left'),
              style: theme.textTheme.titleLarge,
            ),
            if (badges.sprint)
              _Badge(text: t.today.examSprint, color: scheme.tertiary),
            if (badges.behind)
              _Badge(text: t.today.examBehind, color: scheme.error),
          ],
        ),
        const SizedBox(height: 6),
        Text(statusLine, style: theme.textTheme.bodyMedium),
        if (extraHint != null) ...[
          const SizedBox(height: 2),
          Text(
            extraHint,
            style: theme.textTheme.bodySmall?.copyWith(color: accent),
          ),
        ],
        const SizedBox(height: 10),
        if (scope != null && scope.scope > 0) ...[
          _progressRow(context, t, settings, scope, accent),
          const SizedBox(height: 8),
        ],
        _disclaimer(theme, t),
      ],
    );
  }

  Widget _progressRow(
    BuildContext context,
    Translations t,
    AppSettings settings,
    ExamScope scope,
    Color accent,
  ) {
    final theme = Theme.of(context);
    final ratio = examProgressRatio(
      seen: scope.seen,
      unseen: scope.scope - scope.seen,
    );
    final range = examRangeLabel(
      startLevel: settings.startLevel,
      targetBand: settings.targetBand,
    );
    final label = t.today.examProgress
        .replaceAll('{range}', range)
        .replaceAll('{seen}', '${scope.seen}')
        .replaceAll('{scope}', '${scope.scope}');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 5,
            color: accent,
            backgroundColor: accent.withValues(alpha: 0.16),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  /// 清除考试日期并刷新，SnackBar 提示。
  Future<void> _clearDate(BuildContext context, WidgetRef ref) async {
    final settings = ref.read(progressStoreProvider).settings;
    await persistExamSettings(ref, settings.copyWith(examDate: ''));
    if (!context.mounted) return;
    final t = Translations.of(context);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(t.today.examCleared)));
  }

  Widget _eyebrow(ThemeData theme, Translations t, IconData icon) => Row(
        children: [
          Icon(icon, size: 16, color: theme.colorScheme.primary),
          const SizedBox(width: 6),
          Text(t.today.examBannerTitle, style: theme.textTheme.bodySmall),
        ],
      );

  Widget _disclaimer(ThemeData theme, Translations t) => Text(
        t.today.examDisclaimer,
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 11,
          color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
        ),
      );
}

/// 单张卡片外壳：统一圆角/描边/柔软底色，整卡可点。
class _Shell extends StatelessWidget {
  const _Shell({
    required this.child,
    required this.onTap,
    this.status,
    this.tooltip,
  });

  final Widget child;
  final VoidCallback onTap;

  /// 用于 sprint / behind 的柔和底色。
  final ExamPlanStatus? status;

  /// 长按提示；倒计时卡默认「修改考试计划」。
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final base = scheme.surfaceContainerHighest;
    final accent = switch (status) {
      ExamPlanStatus.sprint => scheme.tertiary,
      ExamPlanStatus.behind => scheme.error,
      _ => null,
    };
    final background = accent == null
        ? base
        : Color.alphaBlend(accent.withValues(alpha: dark ? 0.16 : 0.08), base);

    return Tooltip(
      message: tooltip ?? Translations.of(context).today.examTapToEdit,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: scheme.outline.withValues(alpha: 0.3),
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// 小标签（冲刺周 / 进度落后）。
class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}
