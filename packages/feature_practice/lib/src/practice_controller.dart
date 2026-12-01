import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'practice_selection.dart';

part 'practice_controller.g.dart';

/// 练习模式：单词 / 例句 / 听写。
enum PracticeMode { word, sentence, dictation }

/// 每轮题目数量。
const int kPracticeQuestions = 5;

/// 线上对齐：practice 成绩保留最近 500 条（practice-reading.md §1.8）。
const int kTypingHistoryLimit = 500;

/// 把新一轮成绩插到最前并裁到最近 500 条。
///
/// `Progress.typing` 是列表，容量变化不需要 schema 迁移；
/// 调用方只改 `typing`，不写 `cards`/FSRS，保证不计入复习进度。
List<TypingRound> appendTypingRound(
  List<TypingRound> history,
  TypingRound round,
) =>
    [round, ...history].take(kTypingHistoryLimit).toList();

/// 一道练习题：target 为需要打出的英文文本。
class PracticeItem {
  const PracticeItem({
    required this.id,
    required this.word,
    required this.zh,
    required this.ipa,
    required this.media,
    required this.target,
  });

  final String id;
  final String word;
  final String zh;
  final String ipa;

  /// 媒体位标记（听写模式发音按钮用）。
  final int media;
  final String target;
}

/// 多题连续打字练习状态：题目队列、每题输入、逐字符正确数与累计用时。
class PracticeState {
  const PracticeState({
    required this.mode,
    required this.items,
    this.index = 0,
    this.inputs = const <String>[],
    this.frozenCorrect = const <int>[],
    this.elapsedMs = 0,
    required this.currentStartMs,
    this.finished = false,
  });

  final PracticeMode mode;
  final List<PracticeItem> items;
  final int index;

  /// 每题的当前输入。
  final List<String> inputs;

  /// 已提交题目的逐字符正确数（当前题实时计算）。
  final List<int> frozenCorrect;

  /// 已提交题目累计用时（毫秒）。
  final int elapsedMs;

  /// 当前题开始时间（毫秒时间戳）。
  final int currentStartMs;
  final bool finished;

  bool get hasItems => items.isNotEmpty;

  PracticeItem? get current => index < items.length ? items[index] : null;

  String get currentInput => index < inputs.length ? inputs[index] : '';

  /// 逐字符正确数（与目标文本按位对齐比较）。
  static int correctCharsOf(String input, String target) {
    var n = 0;
    final len = input.length < target.length ? input.length : target.length;
    for (var i = 0; i < len; i++) {
      if (input[i] == target[i]) n++;
    }
    return n;
  }

  int get liveCorrect {
    final item = current;
    if (item == null) return 0;
    return correctCharsOf(currentInput, item.target);
  }

  int get totalCorrect => frozenCorrect.fold(0, (a, b) => a + b) + liveCorrect;

  /// 已尝试题目的目标文本总长度（已提交 + 当前题）。
  int get totalChars {
    var n = 0;
    for (var i = 0; i <= index && i < items.length; i++) {
      n += items[i].target.length;
    }
    return n;
  }

  /// 当前题实时用时（毫秒），结束后为 0。
  int get liveElapsedMs =>
      finished ? 0 : DateTime.now().millisecondsSinceEpoch - currentStartMs;

  int get totalElapsedMs => elapsedMs + liveElapsedMs;

  double get accuracy {
    final chars = totalChars;
    return chars == 0 ? 0 : totalCorrect / chars;
  }

  /// 整体 WPM：正确字符数 / 5 / 分钟。
  double get wpm {
    final minutes = totalElapsedMs / 60000.0;
    if (minutes <= 0) return 0;
    return (totalCorrect / 5) / minutes;
  }

  PracticeState copyWith({
    int? index,
    List<String>? inputs,
    List<int>? frozenCorrect,
    int? elapsedMs,
    int? currentStartMs,
    bool? finished,
  }) =>
      PracticeState(
        mode: mode,
        items: items,
        index: index ?? this.index,
        inputs: inputs ?? this.inputs,
        frozenCorrect: frozenCorrect ?? this.frozenCorrect,
        elapsedMs: elapsedMs ?? this.elapsedMs,
        currentStartMs: currentStartMs ?? this.currentStartMs,
        finished: finished ?? this.finished,
      );
}

/// 把模式与选词范围编码进 provider 参数，避免改动生成的 family 签名。
String practiceKey(PracticeMode mode, PracticeScope scope) =>
    '${mode.name}:${scope.name}';

