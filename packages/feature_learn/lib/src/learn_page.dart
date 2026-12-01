import 'package:auto_route/auto_route.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'learn_controller.dart';
import 'pending_learn_ids.dart';

@RoutePage()
class LearnPage extends ConsumerWidget {
  const LearnPage({super.key, this.ids = ''});

  /// 逗号连接的词 id（auto_route 便于传参）。
  final String ids;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final key = ids.isNotEmpty ? ids : ref.watch(pendingLearnIdsProvider);
    final async = ref.watch(learnControllerProvider(key));
    return Scaffold(
      appBar: AppBar(
        title: Text(t.today.start),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => context.router.pop(),
        ),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (s) => s.finished
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.auto_awesome, size: 64, color: AppColors.gold),
                    const SizedBox(height: 16),
                    Text(t.today.empty, style: Theme.of(context).textTheme.headlineMedium),
                    const SizedBox(height: 20),
                    FilledButton(onPressed: () => context.router.pop(), child: Text(t.common.confirm)),
                  ],
                ),
              )
            : _quiz(context, ref, key, s, t),
      ),
    );
  }

  Widget _quiz(BuildContext context, WidgetRef ref, String key, LearnState s, Translations t) {
    final options = List<String>.from(s.options)..shuffle();
    final label = switch (s.kind) {
      QuizKind.meaning => t.quiz.meaning,
      QuizKind.picture => t.quiz.picture,
      QuizKind.listen => t.quiz.listen,
      QuizKind.spell => t.quiz.spell,
    };
    final prompt = switch (s.kind) {
      QuizKind.picture || QuizKind.spell => _zhOf(s.currentId!),
      _ => s.currentId!.replaceAll('-', ' '),
    };

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            LinearProgressIndicator(value: (s.index + (s.revealed ? 1 : 0)) / s.ids.length),
            const SizedBox(height: 8),
            Text('${s.index + 1} / ${s.ids.length}  ·  $label'),
            const SizedBox(height: 24),
            if (s.kind == QuizKind.picture)
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: CachedNetworkImage(
                  imageUrl: RemoteAtlasSource.imageUrlStatic(s.currentId!),
                  height: 160,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => const SizedBox(height: 160),
                ),
              ),
            const SizedBox(height: 16),
            Text(prompt, style: Theme.of(context).textTheme.headlineMedium, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            ...options.map((o) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: s.revealed ? null : () => ref.read(learnControllerProvider(key).notifier).select(o),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: s.revealed && o == s.options.first
                            ? Colors.green.withValues(alpha: 0.2)
                            : s.revealed && o == s.selected
                                ? Colors.red.withValues(alpha: 0.2)
                                : null,
                      ),
                      child: Text(o),
                    ),
                  ),
                )),
            if (s.revealed) ...[
              const SizedBox(height: 12),
              Text(s.isCorrect ? t.quiz.correct : t.quiz.wrong),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final g in [Rating.again, Rating.hard, Rating.good, Rating.easy])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: FilledButton(
                          onPressed: () => ref.read(learnControllerProvider(key).notifier).rate(g),
                          child: Text(
                            switch (g) {
                              Rating.again => t.quiz.again,
                              Rating.hard => t.quiz.hard,
                              Rating.good => t.quiz.good,
                              _ => t.quiz.easy,
                            },
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 题目为中文提示时，从索引里读取释义（简化：从选项外获取）。
  String _zhOf(String id) => id.replaceAll('-', ' ');
}
