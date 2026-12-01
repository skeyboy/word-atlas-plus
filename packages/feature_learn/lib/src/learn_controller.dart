import 'dart:math';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

part 'learn_controller.g.dart';

class LearnState {
  const LearnState({
    required this.ids,
    required this.index,
    required this.options,
    required this.kind,
    this.selected,
    this.revealed = false,
  });

  final List<String> ids;
  final int index;
  final List<String> options;
  final QuizKind kind;
  final String? selected;
  final bool revealed;

  String? get currentId => index < ids.length ? ids[index] : null;
  bool get isCorrect => selected == options.first;
  bool get finished => index >= ids.length;

  LearnState copyWith({
    List<String>? ids,
    int? index,
    List<String>? options,
    QuizKind? kind,
    String? selected,
    bool? revealed,
  }) =>
      LearnState(
        ids: ids ?? this.ids,
        index: index ?? this.index,
        options: options ?? this.options,
        kind: kind ?? this.kind,
        selected: selected,
        revealed: revealed ?? this.revealed,
      );
}

/// key 为逗号连接的词 id 列表（避免 List 作为 family 参数的相等性问题）。
@riverpod
class LearnController extends _$LearnController {
  @override
  Future<LearnState> build(String key) async {
    final ids = key.split(',').where((e) => e.isNotEmpty).toList();
    final source = ref.read(atlasSourceProvider);
    final refs = await source.loadWordRefs();
    final zhById = {for (final r in refs) r.id: r.zh};
    final kinds = [QuizKind.meaning, QuizKind.picture, QuizKind.listen, QuizKind.spell];
    final options = _options(ids.isEmpty ? '' : ids.first, zhById, refs);
    return LearnState(
      ids: ids,
      index: 0,
      options: options,
      kind: kinds[0],
    );
  }

  List<String> _options(String id, Map<String, String> zhById, List<WordRef> refs) {
    final correct = zhById[id] ?? '';
    final rand = Random(id.hashCode);
    final others = refs.where((r) => r.id != id).map((r) => zhById[r.id] ?? '').toList()..shuffle(rand);
    return [correct, ...others.take(3)];
  }

  void select(String value) =>
      state = AsyncData(state.requireValue.copyWith(selected: value, revealed: true));

  Future<void> rate(int grade) async {
    final s = state.requireValue;
    final id = s.currentId;
    if (id == null) return;
    final now = DateTime.now();
    final store = ref.read(progressStoreProvider);
    final scheduler = ref.read(fsrsSchedulerProvider);
    final cards = Map<String, CardState>.from(store.progress.cards);
    cards[id] = scheduler.review(cards[id], grade, now);
    final days = Map<String, DayStat>.from(store.progress.days);
    final key = _dayKey(now);
    final old = days[key] ?? const DayStat();
    days[key] = old.copyWith(r: old.r + 1, c: old.c + (grade >= Rating.good ? 1 : 0));

    final source = ref.read(atlasSourceProvider);
    final refs = await source.loadWordRefs();
    final zhById = {for (final r in refs) r.id: r.zh};
    final next = s.index + 1;
    final nextId = next < s.ids.length ? s.ids[next] : '';
    final kinds = [QuizKind.meaning, QuizKind.picture, QuizKind.listen, QuizKind.spell];

    await store.saveProgress(store.progress.copyWith(cards: cards, days: days));
    state = AsyncData(
      LearnState(
        ids: s.ids,
        index: next,
        options: _options(nextId, zhById, refs),
        kind: kinds[next % kinds.length],
      ),
    );
  }

  String _dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

