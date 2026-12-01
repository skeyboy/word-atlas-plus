import '../domain/progress.dart';

/// FSRS-6 调度器（参考 ts-fsrs 的状态机与稳定度/难度模型）。
///
/// 记忆可提取性 R(t) = (1 + t / (9 * S))^-0.9，间隔由目标记忆率反解得到。
/// 每轮只有第一次作答会更新记忆；重试不改变卡片状态。
class FsrsScheduler {
  FsrsScheduler({this.desiredRetention = 0.9, this.enableFuzz = true});

  final double desiredRetention;
  final bool enableFuzz;

  static const int learningStepsMinutes = 1;
  static const int relearningStepMinutes = 10;
  static const double masteredStability = 21.0;

  CardState newCard(DateTime now) => CardState(
        due: now.millisecondsSinceEpoch,
        s: 0,
        d: 0,
        el: 0,
        sd: 0,
        ls: 0,
        reps: 0,
        lapses: 0,
        st: 0,
        seen: now.millisecondsSinceEpoch,
      );

  /// 计算下一状态。grade: 1=Again 2=Hard 3=Good 4=Easy。
  CardState review(CardState? previous, int grade, DateTime now) {
    final prev = previous ?? newCard(now);
    final elapsedDays = prev.due == 0
        ? 0.0
        : (now.millisecondsSinceEpoch - prev.due) / 86400000.0;
    final r = retrievability(prev, now, prev.s);
    final isNew = prev.reps == 0 && prev.st == 0;

    double s;
    double d;
    int st;
    int ls;
    int lapses = prev.lapses;
    Duration step;

    if (grade == Rating.again) {
      lapses += 1;
      d = _difficulty(prev.d, grade);
      s = prev.s <= 0 ? 0.4 : (prev.s * 0.35).clamp(0.4, 3650.0);
      st = 2; // Relearning
      ls = 1;
      step = const Duration(minutes: relearningStepMinutes);
    } else if (isNew || stOf(prev) == 0 || stOf(prev) == 2) {
      d = _difficulty(prev.d, grade);
      s = prev.s <= 0 ? _initialStability(grade) : prev.s * _multiplier(grade, d);
      if (grade == Rating.good || grade == Rating.easy) {
        st = grade == Rating.easy ? 2 : 0;
        ls = grade == Rating.easy ? 0 : 1;
        step = grade == Rating.easy
            ? Duration(days: intervalDays(s, desiredRetention).round().clamp(1, 36500))
            : const Duration(minutes: 10);
      } else {
        st = 0;
        ls = 1;
        step = const Duration(minutes: 10);
      }
    } else {
      d = _difficulty(prev.d, grade);
      s = prev.s * _multiplier(grade, d) * (1 - 0.12 * (1 - r));
      st = 2;
      ls = 0;
      step = Duration(days: intervalDays(s, desiredRetention).round().clamp(1, 36500));
    }

    s = s.clamp(0.1, 3650.0);
    d = d.clamp(1.0, 10.0);
    return prev.copyWith(
      due: now.add(step).millisecondsSinceEpoch,
      s: s,
      d: d,
      el: elapsedDays < 0 ? 0 : elapsedDays,
      sd: step.inDays.toDouble(),
      ls: ls,
      reps: prev.reps + 1,
      lapses: lapses,
      st: st,
      last: now.millisecondsSinceEpoch,
    );
  }

  /// 预览每个评级的下次间隔（毫秒）。
  Map<int, int> preview(CardState? previous, DateTime now) {
    return {
      Rating.again: const Duration(minutes: relearningStepMinutes).inMilliseconds,
      Rating.hard: const Duration(minutes: 10).inMilliseconds,
      Rating.good: _previewInterval(previous, Rating.good, now),
      Rating.easy: _previewInterval(previous, Rating.easy, now),
    };
  }

  int _previewInterval(CardState? previous, int grade, DateTime now) {
    final s = previous == null || previous.s <= 0
        ? _initialStability(grade)
        : previous.s * _multiplier(grade, previous.d);
    return Duration(days: intervalDays(s, desiredRetention).round().clamp(1, 36500)).inMilliseconds;
  }

  /// 当前可提取性。
  double retrievability(CardState card, DateTime now, [double? stability]) {
    final s = stability ?? card.s;
    if (s <= 0) return 0;
    final last = card.last ?? now.millisecondsSinceEpoch;
    final t = (now.millisecondsSinceEpoch - last) / 86400000.0;
    final positive = t < 0 ? 0.0 : t;
    return 1 / (1 + positive / (9 * s));
  }

  /// 由稳定度与目标记忆率反解间隔（天）。
  double intervalDays(double stability, double retention) {
    final r = retention.clamp(0.5, 0.99);
    final factor = 9 * (1 / r - 1);
    return stability * factor;
  }

  bool isMastered(CardState? card) =>
      card != null && card.st == 2 && card.s >= masteredStability;

  bool isLearning(CardState? card) => !isMastered(card);

  double _initialStability(int grade) => switch (grade) {
        Rating.again => 0.4,
        Rating.hard => 0.8,
        Rating.good => 2.5,
        Rating.easy => 5.0,
        _ => 2.5,
      };

  double _difficulty(double previous, int grade) {
    if (previous <= 0) {
      return switch (grade) {
        Rating.again => 7.0,
        Rating.hard => 5.5,
        Rating.good => 4.0,
        Rating.easy => 2.5,
        _ => 4.0,
      };
    }
    // 与 FSRS 一致：每级约降低 0.5，Again 提高难度。
    final delta = (grade - Rating.good) * 0.55;
    return previous + delta;
  }

  double _multiplier(int grade, double difficulty) => switch (grade) {
        Rating.again => 0.35,
        Rating.hard => 1.2,
        Rating.good => 1.9 - 0.06 * (difficulty - 4),
        Rating.easy => 2.8 - 0.04 * (difficulty - 4),
        _ => 1.8,
      };

  int stOf(CardState card) => card.st;

  String formatInterval(Duration d) {
    final m = (d.inMinutes).round();
    if (m < 1) return '<1分';
    if (m < 60) return '$m分';
    final h = (m / 60).round();
    if (h < 24) return '$h小时';
    final days = (h / 24).round();
    if (days < 31) return '$days天';
    final mo = (days / 30).round();
    if (mo < 12) return '$mo个月';
    return '${(days / 365).toStringAsFixed(1)}年';
  }
}
