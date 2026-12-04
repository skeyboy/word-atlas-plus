import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'practice_judge.dart';
import 'practice_metrics.dart';
import 'practice_selection.dart';
import 'practice_sets.dart';

part 'practice_controller.g.dart';

/// 练习模式：单词 / 例句 / 听写。
enum PracticeMode { word, sentence, dictation }

/// 每轮题目数量（线上对齐为 10；X2 原为 5）。
const int kPracticeQuestions = kPracticeQuestionsPerRound;

/// 线上对齐：practice 成绩保留最近 500 条（practice-reading.md §1.8）。
const int kTypingHistoryLimit = 500;

/// 单题实时计时的有效上限（毫秒）。
///
/// 切后台 / 时钟回拨时 [PracticeState.liveElapsedMs] 会被截断到该上限，
/// 避免把整段静止时间算进 WPM 并随结算落盘。正常答题（<90s）不受影响。
const int kPracticeLiveElapsedCapMs = 90 * 1000;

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
    this.source,
    this.audioKind = 'ex',
    this.accent = 'uk',
    this.exampleZh = '',
    this.audioAvailable = true,
  });

  final String id;
  final String word;
  final String zh;
  final String ipa;

  /// 媒体位标记（听写模式发音按钮用）。
  final int media;
  final String target;

  /// 听写专用：句子来源（日常 / 雅思）、音频位、口音与中文提示。
  final DictationSource? source;
  final String audioKind;
  final String accent;
  final String exampleZh;
  final bool audioAvailable;
}

/// 多题连续练习状态：题目队列、每题输入、逐词判定与计时。
class PracticeState {
  const PracticeState({
    required this.mode,
    required this.items,
    this.set = DictationSet.daily,
    this.index = 0,
    this.inputs = const <String>[],
    this.frozenCorrect = const <int>[],
    this.frozenTyped = const <int>[],
    this.judgements = const <PracticeJudgement?>[],
    this.playCounts = const <int>[],
    this.checked = false,
    this.elapsedMs = 0,
    required this.currentStartMs,
    this.finished = false,
  });

  final PracticeMode mode;
  final List<PracticeItem> items;
  final DictationSet set;
  final int index;

  /// 每题的当前输入。
  final List<String> inputs;

  /// 已提交题目的逐字符正确数（打字模式）。
  final List<int> frozenCorrect;

  /// 已提交题目的输入字符数（打字模式准确率分母）。
  final List<int> frozenTyped;

  /// 每题的词级判定（提交/检查答案时写入）。
  final List<PracticeJudgement?> judgements;

  /// 听写每题播放次数。
  final List<int> playCounts;

  /// 当前题已检查、等待进入下一题（听写模式）。
  final bool checked;

  /// 已提交题目累计用时（毫秒）。
  final int elapsedMs;

  /// 当前题开始时间（毫秒时间戳）。
  final int currentStartMs;
  final bool finished;

  bool get hasItems => items.isNotEmpty;

  PracticeItem? get current => index < items.length ? items[index] : null;

  String get currentInput => index < inputs.length ? inputs[index] : '';

  PracticeJudgement? get currentJudgement =>
      index < judgements.length ? judgements[index] : null;

