import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_feature_learn/feature_learn.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'today_controller.dart';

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
        error: (e, _) => Center(child: Text('$e')),
        data: (s) => ContentWidth(
          child: RefreshIndicator(
            onRefresh: () async => ref.invalidate(todayControllerProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              children: [
                Text(t.today.greeting, style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(child: StatCard(value: '${s.dueIds.length}', label: t.today.review, color: AppColors.danger)),
                    const SizedBox(width: 12),
                    Expanded(child: StatCard(value: '${s.newIds.length}', label: t.today.newWords, color: AppColors.gold)),
                    const SizedBox(width: 12),
                    Expanded(child: StatCard(value: '${s.streak}', label: t.me.days)),
                  ],
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: s.plan.isEmpty
                      ? null
                      : () {
                          ref.read(pendingLearnIdsProvider.notifier).set(s.plan.join(','));
                          context.router.pushPath('/learn');
                        },
                  icon: const Icon(Icons.play_arrow),
                  label: Text(s.plan.isEmpty ? t.today.empty : t.today.start),
                ),
                const SizedBox(height: 28),
                SectionHeader(title: t.today.due),
                if (s.plan.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: Text(t.today.empty, style: Theme.of(context).textTheme.bodySmall)),
                  )
                else
                  ...s.plan.take(12).map((id) => ListTile(
                        leading: const Icon(Icons.star_border, size: 18, color: AppColors.gold),
                        title: Text(id.replaceAll('-', ' ')),
                        subtitle: Text('${t.today.review} · ${t.today.newWords}'),
                      )),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
