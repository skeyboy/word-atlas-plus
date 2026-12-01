import 'dart:async';
import 'dart:math';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_feature_learn/feature_learn.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'today_controller.dart';
import 'widgets/exam_banner.dart';
import 'widgets/greeting_header.dart';
import 'widgets/journey_card.dart';
import 'widgets/route_plan_card.dart';
import 'widgets/streak_panel.dart';
import 'widgets/wotd_card.dart';

@RoutePage()
class TodayPage extends ConsumerWidget {
  const TodayPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final async = ref.watch(todayControllerProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t.today.title)),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _ErrorBody(
          message: '$e',
          onRetry: () => ref.invalidate(todayControllerProvider),
        ),
        data: (s) => ContentWidth(
          child: RefreshIndicator(
            onRefresh: () async {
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
                const GreetingHeader(),
                const SizedBox(height: 18),
                JourneyCard(
                  state: s,
                  onAction: (action) => _onAction(context, ref, s, action),
                ),
                const SizedBox(height: 16),
                const ExamBanner(),
                const SizedBox(height: 16),
                RoutePlanCard(cefrLabels: s.info.cefr),
                const SizedBox(height: 16),
                StreakPanel(state: s),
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
        ),
      ),
    );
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