  int get currentPlayCount =>
      index < playCounts.length ? playCounts[index] : 0;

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
    if (item == null || checked) return 0;
    return correctCharsOf(currentInput, item.target);
  }

  /// 打字模式：正确字符数。
  int get totalCorrectChars =>
      frozenCorrect.fold(0, (a, b) => a + b) + liveCorrect;

  /// 听写模式：所有已检查句子的正确词数（WPM 分子）。
  int get totalCorrectWords => judgements.fold<int>(
        0,
        (sum, j) => sum + (j?.correct ?? 0),
      );

  /// 打字模式：已输入字符数（含当前题）。
  int get typedChars {
    var n = frozenTyped.fold(0, (a, b) => a + b);
    if (!finished && current != null) n += currentInput.length;
    return n;
  }

  /// 当前题实时用时（毫秒），结束后为 0。
  ///
  /// 上限 [kPracticeLiveElapsedCapMs]：切后台 / 时钟回拨时不要把整段
  /// 静止时间算进 WPM；正常答题（<90s）语义不变。
  int get liveElapsedMs {
    if (finished) return 0;
    final raw = DateTime.now().millisecondsSinceEpoch - currentStartMs;
    if (raw <= 0) return 0;
    return raw > kPracticeLiveElapsedCapMs ? kPracticeLiveElapsedCapMs : raw;
  }

  int get totalElapsedMs => elapsedMs + liveElapsedMs;

  Iterable<PracticeJudgement> get checkedJudgements =>
      judgements.whereType<PracticeJudgement>();

  /// 打字按字符、听写按词级 score 平均；空值 100%。
  double get accuracy => mode == PracticeMode.dictation
      ? dictationAccuracy(checkedJudgements)
      : practiceAccuracy(correct: totalCorrectChars, total: typedChars);

  /// 打字 / 听写 WPM（听写上限 400，用时 <1s 归零）。
  double get wpm => mode == PracticeMode.dictation
      ? dictationWpm(
          correctWords: totalCorrectWords,
          elapsedMs: totalElapsedMs,
        )
      : practiceWpm(units: totalCorrectChars, elapsedMs: totalElapsedMs);

  /// 最长连续正确词数。
  int get bestRun => checkedJudgements.fold<int>(
        0,
        (best, j) => j.bestRun > best ? j.bestRun : best,
      );

  /// 词语全部正确的句子数（含多写时原词全对）。
  int get perfectSentences => checkedJudgements
      .where((j) => j.score == 1.0 && j.total > 0)
      .length;

  PracticeState copyWith({
    int? index,
    List<String>? inputs,
    List<int>? frozenCorrect,
    List<int>? frozenTyped,
    List<PracticeJudgement?>? judgements,
    List<int>? playCounts,
    bool? checked,
    int? elapsedMs,
    int? currentStartMs,
    bool? finished,
    DictationSet? set,
  }) =>
      PracticeState(
        mode: mode,
        items: items,
        set: set ?? this.set,
        index: index ?? this.index,
        inputs: inputs ?? this.inputs,
        frozenCorrect: frozenCorrect ?? this.frozenCorrect,
        frozenTyped: frozenTyped ?? this.frozenTyped,
        judgements: judgements ?? this.judgements,
        playCounts: playCounts ?? this.playCounts,
        checked: checked ?? this.checked,
        elapsedMs: elapsedMs ?? this.elapsedMs,
        currentStartMs: currentStartMs ?? this.currentStartMs,
        finished: finished ?? this.finished,
      );
}

/// 把模式、选词范围与听写句集编码进 provider 参数，避免改动生成的 family 签名。
String practiceKey(
  PracticeMode mode,
  PracticeScope scope, [
  DictationSet set = DictationSet.daily,
]) =>
    '${mode.name}:${scope.name}:${set.name}';

({PracticeMode mode, PracticeScope scope, DictationSet set}) parsePracticeKey(
  String key,
) {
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
  final set = parts.length > 2
      ? DictationSet.values.firstWhere(
          (d) => d.name == parts[2],
          orElse: () => DictationSet.daily,
        )
      : DictationSet.daily;
  return (mode: mode, scope: scope, set: set);
}

