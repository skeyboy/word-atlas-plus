import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'mistake_stats.dart';
import 'today_logic.dart';

part 'today_controller.g.dart';

/// 今日页统一时钟：生产恒为 [DateTime.now]，测试可临时替换以模拟跨零点。
///
/// 页面在 `resumed` 检测到日期键变化时会失效 [todayNowProvider]，
/// 因此同一天内各区块读到的是同一个基准时间，跨天后一起重算。
DateTime Function() todayClock = DateTime.now;

/// 今日计算的基准时间。普通 Provider 会缓存到手动失效为止，
/// 这正是「同日稳定、跨天刷新」需要的语义。
final todayNowProvider = Provider<DateTime>((ref) => todayClock());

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
    required this.totalWords,
    required this.todayNew,
    required this.todayAnswered,
    required this.answeredTarget,
    required this.weekBars,
    required this.info,
    required this.resume,
    required this.remaining,
    required this.sessionSteps,
    required this.canAddFive,
    required this.wordOfDay,
    required this.wordRefs,
    required this.mistakeStats,
  });

  final List<String> dueIds;
  final List<String> newIds;
  final int minutes;
  final int streak;
  final int totalLearned;
  final int mastered;
  final int totalWords;

  /// 今日已学新词数（写进 Progress.days 的 n）。
  final int todayNew;

  /// 今日答题数（Progress.days 的 r）。
  final int todayAnswered;

  /// 今日答题目标：本次计划步数 + min(due, 60)。
  final int answeredTarget;

  /// 近 7 天作答柱状数据（最旧 → 今天）。
  final List<DayBar> weekBars;

  final AtlasInfo info;

  /// 存在未完成的会话，可直接续学，无需重新写入待学 ids。
  final bool resume;

  /// 未完成会话剩余题数。
  final int remaining;

  /// 未完成会话总题数。
  final int sessionSteps;

  /// 今日计划已完成但仍有未学新词，可「再学 5 个新词」。
  final bool canAddFive;

  /// 今日一词（日期哈希选词，同日稳定）。
  final WordRef? wordOfDay;

  /// 全量词引用列表，供后台预取按 order 定位 chunk。
  final List<WordRef> wordRefs;

  /// 今日 / 累计错词统计与重练候选，口径与 Progress.days 一致。
  final MistakeStats mistakeStats;

  List<String> get plan => [...dueIds, ...newIds];

  /// 续学时即使今日计划为空也应允许进入学习页。
  bool get canStart => resume || plan.isNotEmpty;

  /// 今日已完成：无未完成会话且计划为空。
  bool get done => !resume && plan.isEmpty;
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
    final now = ref.watch(todayNowProvider);
    final service = StudySessionService(refs, fsrs: fsrs);

    final plan = service.todayPlan(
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
    final day = progress.days[dayKeyOf(now)] ?? const DayStat();

    return TodayState(
      dueIds: plan.due,
      newIds: plan.fresh,
      minutes: plan.minutes,
      streak: _streak(progress.days, now: now),
      totalLearned: progress.cards.length,
      mastered: progress.cards.values.where(fsrs.isMastered).length,
      totalWords: info.count,
      todayNew: day.n,
      todayAnswered: day.r,
      answeredTarget: answeredTargetFor(
        sessionSteps: session?.steps.length,
        dueCount: plan.due.length,
        freshCount: plan.fresh.length,
      ),
      weekBars: weekBarsFor(progress.days, now),
      info: info,
      resume: sessionSteps > 0,
      remaining: remaining,
      sessionSteps: sessionSteps,
      canAddFive: service.nextNew(progress, settings, 1).isNotEmpty,
      wordOfDay: wordOfTheDay(refs, now),
      wordRefs: refs,
      mistakeStats: MistakeStats.of(progress, now: now),
    );
  }

  /// 连续学习天数：今天未学则从昨天起算，遇首个无记录日停止（与 feature_me 口径一致）。
  int _streak(Map<String, DayStat> days, {required DateTime now}) {
    bool active(DateTime d) {
      final stat = days[dayKeyOf(d)];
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
