import 'dart:math';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

part 'galaxy_controller.g.dart';

class Star {
  const Star(this.id, this.x, this.y, this.topic, this.mastered);

  final String id;
  final double x;
  final double y;
  final int topic;
  final bool mastered;
}

class GalaxyState {
  const GalaxyState({
    required this.stars,
    required this.topics,
    required this.learned,
    required this.masteredCount,
  });

  final List<Star> stars;
  final List<List<String>> topics;
  final int learned;
  final int masteredCount;
}

@riverpod
class GalaxyController extends _$GalaxyController {
  @override
  Future<GalaxyState> build() async {
    final source = ref.watch(atlasSourceProvider);
    final store = ref.watch(progressStoreProvider);
    final fsrs = ref.watch(fsrsSchedulerProvider);
    final info = await source.loadIndex();
    final refs = await source.loadWordRefs();
    final progress = store.progress;
    final rand = Random(42);

    final stars = refs.map((r) {
      final base = (r.order * 2.399963) % (2 * pi);
      final radius = 0.08 + 0.42 * sqrt((r.order + 1) / refs.length);
      final x = 0.5 + radius * cos(base) * (0.7 + 0.3 * rand.nextDouble());
      final y = 0.5 + radius * sin(base);
      return Star(
        r.id,
        x,
        y,
        r.topic,
        fsrs.isMastered(progress.cards[r.id]),
      );
    }).toList();

    return GalaxyState(
      stars: stars,
      topics: info.topics,
      learned: progress.cards.length,
      masteredCount: progress.cards.values.where(fsrs.isMastered).length,
    );
  }
}
