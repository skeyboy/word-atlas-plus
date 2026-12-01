import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

part 'today_controller.g.dart';

class TodayState {
  const TodayState({
    required this.dueIds,
    required this.newIds,
    required this.streak,
    required this.totalLearned,
    required this.mastered,
    required this.recentMistakes,
    required this.info,
  });

  final List<String> dueIds;
  final List<String> newIds;
  final int streak;
  final int totalLearned;
  final int mastered;
  final List<String> recentMistakes;
  final AtlasInfo info;

  List<String> get plan => [...dueIds, ...newIds];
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
    final now = DateTime.now().millisecondsSinceEpoch;

    final dueIds = progress.cards.entries
        .where((e) => e.value.st > 0 && e.value.due <= now)
        .map((e) => e.key)
        .toList();
    final known = progress.cards.keys.toSet();
    final newIds = refs
        .where((r) => !known.contains(r.id) && r.cefr >= settings.startLevel)
        .take(settings.dailyNew)
        .map((e) => e.id)
        .toList();
    final mistakes = progress.mistakes.take(5).toList();

    return TodayState(
      dueIds: dueIds,
      newIds: newIds,
      streak: _streak(progress.days),
      totalLearned: progress.cards.length,
      mastered: progress.cards.values.where(fsrs.isMastered).length,
      recentMistakes: mistakes,
      info: info,
    );
  }

  int _streak(Map<String, DayStat> days) {
    var count = 0;
    var d = DateTime.now();
    while (true) {
      final key = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      final stat = days[key];
      if (stat == null || stat.n + stat.r == 0) break;
      count++;
      d = d.subtract(const Duration(days: 1));
    }
    return count;
  }
}
