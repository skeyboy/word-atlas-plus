import 'dart:math' as math;

import '../domain/progress.dart';

/// FSRS-6 调度器（与 open-spaced-repetition/ts-fsrs 6.x 的 FSRS-6 模型对齐）。
///
/// 核心公式（FSRS-6，21 个权重）：
/// * 可提取性 R(t,S) = (1 + FACTOR * t / S)^DECAY，其中 DECAY = -w20，
///   FACTOR = exp(ln(0.9) / DECAY) - 1（保证 R(S) = 0.9）。
/// * 初始稳定度 S0(G) = w[G-1]，初始难度 D0(G) = w4 - exp((G-1) * w5) + 1。
/// * 复习后 D' = mean_reversion(D0(Easy), D + linear_damping(-w6*(G-3), D))。
/// * 成功回忆 S' = S * (1 + exp(w8) * (11-D) * S^-w9 * (exp((1-R)*w10)-1)
///   * hard_penalty * easy_bound)。
/// * 遗忘 S' = clamp(w11 * D^-w12 * ((S+1)^w13 - 1) * exp((1-R)*w14))。
/// * 间隔 I = S / FACTOR * (retention^(1/DECAY) - 1)，单位天。
///
/// 卡片状态使用 ts-fsrs 的 State 取值：0=New, 1=Learning, 2=Review, 3=Relearning。
/// 每轮只有第一次作答会更新记忆；重试步骤由业务层控制，不重复评分。
class FsrsScheduler {
  FsrsScheduler({
    List<double>? weights,
    this.desiredRetention = 0.9,
    this.enableFuzz = true,
    this.enableShortTerm = true,
  })  : weights = weights ?? defaultWeights,
        _decay = -(weights ?? defaultWeights)[20],
        _factor = math.exp(math.log(0.9) / -(weights ?? defaultWeights)[20]) - 1;

  /// FSRS-6 官方默认权重（21 个，最后一个是 decay 权重）。
  static const List<double> defaultWeights = <double>[
    0.212,
    1.2931,
    2.3065,
    8.2956,
    6.4133,
    0.8334,
    3.0194,
    0.001,
    1.8722,
    0.1666,
    0.796,
    1.4835,
    0.0614,
    0.2629,
    1.6483,
    0.6014,
    1.8729,
    0.5425,
    0.0912,
    0.0658,
    0.1542,
  ];

  /// ts-fsrs State 取值。
  static const int stateNew = 0;
  static const int stateLearning = 1;
  static const int stateReview = 2;
  static const int stateRelearning = 3;

  /// 参考项目使用的学习步（与 ts-fsrs 配置一致）。
  static const List<int> learningSteps = <int>[1, 10];
  static const List<int> relearningSteps = <int>[10];

  // 兼容旧 API 的常量。
  static const int learningStepsMinutes = 1;
  static const int relearningStepMinutes = 10;
  static const double masteredStability = 21.0;

  static const double sMin = 0.001;
  static const double sMax = 36500.0;

  final List<double> weights;
  final double desiredRetention;
  final bool enableFuzz;
  final bool enableShortTerm;

  /// 负数指数（FSRS-6 默认 -0.1542）。
  final double _decay;

  /// 使 R(S) = 0.9 的时间系数（默认约 0.9804）。
  final double _factor;

  /// 可提取性因子，供 UI 展示"记忆强度"使用。
  double get factor => _factor;

  CardState newCard(DateTime now) => CardState(
        due: now.millisecondsSinceEpoch,
        s: 0,
        d: 0,
        el: 0,
        sd: 0,
        ls: 0,
        reps: 0,
        lapses: 0,
        st: stateNew,
        seen: now.millisecondsSinceEpoch,
      );

