import '../domain/atlas.dart';
import '../domain/progress.dart';

/// 考试计划状态（与规格 §1.5 的 7 种分支一一对应）。
enum ExamPlanStatus { none, passed, today, done, sprint, behind, ontrack }

/// 考试计划反推结果。
class ExamPlan {
  const ExamPlan({
    required this.status,
    required this.daily,
    required this.effectiveDaily,
    required this.unseen,
    required this.learnDays,
    this.left,
  });

  /// 距考试天数（examDate - today，未设置或无法解析为 null）。
  final int? left;

  /// 计划范围内尚未学习的词数。
  final int unseen;

  /// 考前预留 7 天冲刺后剩余的可学新词天数。
  final int learnDays;

  /// 反推出的每日新词数（已 clamp 到 5–60；done/sprint 时为 0）。
  final int daily;

  /// 实际生效的每日新词数：自动计划接管时为 [daily]，否则为 settings.dailyNew。
  final int effectiveDaily;

  final ExamPlanStatus status;

  /// 自动计划是否真正接管今日新词额度。
  bool get autoActive =>
      status != ExamPlanStatus.none && status != ExamPlanStatus.passed;
}

/// 目标分数 → CEFR 上限索引（下标对应 `AtlasInfo.cefr`：A1=0…C2=5）。
/// >=8→5(C2)  >=7→4(C1)  >=6→3(B2)  否则→2(B1)。
///
/// 注意：调研文档把 idx3 注为 B1，实际数据集 `cefr` 为
/// `[A1, A2, B1, B2, C1, C2]`，idx3 = B2；公式本身按索引取值，无需偏移。
int examTargetLevel(double band) {
  if (band >= 8) return 5;
  if (band >= 7) return 4;
  if (band >= 6) return 3;
  return 2;
}

/// 解析 ISO `yyyy-MM-dd` 考试日期；空串或格式非法一律按未设置处理。
DateTime? parseExamDate(String raw) {
  if (raw.isEmpty) return null;
  final d = DateTime.tryParse(raw);
  if (d == null) return null;
  return DateTime(d.year, d.month, d.day);
}

/// 日期 → `yyyy-MM-dd` key（与 core 进度存储口径一致）。
String _dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 按规格 §1.5 由考试日期 + 目标分反推每日新词计划。
///
/// 公式：
/// - `left` = examDate - today（天）；
/// - `reserve` = min(7, max(0, left))，考前预留 7 天只复习；
/// - `learnDays` = max(0, left - reserve)；
/// - `need` = ceil((unseen + doneToday) / learnDays)；
/// - `daily` = unseen == 0 || learnDays == 0 ? 0 : clamp(need, 5, 60)。
ExamPlan computeExamPlan({
  required List<WordRef> refs,
  required Progress progress,
  required AppSettings settings,
  required DateTime today,
}) {
  final dateOnly = DateTime(today.year, today.month, today.day);
  final exam = parseExamDate(settings.examDate);
  final int? left = exam == null ? null : exam.difference(dateOnly).inDays;

  final top = examTargetLevel(settings.targetBand);
  final from = settings.startLevel.clamp(0, 5).toInt();
  final inScope = refs.where((w) => w.cefr >= from && w.cefr <= top).toList();
  final seen = inScope.where((w) => progress.cards.containsKey(w.id)).length;
  final unseen = inScope.length - seen;

  final todayKey = _dayKey(dateOnly);
  final doneToday = progress.days[todayKey]?.n ?? 0;

  final reserve = left == null ? 0 : left.clamp(0, 7);
  final learnDays = left == null ? 0 : (left - reserve) < 0 ? 0 : left - reserve;

  final need = learnDays > 0 ? ((unseen + doneToday) / learnDays).ceil() : 0;
  final daily = unseen == 0 || learnDays == 0 ? 0 : need.clamp(5, 60).toInt();

  final status = _statusOf(left, unseen, learnDays, need, progress, dateOnly);
  final auto =
      settings.planAuto && settings.examDate.isNotEmpty && left != null && left >= 0;
  final effectiveDaily = auto ? daily : settings.dailyNew;

  return ExamPlan(
    status: status,
    daily: daily,
    effectiveDaily: effectiveDaily,
    unseen: unseen,
    learnDays: learnDays,
    left: left,
  );
}

ExamPlanStatus _statusOf(
  int? left,
  int unseen,
  int learnDays,
  int need,
  Progress progress,
  DateTime today,
) {
  if (left == null) return ExamPlanStatus.none;
  if (left < 0) return ExamPlanStatus.passed;
  if (left == 0) return ExamPlanStatus.today;
  if (unseen == 0) return ExamPlanStatus.done;
  if (learnDays == 0) return ExamPlanStatus.sprint;
  if (need > 60) return ExamPlanStatus.behind;
  // 近 7 天有学习活动，且 7 日均新词量低于计划的 60% → 进度落后。
  var recentNew = 0;
  var hasActivity = false;
  for (var i = 0; i < 7; i++) {
    final s = progress.days[_dayKey(today.subtract(Duration(days: i)))];
    if (s == null) continue;
    recentNew += s.n;
    if (s.n + s.r > 0) hasActivity = true;
  }
  final avg = recentNew / 7;
  if (hasActivity && avg < need * 0.6) return ExamPlanStatus.behind;
  return ExamPlanStatus.ontrack;
}