({PracticeMode mode, PracticeScope scope}) parsePracticeKey(String key) {
  final parts = key.split(':');
  final mode = PracticeMode.values.firstWhere(
    (m) => m.name == parts.first,
    orElse: () => PracticeMode.word,
  );
  final scope = parts.length > 1
      ? PracticeScope.values.firstWhere(
          (s) => s.name == parts[1],
          orElse: () => PracticeScope.recent,
        )
      : PracticeScope.recent;
  return (mode: mode, scope: scope);
}

@riverpod
class PracticeController extends _$PracticeController {
  @override
  Future<PracticeState> build(String key) async {
    final args = parsePracticeKey(key);
    final mode = args.mode;
    final source = ref.read(atlasSourceProvider);
    final store = ref.read(progressStoreProvider);
    final refs = await source.loadWordRefs();
    final pool = practicePoolIds(
      refs: refs,
      progress: store.progress,
      startLevel: store.settings.startLevel,
      scope: args.scope,
    );
    final ids = pickPracticeIds(
      pool,
      DateTime.now().millisecondsSinceEpoch,
      kPracticeQuestions,
    );
    final byId = {for (final r in refs) r.id: r};
    final picks = [for (final id in ids) byId[id]].whereType<WordRef>().toList();

    final items = <PracticeItem>[];
    if (mode == PracticeMode.sentence) {
      final info = await source.loadIndex();
      final chunkSize = info.chunk <= 0 ? 100 : info.chunk;
      final cache = <int, List<WordEntry>>{};
      for (final r in picks) {
        final list = cache[r.order ~/ chunkSize] ??=
            await source.loadChunk(r.order ~/ chunkSize);
        WordEntry? entry;
        for (final e in list) {
          if (e.id == r.id) {
            entry = e;
            break;
          }
        }
        final target =
            entry != null && entry.ex.isNotEmpty ? entry.ex.first.en : r.word;
        items.add(PracticeItem(
          id: r.id,
          word: r.word,
          zh: r.zh,
          ipa: r.ipa,
          media: r.media,
          target: target,
        ));
      }
    } else {
      // word / dictation：目标为单词本身，听写模式给发音与中文提示。
      for (final r in picks) {
        items.add(PracticeItem(
          id: r.id,
          word: r.word,
          zh: r.zh,
          ipa: r.ipa,
          media: r.media,
          target: r.word,
        ));
      }
    }

    return PracticeState(
      mode: mode,
      items: items,
      inputs: List.filled(items.length, ''),
      currentStartMs: DateTime.now().millisecondsSinceEpoch,
      finished: items.isEmpty,
    );
  }

  /// 实时记录当前题输入。
  void input(String value) {
    final s = state.value;
    if (s == null || s.finished || s.current == null) return;
    final inputs = [...s.inputs]..[s.index] = value;
    state = AsyncData(s.copyWith(inputs: inputs));
  }

  /// 提交当前题：定格正确数与用时，进入下一题；最后一题结算并持久化。
  Future<void> submit() async {
    final s = state.value;
    if (s == null || s.finished || s.current == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final frozen = [
      ...s.frozenCorrect,
      PracticeState.correctCharsOf(s.inputs[s.index], s.current!.target),
    ];
    final elapsedMs = s.elapsedMs + (now - s.currentStartMs);
    final nextIndex = s.index + 1;
    final done = nextIndex >= s.items.length;

    if (!done) {
      state = AsyncData(s.copyWith(
        index: nextIndex,
        frozenCorrect: frozen,
        elapsedMs: elapsedMs,
        currentStartMs: now,
      ));
      return;
    }

    final finalState = s.copyWith(
      index: nextIndex,
      frozenCorrect: frozen,
      elapsedMs: elapsedMs,
      finished: true,
    );
    state = AsyncData(finalState);
    await _persist(finalState);
  }

  /// 结算整体 WPM 与正确率，写入 progress.typing（保留最近 500 条）。
  ///
  /// 只写 `typing`，不写 `cards`/FSRS：练习成绩不计入单词复习进度。
  Future<void> _persist(PracticeState s) async {
    final minutes = s.elapsedMs / 60000.0;
    final round = TypingRound(
      at: DateTime.now().millisecondsSinceEpoch,
      mode: s.mode.name,
      items: s.items.length,
      wpm: minutes > 0 ? (s.totalCorrect / 5) / minutes : 0,
      accuracy: s.totalChars == 0 ? 0 : s.totalCorrect / s.totalChars,
    );
    try {
      final store = ref.read(progressStoreProvider);
      await store.saveProgress(
        store.progress.copyWith(
          typing: appendTypingRound(store.progress.typing, round),
        ),
      );
    } catch (_) {
      // 持久化失败不影响练习流程。
    }
  }
}
