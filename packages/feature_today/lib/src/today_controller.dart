import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

part 'today_controller.g.dart';

/// 今日计划状态：计划由 core 的 [StudySessionService] 统一生成，
/// 并暴露未完成会话信息以支持断点续学。
class TodayState {
  const TodayState({
    required this.dueIds,
    required this.newIds,
    required this.minutes,
    required this.streak,
    required this.totalLearned,
    required this.mastered,
    required this.recentMistakes,
    required this.info,
    required this.resume,
    required this.remaining,
    required this.sessionSteps,
  });

  final List<String> dueIds;
  final List<String> newIds;
  final int minutes;
  final int streak;
  final int totalLearned;
  final int mastered;
  final List<String> recentMistakes;
  final AtlasInfo info;

  /// 存在未完成的会话，可直接续学，无需重新写入待学 ids。
  final bool resume;

  /// 未完成会话剩余题数。
  final int remaining;

  /// 未完成会话总题数。
  final int sessionSteps;

  List<String> get plan => [...dueIds, ...newIds];

  /// 续学时即使今日计划为空也应允许进入学习页。
  bool get canStart => resume || plan.isNotEmpty;
}

@riverpod
class TodayController extends _$TodayController {
  @override
  Future<TodayState> build() async {
    final source = ref.watch(atlasSourceProvider);
    final store = ref.watch(progressStoreProvider);
    final fsrs = ref.watch(fsrsSchedulerProvider);
    final info = await source.loadIndex();
    final refs = await source.loadWordRefs();
    final progress = store.progress;
    final settings = store.settings;
    final now = DateTime.now();

    final plan = StudySessionService(refs, fsrs: fsrs).todayPlan(
      progress,
      settings,
      now: now,
    );

    final session = progress.session;
    var remaining = 0;
    var sessionSteps = 0;
    if (session != null &&
        session.finished == null &&
        session.index < session.steps.length) {
      sessionSteps = session.steps.length;
      remaining = sessionSteps - session.index;
    }

    return TodayState(
      dueIds: plan.due,
      newIds: plan.fresh,
      minutes: plan.minutes,
      streak: _streak(progress.days, now: now),
      totalLearned: progress.cards.length,
      mastered: progress.cards.values.where(fsrs.isMastered).length,
      recentMistakes: progress.mistakes.take(5).toList(),
      info: info,
      resume: sessionSteps > 0,
      remaining: remaining,
      sessionSteps: sessionSteps,
    );
  }

  /// 连续学习天数：今天未学则从昨天起算，遇首个无记录日停止（与 feature_me 口径一致）。
  int _streak(Map<String, DayStat> days, {required DateTime now}) {
    String dayKey(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    bool active(DateTime d) {
      final stat = days[dayKey(d)];
      return stat != null && stat.n + stat.r > 0;
    }

    final today = DateTime(now.year, now.month, now.day);
    var cursor = active(today) ? today : today.subtract(const Duration(days: 1));
    var count = 0;
    while (active(cursor)) {
      count++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return count;
  }
}
