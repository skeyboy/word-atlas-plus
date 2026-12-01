import 'dart:math';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

part 'practice_controller.g.dart';

enum PracticeMode { word, sentence, dictation }

class PracticeState {
  const PracticeState({
    required this.text,
    required this.mode,
    this.input = '',
    this.finishedAt,
  });

  final String text;
  final PracticeMode mode;
  final String input;
  final DateTime? finishedAt;

  int get correctChars {
    var n = 0;
    final len = input.length < text.length ? input.length : text.length;
    for (var i = 0; i < len; i++) {
      if (input[i] == text[i]) n++;
    }
    return n;
  }

  double get accuracy => text.isEmpty ? 0 : correctChars / text.length;

  PracticeState copyWith({String? input, DateTime? finishedAt}) => PracticeState(
        text: text,
        mode: mode,
        input: input ?? this.input,
        finishedAt: finishedAt,
      );
}

@riverpod
class PracticeController extends _$PracticeController {
  @override
  Future<PracticeState> build(String modeName) async {
    final mode = PracticeMode.values.firstWhere(
      (m) => m.name == modeName,
      orElse: () => PracticeMode.word,
    );
    final source = ref.read(atlasSourceProvider);
    final refs = await source.loadWordRefs();
    final pick = refs[Random(DateTime.now().millisecondsSinceEpoch).nextInt(refs.length)];
    String text;
    if (mode == PracticeMode.word) {
      text = pick.word;
    } else {
      final entries = await source.loadChunk(pick.order ~/ 100);
      final entry = entries.firstWhere((e) => e.id == pick.id, orElse: () => entries.first);
      text = entry.ex.isNotEmpty ? entry.ex.first.en : entry.w;
    }
    return PracticeState(text: text, mode: mode);
  }

  void input(String value) =>
      state = AsyncData(state.requireValue.copyWith(input: value));

  Future<void> finish(DateTime started) async {
    final s = state.requireValue;
    final minutes = DateTime.now().difference(started).inSeconds / 60.0;
    final wpm = minutes <= 0 ? 0.0 : (correctCharsOf(s) / 5) / minutes;
    final store = ref.read(progressStoreProvider);
    final round = TypingRound(
      at: DateTime.now().millisecondsSinceEpoch,
      mode: s.mode.name,
      items: s.text.length,
      wpm: wpm,
      accuracy: s.accuracy,
    );
    await store.saveProgress(
      store.progress.copyWith(typing: [round, ...store.progress.typing].take(50).toList()),
    );
    state = AsyncData(s.copyWith(finishedAt: DateTime.now()));
  }

  int correctCharsOf(PracticeState s) {
    var n = 0;
    final len = s.input.length < s.text.length ? s.input.length : s.text.length;
    for (var i = 0; i < len; i++) {
      if (s.input[i] == s.text[i]) n++;
    }
    return n;
  }
}
