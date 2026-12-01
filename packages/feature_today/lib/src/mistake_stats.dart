import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_learn/feature_learn.dart' show SessionIntent;

import 'today_logic.dart';

/// 一次错词重练最多安排的题数，与 [StudySessionService.buildSession] 的到期复习上限一致。
const int kMistakeRetryLimit = 120;

/// 正确率（整数百分比）。口径与 feature_me 一致： answered = DayStat.r，correct = DayStat.c。
int accuracyPercent(int correct, int answered) {
  if (answered <= 0) return 0;
  final c = correct.clamp(0, answered);
  return (c * 100 / answered).round();
}

/// 错词本中可重练的 id：按最近答错优先（`Progress.mistakes` 为头插序），
/// 去重、过滤掉已不在 cards 中的陈旧 id，并限制到 [limit]。
List<String> mistakeRetryIds(Progress progress, {int limit = kMistakeRetryLimit}) {
  final seen = <String>{};
  final ids = <String>[
    for (final id in progress.mistakes)
      if (progress.cards.containsKey(id) && seen.add(id)) id,
  ];
  return ids.take(limit).toList();
}

/// 学习统计深化：今日 / 累计错词数与正确率。
///
/// 口径与 [DayStat] 一致：r = 首次作答数，c = 首次答对数；
/// 「错词数」= r - c（答错次数），去重词数见 [mistakeBookCount]；
/// 「正确率」= c / r（r = 0 时为 0）。
class MistakeStats {
  const MistakeStats({
    required this.todayAnswers,
    required this.todayCorrect,
    required this.todayWrong,
    required this.todayAccuracy,
    required this.totalAnswers,
    required this.totalCorrect,
    required this.totalWrong,
    required this.totalAccuracy,
    required this.mistakeBookCount,
    required this.retryIds,
  });

  factory MistakeStats.of(Progress progress, {required DateTime now}) {
    final today = progress.days[dayKeyOf(now)] ?? const DayStat();
    var answers = 0;
    var correct = 0;
    for (final stat in progress.days.values) {
      answers += stat.r;
      correct += stat.c;
    }
    final ids = mistakeRetryIds(progress);
    return MistakeStats(
      todayAnswers: today.r,
      todayCorrect: today.c,
      todayWrong: (today.r - today.c).clamp(0, today.r),
      todayAccuracy: accuracyPercent(today.c, today.r),
      totalAnswers: answers,
      totalCorrect: correct,
      totalWrong: (answers - correct).clamp(0, answers),
      totalAccuracy: accuracyPercent(correct, answers),
      mistakeBookCount: ids.length,
      retryIds: ids,
    );
  }

  /// 今日首次作答数（DayStat.r）。
  final int todayAnswers;
  /// 今日首次答对数（DayStat.c）。
  final int todayCorrect;
  /// 今日答错次数（r - c）。
  final int todayWrong;
  /// 今日正确率（0–100）。
  final int todayAccuracy;
  /// 累计首次作答数（Σ DayStat.r）。
  final int totalAnswers;
  /// 累计首次答对数（Σ DayStat.c）。
  final int totalCorrect;
  /// 累计答错次数（Σ r - Σ c）。
  final int totalWrong;
  /// 累计正确率（0–100）。
  final int totalAccuracy;
  /// 错词本中可重练的去重词数（≤ [kMistakeRetryLimit]）。
  final int mistakeBookCount;
  /// 本次可重练的错词 id（最近答错优先）。
  final List<String> retryIds;

  bool get canRetry => retryIds.isNotEmpty;
}

/// 组装只含错词的重练参数：ids 交给 [pendingLearnIdsProvider]，
/// [SessionIntent.reviewOnly] 保证构建会话时不安排任何新词；
/// [SessionIntent.progressExempt] 为 practice 语义：重练不计入 FSRS 复习进度
/// （不写 cards，`DayStat.r/c/n` 不变），与线上「练习不改进度」口径一致。
({String ids, SessionIntent intent}) mistakeRetrySession(List<String> retryIds) => (
      ids: retryIds.join(','),
      intent: const SessionIntent(reviewOnly: true, progressExempt: true),
    );