  /// 计算下一状态。grade: 1=Again 2=Hard 3=Good 4=Easy。
  CardState review(CardState? previous, int grade, DateTime now) {
    final prev = previous ?? newCard(now);
    final isNew = prev.st == stateNew && prev.reps == 0;
    final last = prev.last ?? prev.seen;
    final t = math.max(0.0, (now.millisecondsSinceEpoch - last) / 86400000.0);
    final r = prev.s > 0 ? forgettingCurve(t, prev.s) : 0.0;

    final double newD;
    final double newS;
    if (isNew) {
      newD = initDifficulty(grade).clamp(1.0, 10.0).toDouble();
      newS = initStability(grade);
    } else {
      final next = nextState(d: prev.d, s: prev.s, t: t, g: grade, r: r);
      newD = next.d;
      newS = next.s;
    }

    late final int st;
    late final int ls;
    late final Duration step;
    var lapses = prev.lapses;

    if (isNew) {
      // 新词：Again/Hard 进入第一步，Good 进入第二步，Easy 直接毕业。
      switch (grade) {
        case Rating.again:
        case Rating.hard:
          st = stateLearning;
          ls = 0;
          step = Duration(minutes: learningSteps.first);
        case Rating.good:
          st = stateLearning;
          ls = 1;
          step = Duration(minutes: learningSteps.last);
        default:
          st = stateReview;
          ls = 0;
          step = Duration(days: intervalDaysInt(newS, desiredRetention));
      }
    } else if (prev.st == stateLearning) {
      switch (grade) {
        case Rating.again:
          st = stateLearning;
          ls = 0;
          step = Duration(minutes: learningSteps.first);
        case Rating.hard:
          ls = prev.ls.clamp(0, learningSteps.length - 1);
          st = stateLearning;
          step = Duration(minutes: learningSteps[ls]);
        case Rating.good:
          final nextLs = prev.ls + 1;
          if (nextLs >= learningSteps.length) {
            st = stateReview;
            ls = 0;
            step = Duration(days: intervalDaysInt(newS, desiredRetention));
          } else {
            st = stateLearning;
            ls = nextLs;
            step = Duration(minutes: learningSteps[nextLs]);
          }
        default:
          st = stateReview;
          ls = 0;
          step = Duration(days: intervalDaysInt(newS, desiredRetention));
      }
    } else if (prev.st == stateReview) {
      if (grade == Rating.again) {
        lapses += 1;
        st = stateRelearning;
        ls = 0;
        step = Duration(minutes: relearningSteps.first);
      } else {
        st = stateReview;
        ls = 0;
        step = Duration(days: intervalDaysInt(newS, desiredRetention));
      }
    } else {
      // Relearning：Again/Hard 留在第一步，Good/Easy 回到 Review。
      if (grade == Rating.again || grade == Rating.hard) {
        st = stateRelearning;
        ls = 0;
        step = Duration(minutes: relearningSteps.first);
      } else {
        st = stateReview;
        ls = 0;
        step = Duration(days: intervalDaysInt(newS, desiredRetention));
      }
    }

    // 对多日间隔施加确定性 fuzz，避免 preview 与实际 due 不一致。
    var dueMs = now.add(step).millisecondsSinceEpoch;
    if (enableFuzz && st == stateReview && step.inDays >= 2) {
      final f = _fuzz(prev.reps + 1, grade, prev.last ?? prev.seen);
      dueMs = now
          .add(Duration(days: math.max(1, (step.inDays * f).round())))
          .millisecondsSinceEpoch;
    }

    return prev.copyWith(
      due: dueMs,
      s: newS,
      d: newD,
      el: t,
      sd: step.inDays.toDouble(),
      ls: ls,
      reps: prev.reps + 1,
      lapses: lapses,
      st: st,
      last: now.millisecondsSinceEpoch,
    );
  }

  /// 预览每个评级的下次间隔（毫秒），与实际 review 完全一致。
  Map<int, int> preview(CardState? previous, DateTime now) => {
        for (final g in const [Rating.again, Rating.hard, Rating.good, Rating.easy])
          g: review(previous, g, now).due - now.millisecondsSinceEpoch,
      };

  /// 可提取性 R(t,S) = (1 + FACTOR * t / S)^DECAY。
  double forgettingCurve(double elapsedDays, double stability) {
    if (stability <= 0) return 0;
    final t = math.max(0.0, elapsedDays);
    return math.pow(1 + _factor * t / stability, _decay).toDouble();
  }

  /// 当前可提取性（兼容旧 API）。
  double retrievability(CardState card, DateTime now, [double? stability]) {
    final s = stability ?? card.s;
    if (s <= 0) return 0;
    final last = card.last ?? card.seen;
    final t = (now.millisecondsSinceEpoch - last) / 86400000.0;
    return forgettingCurve(t, s);
  }

