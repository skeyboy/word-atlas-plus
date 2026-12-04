import 'dart:async';
import 'dart:math';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart' show showWordDetail;
import 'package:word_atlas_feature_learn/feature_learn.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'atlas_navigation.dart';
import 'exam_banner_data.dart';
import 'mistake_stats.dart';
import 'today_controller.dart';
import 'today_logic.dart';
import 'today_prefetch.dart';
import 'topic_tiles.dart';
import 'widgets/exam_banner.dart';
import 'widgets/greeting_header.dart';
import 'widgets/journey_card.dart';
import 'widgets/mistake_panel.dart';
import 'widgets/route_plan_card.dart';
import 'widgets/streak_panel.dart';
import 'widgets/teaser_strip.dart';
import 'widgets/topic_tiles_card.dart';
import 'widgets/wotd_card.dart';

@RoutePage()
class TodayPage extends ConsumerStatefulWidget {
  const TodayPage({super.key});

  @override
  ConsumerState<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends ConsumerState<TodayPage>
    with WidgetsBindingObserver {
  /// 缩略图预热只在页面生命周期内触发一次，避免每次 rebuild 重复预热。
  bool _thumbnailsWarmed = false;

  /// 页面创建/上次 resumed 时的日期键；resumed 时与当前日期比较以识别跨零点。
  String? _dayKey;

  /// 问候语基准时间：同天 resumed 也更新，用于时段切换时不等待分钟定时器。
  DateTime _greetingNow = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final now = todayClock();
    _dayKey = dayKeyOf(now);
    _greetingNow = now;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _onResumed();
  }

