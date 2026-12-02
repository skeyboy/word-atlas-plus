import '../domain/reading.dart';

/// 阅读活跃度分档：按已练习短文数划分。
enum ReadingActivityLevel {
  /// 0 篇。
  none,

  /// 1–2 篇。
  light,

  /// 3–5 篇。
  steady,

  /// 6 篇及以上。
  avid,
}

/// `Progress.drills` 推导出的阅读练习统计快照（不可变）。
final class ReadingStats {
  const ReadingStats({
    required this.articlesPracticed,
    required this.rounds,
    required this.perfectRounds,
    required this.perfectRate,
    required this.activeDays7,
    required this.streak,
    required this.lastPracticeAt,
    required this.level,
  });

  /// 已练习短文数（合法 `read:<id>` 记录数）。
  final int articlesPracticed;

  /// 累计练习轮数（n 之和）。
  final int rounds;

  /// 全对轮数（c 之和，阅读题一轮全对记 1）。
  final int perfectRounds;

  /// 全对率 c / n，n 为 0 时为 0。
  final double perfectRate;

  /// 最近 7 天（含今天）有练习的本地日历天数。
  final int activeDays7;

  /// 连续活跃天数：今天有练习从今天起算，否则从昨天起算。
  final int streak;

  /// 最近练习时间（max last 毫秒时间戳），无记录时为 0。
  final int lastPracticeAt;

  /// 活跃度分档。
  final ReadingActivityLevel level;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReadingStats &&
          articlesPracticed == other.articlesPracticed &&
          rounds == other.rounds &&
          perfectRounds == other.perfectRounds &&
          perfectRate == other.perfectRate &&
          activeDays7 == other.activeDays7 &&
          streak == other.streak &&
          lastPracticeAt == other.lastPracticeAt &&
          level == other.level;

  @override
  int get hashCode => Object.hash(
        articlesPracticed,
        rounds,
        perfectRounds,
        perfectRate,
        activeDays7,
        streak,
        lastPracticeAt,
        level,
      );
}

const String _readPrefix = 'read:';

/// 从阅读答题记录计算统计快照。
///
/// `now` 为当前毫秒时间戳，决定「最近 7 天」与连续天数的基准日。
/// 非 `read:` 前缀、空 id、n <= 0 或 last <= 0 的记录一律忽略；
/// c 被夹取到 [0, n]，保证全对率始终在 0..1。纯函数，同输入同输出。
ReadingStats computeReadingStats({
  required Map<String, DrillRecord> drills,
  required int now,
}) {
  final today = _dateOnly(DateTime.fromMillisecondsSinceEpoch(now));
  final windowStart = _addDays(today, -6);
  final activeDays = <DateTime>{};
  var articles = 0;
  var rounds = 0;
  var perfect = 0;
  var lastPracticeAt = 0;

  for (final entry in drills.entries) {
    final key = entry.key;
    if (!key.startsWith(_readPrefix) || key.length == _readPrefix.length) {
      continue;
    }
    final record = entry.value;
    if (record.n <= 0 || record.last <= 0) continue;

    final correct = record.c < 0
        ? 0
        : record.c > record.n
            ? record.n
            : record.c;
    articles++;
    rounds += record.n;
    perfect += correct;
    if (record.last > lastPracticeAt) lastPracticeAt = record.last;

    final day = _dateOnly(DateTime.fromMillisecondsSinceEpoch(record.last));
    // 未来时间戳不参与活跃天数与连续天数，但仍计入累计指标与 max last。
    if (!day.isAfter(today)) activeDays.add(day);
  }

  var cursor = activeDays.contains(today) ? today : _addDays(today, -1);
  var streak = 0;
  while (activeDays.contains(cursor)) {
    streak++;
    cursor = _addDays(cursor, -1);
  }
  final activeDays7 = activeDays.where((day) => !day.isBefore(windowStart)).length;

  return ReadingStats(
    articlesPracticed: articles,
    rounds: rounds,
    perfectRounds: perfect,
    perfectRate: rounds == 0 ? 0 : perfect / rounds,
    activeDays7: activeDays7,
    streak: streak,
    lastPracticeAt: lastPracticeAt,
    level: _levelOf(articles),
  );
}

ReadingActivityLevel _levelOf(int articles) {
  if (articles == 0) return ReadingActivityLevel.none;
  if (articles <= 2) return ReadingActivityLevel.light;
  if (articles <= 5) return ReadingActivityLevel.steady;
  return ReadingActivityLevel.avid;
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

// 用日历字段逐日回退，避免跨夏令时做 Duration 减法导致小时漂移。
DateTime _addDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);
