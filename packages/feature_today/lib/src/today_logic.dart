import 'package:word_atlas_core/core.dart';

/// 时段划分：0–5 凌晨 / 5–11 上午 / 11–13 中午 / 13–18 下午 / 18–24 晚上。
enum Daypart { dawn, morning, noon, afternoon, evening }

Daypart daypartOf(DateTime now) {
  final hour = now.hour;
  if (hour < 5) return Daypart.dawn;
  if (hour < 11) return Daypart.morning;
  if (hour < 13) return Daypart.noon;
  if (hour < 18) return Daypart.afternoon;
  return Daypart.evening;
}

/// 日期 eyebrow：中文「12月1日 · 周一」，英文「Dec 1 · Mon」。
String dayEyebrow(DateTime now, {required bool zh}) {
  final weekday = now.weekday; // 1 = 周一
  if (zh) return '${now.month}月${now.day}日 · ${_zhWeekdays[weekday - 1]}';
  return '${_enMonths[now.month - 1]} ${now.day} · ${_enWeekdays[weekday - 1]}';
}

const _zhWeekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
const _enWeekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _enMonths = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// `yyyy-MM-dd`，与 Progress.days 的键一致。
String dayKeyOf(DateTime now) =>
    '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

/// 今日一词：按日期哈希选词，同日稳定。
///
/// 优先 `cefr>=2` 且有插画的词，其次 `cefr>=2`，最后全库兜底。
WordRef? wordOfTheDay(List<WordRef> refs, DateTime day) {
  if (refs.isEmpty) return null;
  final pools = [
    refs.where((r) => r.cefr >= 2 && MediaFlag.has(r.media, MediaFlag.img)).toList(),
    refs.where((r) => r.cefr >= 2).toList(),
    refs,
  ];
  final pool = pools.firstWhere((p) => p.isNotEmpty);
  final hash = hashSeed('wotd:${dayKeyOf(day)}');
  return pool[hash % pool.length];
}

/// 今日答题目标：本次计划步数（无会话时按「复习 + 新词×2」估算）+ 至多 60 个复习额度。
int answeredTargetFor({
  required int? sessionSteps,
  required int dueCount,
  required int freshCount,
}) {
  final planned = sessionSteps ?? (dueCount + freshCount * 2);
  final reserve = dueCount > 60 ? 60 : dueCount;
  return planned + reserve;
}

/// 近 7 天柱状数据（最旧 → 今天）。
class DayBar {
  const DayBar({required this.day, required this.answered, required this.isToday});

  final DateTime day;
  final int answered;
  final bool isToday;
}

List<DayBar> weekBarsFor(Map<String, DayStat> days, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return [
    for (var i = 6; i >= 0; i--)
      DayBar(
        day: today.subtract(Duration(days: i)),
        answered: days[dayKeyOf(today.subtract(Duration(days: i)))]?.r ?? 0,
        isToday: i == 0,
      ),
  ];
}