  /// 回到前台：同天只刷新问候语，跨天则失效所有按「今天」计算的 provider。
  void _onResumed() {
    final now = todayClock();
    final key = dayKeyOf(now);
    final crossedDay = _dayKey != null && _dayKey != key;
    _dayKey = key;
    if (!mounted) return;
    setState(() => _greetingNow = now);
    if (!crossedDay) return;
    ref.invalidate(todayNowProvider);
    ref.invalidate(todayControllerProvider);
    // 考试横幅按「今天」反推每日新词，必须与今日计划同一口径。
    ref.invalidate(examPlanDataProvider);
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final async = ref.watch(todayControllerProvider);
    // 后台预取今日词数据（provider 自身缓存，重复 build 不会反复请求）。
    ref.watch(todayPrefetchProvider);
    // 星光开场的星点文案：按今日计划词序取词形（尚未就绪时传 null 回退序号）。
    final starLabels = _splashStarLabels(
      ref.read(todayControllerProvider).value,
    );
    return Scaffold(
      appBar: AppBar(title: Text(t.today.title)),
      // 星光开场（TL-26）：每日一次，落盘 splashDate 后不再弹出；
      // 点星按今日计划词序打开词卡（无计划时仅显示序号气泡）。
      body: StarlightSplashGate(
        starLabels: starLabels,
        onStarTap: (index) {
          final plan = ref.read(todayControllerProvider).value?.plan ??
              const <String>[];
          if (plan.isEmpty) return;
          showWordDetail(context, plan[index % plan.length]);
        },
        child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _ErrorBody(
          message: '$e',
          onRetry: () => ref.invalidate(todayControllerProvider),
        ),
        data: (s) {
          // 数据就绪后 post-frame 预热今日词缩略图（仅一次，错误静默）。
          _warmThumbnails(s);
          // 话题磁贴数据在 build 里算一次：词表与话题数都很小，无需精细订阅。
          final tiles = topicTiles(
            info: s.info,
            refs: s.wordRefs,
            cards: ref.read(progressStoreProvider).progress.cards,
          );
          return ContentWidth(
            child: RefreshIndicator(
              onRefresh: () async {
                // 下拉刷新也取一次最新时间，避免跨零点后仍用旧日期重算。
                if (mounted) setState(() => _greetingNow = todayClock());
                ref.invalidate(todayNowProvider);
                ref.invalidate(todayControllerProvider);
                // 路线面板按级别双进度消费一次性 progressStream，需同步失效。
                ref.invalidate(progressStreamProvider);
                try {
                  await ref.read(todayControllerProvider.future);
                } catch (_) {
                  // 拉取失败时错误视图由 async.when 呈现。
                }
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                children: [
                  GreetingHeader(now: _greetingNow),
                  const SizedBox(height: 18),
                  JourneyCard(
                    state: s,
                    onAction: (action) => _onAction(context, ref, s, action),
                  ),
                  if (s.newIds.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    SectionHeader(title: t.today.newWords),
                    Text(
                      t.today.teaserHint,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    TeaserStrip(ids: s.newIds),
                  ],
                  const SizedBox(height: 16),
                  const ExamBanner(),
                  const SizedBox(height: 16),
                  RoutePlanCard(cefrLabels: s.info.cefr),
                  if (tiles.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    TopicTilesCard(
                      tiles: tiles,
                      onTopicTap: (key) => _openTopic(context, key),
                      onGalaxyTap: () => _openGalaxy(context),
                    ),
                  ],
                  const SizedBox(height: 16),
                  StreakPanel(state: s),
                  const SizedBox(height: 16),
                  MistakePanel(
                    stats: s.mistakeStats,
                    onRetry: () => _retryMistakes(context, ref, s.mistakeStats),
                  ),
                  if (s.wordOfDay != null) ...[
                    const SizedBox(height: 16),
                    WordOfDayCard(
                      word: s.wordOfDay!,
                      chunkSize: max(1, s.info.chunk),
                      onTap: () => _openAtlas(context),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
        ),
      ),
    );
  }

  /// 星光开场的星点文案：按今日计划词序把词 id 映射成词形。
  ///
  /// - 计划或词引用为空 → null，星点回落显示「★ n」；
  /// - 星点数（≤ [kSplashMaxStars]）可能多于计划长度，而 `onStarTap` 用
  ///   `index % plan.length` 取词，这里按同一规则循环补齐，保证 hover 看到
  ///   的词形就是点击后会打开的词；查不到词形的位置留空串走序号回退。
  List<String>? _splashStarLabels(TodayState? state) {
    if (state == null || state.wordRefs.isEmpty) return null;
    final plan = state.plan;
    if (plan.isEmpty) return null;
    final wordById = {for (final r in state.wordRefs) r.id: r.word};
    return <String>[
      for (var i = 0; i < kSplashMaxStars; i++)
        wordById[plan[i % plan.length]] ?? '',
    ];
  }

  /// 数据就绪后 post-frame 预热今日词缩略图（仅一次，错误静默）。
  void _warmThumbnails(TodayState s) {
    if (_thumbnailsWarmed) return;
    _thumbnailsWarmed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ids =
          prefetchWordIds(due: s.dueIds, fresh: s.newIds).take(10).toList();
      if (ids.isEmpty) return;
      try {
        // 预取按当前插画风格取 URL：切到 classic 后预取的也是 classic 图。
        WordPrefetcher(
          source: ref.read(atlasSourceProvider),
          thumbnail: (id) => CachedNetworkImageProvider(
            ref.read(illusImageUrlProvider((id: id, thumb: true))),
          ),
        ).warmThumbnails(
          context,
          ids: ids,
        );
      } catch (_) {
        // 预热失败静默。
      }
    });
  }

  void _onAction(
    BuildContext context,
    WidgetRef ref,
    TodayState s,
    JourneyAction action,
  ) {
    switch (action) {
      case JourneyAction.resume:
        unawaited(_openLearn(context, ref, ids: '', intent: null));
      case JourneyAction.start:
        unawaited(
          _openLearn(context, ref, ids: s.plan.join(','), intent: null),
        );
      case JourneyAction.reviewOnly:
        unawaited(
          _openLearn(
            context,
            ref,
            ids: s.dueIds.join(','),
            intent: const SessionIntent(reviewOnly: true),
          ),
        );
      case JourneyAction.extraFive:
        unawaited(
          _openLearn(
            context,
            ref,
            ids: '',
            intent: const SessionIntent(extraNew: 5),
          ),
        );
      case JourneyAction.viewLearned:
        _openAtlas(context);
    }
  }

  /// 错词重练：以错词本为唯一词源，reviewOnly 意图保证不安排新词，走既有 /learn 深链。
  void _retryMistakes(BuildContext context, WidgetRef ref, MistakeStats stats) {
    if (!stats.canRetry) return;
    final retry = mistakeRetrySession(stats.retryIds);
    unawaited(_openLearn(context, ref, ids: retry.ids, intent: retry.intent));
  }

  /// 写入待学 ids 与会话意图后进入 Learn；返回时刷新今日数据（进度可能已变化）。
  Future<void> _openLearn(
    BuildContext context,
    WidgetRef ref, {
    required String ids,
    required SessionIntent? intent,
  }) async {
    PendingSessionIntent.set(intent);
    ref.read(pendingLearnIdsProvider.notifier).set(ids);
    await context.router.pushPath('/learn');
    if (context.mounted) {
      ref.invalidate(todayControllerProvider);
      // 学完后路线面板的 seen/mastered 需要重新读取进度。
      ref.invalidate(progressStreamProvider);
    }
  }

  /// 「查看已学词卡」：Today 始终挂在 MainShell 的 TabsRouter 下，切到图鉴 tab。
  void _openAtlas(BuildContext context) {
    TabsRouterScope.of(context)?.controller.setActiveIndex(1);
  }

  /// 话题磁贴：切到图鉴 tab，筛到该话题的网格。
  void _openTopic(BuildContext context, String key) {
    openAtlasTab(context, topic: key, view: 'grid');
  }

  /// 星图入口：图鉴切到星图视图，不带其它筛选。
  void _openGalaxy(BuildContext context) {
    openAtlasTab(context, view: 'galaxy');
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: Text(t.common.retry)),
          ],
        ),
      ),
    );
  }
}
