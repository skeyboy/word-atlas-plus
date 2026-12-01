import 'package:word_atlas_core/core.dart';

/// 横幅的四种渲染形态：把 core 的 7 种 [ExamPlanStatus] 收敛为 UI 分支。
enum ExamBannerKind { none, passed, today, countdown }

/// 横幅形态判定（纯函数，便于单测）。
///
/// `done / sprint / behind / ontrack` 都渲染为倒计时卡，
/// 差异只体现在标签与提示行。
ExamBannerKind bannerKindOf(ExamPlanStatus status) => switch (status) {
      ExamPlanStatus.none => ExamBannerKind.none,
      ExamPlanStatus.passed => ExamBannerKind.passed,
      ExamPlanStatus.today => ExamBannerKind.today,
      ExamPlanStatus.done ||
      ExamPlanStatus.sprint ||
      ExamPlanStatus.behind ||
      ExamPlanStatus.ontrack =>
        ExamBannerKind.countdown,
    };

/// 倒计时卡顶部标签：冲刺周 / 进度落后（两者可同时出现）。
class ExamBadges {
  const ExamBadges({required this.sprint, required this.behind});

  final bool sprint;
  final bool behind;

  bool get any => sprint || behind;
}

/// 冲刺周：考前 7 天内（`0 < left <= 7`）才标；落后：状态为 behind。
ExamBadges examBadgesOf(ExamPlan plan) {
  final left = plan.left;
  return ExamBadges(
    sprint: left != null && left > 0 && left <= 7,
    behind: plan.status == ExamPlanStatus.behind,
  );
}

/// 范围进度比例；`scope == 0` 时返回 0，避免除零。
double examProgressRatio({required int seen, required int unseen}) {
  final scope = seen + unseen;
  if (scope <= 0) return 0;
  return (seen / scope).clamp(0.0, 1.0);
}

const List<String> _defaultCefr = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];

/// 展示用的 CEFR 上限下标（对应 0 基标签数组 A1..C2）。
///
/// core 注释已按数据集六档序更新为 `>=8→5(C2) / >=7→4(C1) / >=6→3(B2) / 否则→2(B1)`；
/// `WordRef.cefr` 即 `AtlasInfo.cefr` 下标（idx3 = B2），故展示直接取
/// [examTargetLevel]，与 `computeExamPlan` 的取词范围保持一致。
int examDisplayLevel(double band) => examTargetLevel(band);

/// 复习范围标签：`startLevel` 起点 → `targetBand` 对应的 CEFR 上限。
///
/// 例：起点 0 + 目标 6 → `A1–B2`（`cefr` 六档序，idx3 = B2）；起止相同时只显示单档。
/// [cefrLabels] 传入 `AtlasInfo.cefr`，缺失或长度不足时回退内置 A1–C2。
String examRangeLabel({
  required int startLevel,
  required double targetBand,
  List<String>? cefrLabels,
}) {
  final labels = (cefrLabels != null && cefrLabels.length >= _defaultCefr.length)
      ? cefrLabels
      : _defaultCefr;
  final from = startLevel.clamp(0, labels.length - 1);
  final to = examDisplayLevel(targetBand).clamp(0, labels.length - 1);
  if (from >= to) return labels[from];
  return '${labels[from]}–${labels[to]}';
}

/// 目标分展示：整数省略小数点（`6` 而非 `6.0`）。
String bandLabel(double v) => v == v.truncateToDouble() ? '${v.toInt()}' : '$v';

const List<String> _enMonths = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// 考试日期展示：中文「12月1日」，英文「Dec 1」。
String examDateLabel(DateTime date, {required bool zh}) => zh
    ? '${date.month}月${date.day}日'
    : '${_enMonths[date.month - 1]} ${date.day}';