  /// 由稳定度与目标记忆率反解间隔（天），向上取整到至少 1 天。
  double intervalDays(double stability, double retention) {
    final r = retention.clamp(0.5, 0.99);
    final raw = stability / _factor * (math.pow(r, 1 / _decay) - 1);
    return math.max(1.0, raw.toDouble());
  }

  /// 间隔天数（整数，用于调度）。
  int intervalDaysInt(double stability, double retention) =>
      intervalDays(stability, retention).round().clamp(1, 36500);

  // ---------------------------------------------------------------------------
  // FSRS-6 核心记忆状态更新
  // ---------------------------------------------------------------------------

  double initStability(int grade) =>
      weights[(grade - 1).clamp(0, 3)].clamp(sMin, sMax).toDouble();

  double initDifficulty(int grade) =>
      weights[4] - math.exp((grade - 1) * weights[5]) + 1;

  /// 线性阻尼：delta_d * (10 - d) / 9。
  double linearDamping(double deltaD, double oldD) => deltaD * (10 - oldD) / 9;

  /// 均值回归：w7 * init + (1 - w7) * current。
  double meanReversion(double init, double current) =>
      weights[7] * init + (1 - weights[7]) * current;

  double nextDifficulty(double d, int grade) {
    final deltaD = -weights[6] * (grade - 3);
    final nextD = d + linearDamping(deltaD, d);
    return meanReversion(initDifficulty(Rating.easy), nextD).clamp(1.0, 10.0).toDouble();
  }

  double nextRecallStability(double d, double s, double r, int grade) {
    final hardPenalty = grade == Rating.hard ? weights[15] : 1.0;
    final easyBound = grade == Rating.easy ? weights[16] : 1.0;
    final value = s *
        (1 +
            math.exp(weights[8]) *
                (11 - d) *
                math.pow(s, -weights[9]) *
                (math.exp((1 - r) * weights[10]) - 1) *
                hardPenalty *
                easyBound);
    return value.clamp(sMin, sMax).toDouble();
  }

  double nextForgetStability(double d, double s, double r) {
    final value = weights[11] *
        math.pow(d, -weights[12]) *
        (math.pow(s + 1, weights[13]) - 1) *
        math.exp((1 - r) * weights[14]);
    return value.clamp(sMin, sMax).toDouble();
  }

  double nextShortTermStability(double s, int grade) {
    final sinc = math.pow(s, -weights[19]) *
        math.exp(weights[17] * (grade - 3 + weights[18]));
    final maskedSinc = grade >= Rating.hard ? math.max(sinc, 1) : sinc;
    return (s * maskedSinc).clamp(sMin, sMax).toDouble();
  }

  /// FSRS-6 next_state：返回复习后的难度与稳定度。
  ({double d, double s}) nextState({
    required double d,
    required double s,
    required double t,
    required int g,
    double? r,
  }) {
    if (d <= 0 && s <= 0) {
      return (d: initDifficulty(g).clamp(1.0, 10.0).toDouble(), s: initStability(g));
    }
    final rr = r ?? forgettingCurve(t, s);
    late final double newS;
    if (t == 0 && enableShortTerm) {
      newS = nextShortTermStability(s, g);
    } else if (g == Rating.again) {
      final sAfterFail = nextForgetStability(d, s, rr);
      final nextSMin = s / math.exp(weights[17] * weights[18]);
      newS = math.min(nextSMin, sAfterFail).clamp(sMin, sMax).toDouble();
    } else {
      newS = nextRecallStability(d, s, rr, g);
    }
    return (d: nextDifficulty(d, g), s: newS);
  }

  double _fuzz(int reps, int grade, int seed) {
    final rnd = math.Random((seed ^ (reps * 2654435761) ^ (grade * 40503)).abs());
    return 1 + (rnd.nextDouble() * 2 - 1) * 0.05;
  }

  bool isMastered(CardState? card) =>
      card != null && card.st == stateReview && card.s >= masteredStability;

  bool isLearning(CardState? card) => !isMastered(card);

  int stOf(CardState card) => card.st;

  String formatInterval(Duration d) {
    final m = d.inMinutes.round();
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