/// 按 order 加载词条并按 id 建索引。
Future<Map<String, WordEntry>> _loadEntries(
  AtlasSource source,
  Iterable<WordRef> picks,
) async {
  final info = await source.loadIndex();
  final chunkSize = info.chunk <= 0 ? 100 : info.chunk;
  final cache = <int, List<WordEntry>>{};
  final byId = <String, WordEntry>{};
  for (final r in picks) {
    final list = cache[r.order ~/ chunkSize] ??=
        await source.loadChunk(r.order ~/ chunkSize);
    for (final e in list) {
      if (e.id == r.id) {
        byId[r.id] = e;
        break;
      }
    }
  }
  return byId;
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
    final byRef = {for (final r in refs) r.id: r};
    final picks = [for (final id in ids) byRef[id]].whereType<WordRef>().toList();
    final byEntry = await _loadEntries(source, picks);

    final items = <PracticeItem>[];
    if (mode == PracticeMode.dictation) {
      final candidates = <DictationCandidate>[];
      for (final r in picks) {
        final e = byEntry[r.id];
        if (e == null) continue;
        candidates.add(DictationCandidate(
          id: r.id,
          word: r.word,
          zh: r.zh,
          ipa: r.ipa,
          media: r.media,
          dailyText: e.ex.isNotEmpty ? e.ex.first.en : '',
          dailyZh: e.ex.isNotEmpty ? e.ex.first.zh : r.zh,
          ieltsText: e.ex.length > 1 ? e.ex[1].en : '',
          ieltsZh: e.ex.length > 1 ? e.ex[1].zh : r.zh,
          hasDailyAudio: MediaFlag.has(r.media, MediaFlag.ex),
          hasIeltsAudio: MediaFlag.has(r.media, MediaFlag.ex2),
        ));
      }
      final specs = pickDictationItems(
        candidates: candidates,
        set: args.set,
        seed: DateTime.now().millisecondsSinceEpoch,
      );
      for (final spec in specs) {
        final r = picks.firstWhere((x) => x.id == spec.candidate.id);
        items.add(PracticeItem(
          id: r.id,
          word: r.word,
          zh: r.zh,
          ipa: r.ipa,
          media: r.media,
          target: spec.text,
          source: spec.source,
          audioKind: spec.audioKind,
          accent: spec.accent,
          exampleZh: spec.zh,
          audioAvailable: spec.audioAvailable,
        ));
      }
    } else {
      for (final r in picks) {
        final e = byEntry[r.id];
        final target = mode == PracticeMode.sentence && e != null && e.ex.isNotEmpty
            ? e.ex.first.en
            : r.word;
        items.add(PracticeItem(
          id: r.id,
          word: r.word,
          zh: r.zh,
          ipa: r.ipa,
          media: r.media,
          target: target,
        ));
      }
    }

    return PracticeState(
      mode: mode,
      set: args.set,
      items: items,
      inputs: List.filled(items.length, ''),
      // 逐题计数必须按题目数初始化：submit() 按下标写入，空列表会越界。
      frozenCorrect: List<int>.filled(items.length, 0),
      frozenTyped: List<int>.filled(items.length, 0),
      judgements: List<PracticeJudgement?>.filled(items.length, null),
      playCounts: List<int>.filled(items.length, 0),
      currentStartMs: DateTime.now().millisecondsSinceEpoch,
      finished: items.isEmpty,
    );
  }

  /// 实时记录当前题输入。
  void input(String value) {
    final s = state.value;
    if (s == null || s.finished || s.current == null || s.checked) return;
    final inputs = [...s.inputs]..[s.index] = value;
    state = AsyncData(s.copyWith(inputs: inputs));
  }

  /// 听写播放时计数（每轮统计平均播放次数）。
  void recordPlay() {
    final s = state.value;
    if (s == null || s.finished || s.current == null) return;
    final counts = [...s.playCounts]..[s.index] = s.currentPlayCount + 1;
    state = AsyncData(s.copyWith(playCounts: counts));
  }

  /// 应用从后台回到前台时重新校准计时起点。
  ///
  /// 只重置「进行中且未完成」题目的 [PracticeState.currentStartMs]，
  /// 已提交 / 已结算的题目保持原值，保证可重复调用（幂等）。
  /// 这样后台停留的时长不会计入 WPM，也不会随结算落盘。
  void resyncClock() {
    if (!ref.mounted) return;
    final s = state.value;
    if (s == null || s.finished || s.current == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    state = AsyncData(s.copyWith(currentStartMs: now));
  }

  /// 提交当前题：先用 judge 做词级判定。
  ///
  /// 听写模式第一次调用为「检查答案」（展示逐词着色与反馈），
  /// 第二次调用才进入下一题；打字模式直接进下一题。
  Future<void> submit() async {
    final s = state.value;
    if (s == null || s.finished || s.current == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final idx = s.index;
    final judgement = judgePracticeWords(s.current!.target, s.inputs[idx]);
    final judgements = [...s.judgements]..[idx] = judgement;
    final frozenTyped = [...s.frozenTyped]..[idx] = s.currentInput.length;

    if (s.mode == PracticeMode.dictation && !s.checked) {
      state = AsyncData(s.copyWith(
        judgements: judgements,
        frozenTyped: frozenTyped,
        checked: true,
      ));
      return;
    }

    final frozenCorrect = s.mode == PracticeMode.dictation
        ? s.frozenCorrect
        : [...s.frozenCorrect]
          ..[idx] = PracticeState.correctCharsOf(s.inputs[idx], s.current!.target);
    // 用带 90s 上限的实时用时，避免后台停留时长被冻结进结算数据。
    final elapsedMs = s.elapsedMs + s.liveElapsedMs;
    final nextIndex = idx + 1;
    final done = nextIndex >= s.items.length;

    final next = s.copyWith(
      index: nextIndex,
      inputs: s.inputs,
      judgements: judgements,
      frozenTyped: frozenTyped,
      frozenCorrect: frozenCorrect,
      elapsedMs: elapsedMs,
      currentStartMs: now,
      checked: false,
      finished: done,
    );
    state = AsyncData(next);
    if (done) await _persist(next);
  }

  /// 结算 WPM / 正确率，写入 progress.typing（保留最近 500 条）。
  ///
  /// 只写 `typing`，不写 `cards`/FSRS：练习成绩不计入单词复习进度。
  Future<void> _persist(PracticeState s) async {
    final round = TypingRound(
      at: DateTime.now().millisecondsSinceEpoch,
      mode: s.mode.name,
      items: s.items.length,
      wpm: s.wpm,
      accuracy: s.accuracy,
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
