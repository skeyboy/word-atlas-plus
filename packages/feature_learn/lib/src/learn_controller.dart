import 'dart:async';
import 'dart:math';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'session_intent.dart';

part 'learn_controller.g.dart';

/// copyWith 中“未传入”的哨兵，用于区分“不修改”和“置空”。
const Object _noChange = Object();

/// 学习会话 UI 状态：以持久化的 [ActiveSession] 为唯一进度来源。
class LearnState {
  const LearnState({
    required this.session,
    required this.refs,
    required this.byId,
    required this.entries,
    required this.chunkSize,
    required this.settings,
    required this.startedAt,
    required this.dayKey,
    required this.dayBaseline,
    this.options = const <String>[],
    this.selected,
    this.spellInput = '',
    this.revealed = false,
    this.correct = false,
    this.hinted = false,
    this.hintText,
    this.lastGrade,
    this.recommendedGrade,
    this.lastElapsedMs = 0,
  });

  final ActiveSession session;
  final List<WordRef> refs;
  final Map<String, WordRef> byId;
  final Map<String, WordEntry> entries;
  final int chunkSize;
  final AppSettings settings;

  /// 当前步骤开始时间（毫秒），用于 gradeFor 计时与当天学习时长统计。
  final int startedAt;

  /// 会话开始时所在日期，用于完成时按 sessionStats 精确回写 DayStat。
  final String dayKey;
  final DayStat dayBaseline;

  /// 已按 id 稳定洗牌的选项词 id；正确答案始终是 step.id。
  final List<String> options;
  final String? selected;
  final String spellInput;
  final bool revealed;
  final bool correct;
  final bool hinted;
  final String? hintText;
  final int? lastGrade;
  final int? recommendedGrade;
  final int lastElapsedMs;

  StudyStep? get step =>
      session.index < session.steps.length ? session.steps[session.index] : null;
  String? get currentId => step?.id;
  WordRef? get currentRef {
    final id = currentId;
    return id == null ? null : byId[id];
  }

  WordEntry? get currentEntry {
    final id = currentId;
    return id == null ? null : entries[id];
  }

  bool get finished => session.finished != null || session.index >= session.steps.length;

  ({int total, int correct, int accuracy}) get stats {
    final grades = session.graded.values.toList();
    final correct = grades.where((g) => g != Rating.again).length;
    return (
      total: grades.length,
      correct: correct,
      accuracy: grades.isEmpty ? 0 : (correct * 100 / grades.length).round(),
    );
  }

  LearnState copyWith({
    ActiveSession? session,
    List<WordRef>? refs,
    Map<String, WordRef>? byId,
    Map<String, WordEntry>? entries,
    int? chunkSize,
    AppSettings? settings,
    int? startedAt,
    String? dayKey,
    DayStat? dayBaseline,
    List<String>? options,
    Object? selected = _noChange,
    Object? spellInput = _noChange,
    bool? revealed,
    bool? correct,
    bool? hinted,
    Object? hintText = _noChange,
    Object? lastGrade = _noChange,
    Object? recommendedGrade = _noChange,
    int? lastElapsedMs,
  }) =>
      LearnState(
        session: session ?? this.session,
        refs: refs ?? this.refs,
        byId: byId ?? this.byId,
        entries: entries ?? this.entries,
        chunkSize: chunkSize ?? this.chunkSize,
        settings: settings ?? this.settings,
        startedAt: startedAt ?? this.startedAt,
        dayKey: dayKey ?? this.dayKey,
        dayBaseline: dayBaseline ?? this.dayBaseline,
        options: options ?? this.options,
        selected: identical(selected, _noChange) ? this.selected : selected as String?,
        spellInput: identical(spellInput, _noChange) ? this.spellInput : spellInput as String,
        revealed: revealed ?? this.revealed,
        correct: correct ?? this.correct,
        hinted: hinted ?? this.hinted,
        hintText: identical(hintText, _noChange) ? this.hintText : hintText as String?,
        lastGrade: identical(lastGrade, _noChange) ? this.lastGrade : lastGrade as int?,
        recommendedGrade: identical(recommendedGrade, _noChange)
            ? this.recommendedGrade
            : recommendedGrade as int?,
        lastElapsedMs: lastElapsedMs ?? this.lastElapsedMs,
      );
}

/// key 为逗号连接的词 id（避免 List 作为 family 参数的相等性问题）。
/// key 为空时恢复 Progress.session 中未完成的会话，否则新建会话。
@riverpod
class LearnController extends _$LearnController {
  @override
  Future<LearnState> build(String key) async {
    final store = ref.read(progressStoreProvider);
    final source = ref.read(atlasSourceProvider);
    final baseSettings = ref.read(appSettingsProvider);
    final fsrs = ref.read(fsrsSchedulerProvider);
    final refs = await source.loadWordRefs();
    final info = await source.loadIndex();

    final requested = key.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final progress = store.progress;
    final now = DateTime.now();
    final service = StudySessionService(refs, fsrs: fsrs);

    // 会话意图由 Today 写入，只影响本次会话且不写回设置。
    // 先 peek 后 clear：build 失败被 Riverpod 重试时仍能读到同一意图。
    final pending = PendingSessionIntent.peek();
    final intent = (pending == null || pending.isNone) ? null : pending;
    final dailyNew = sessionDailyNew(intent, todayNew: service.newToday(progress, now: now));
    final settings = dailyNew == null ? baseSettings : baseSettings.copyWith(dailyNew: dailyNew);
    final reviewOnly = intent?.reviewOnly ?? false;
    // 只复习：即使调用方多传了未学 id，也不在本轮安排新词。
    final ids = reviewOnly
        ? requested.where((id) => progress.cards.containsKey(id)).toList()
        : requested;

    final existing = progress.session;
    final resumable = ids.isEmpty &&
        intent == null &&
        existing != null &&
        existing.finished == null &&
        existing.index < existing.steps.length;
    final ActiveSession session;
    if (resumable) {
      session = existing;
    } else {
      // 空 ids 且非只复习时由今日计划生成（额外新词走会话级 dailyNew 覆盖）。
      final usePlan = ids.isEmpty && !reviewOnly;
      session = service.buildSession(
        progress,
        settings,
        ids: usePlan ? null : ids,
        reviewOnly: reviewOnly,
        progressExempt: intent?.progressExempt ?? false,
        now: now,
      );
      await store.saveProgress(progress.copyWith(session: session));
    }

    final byId = {for (final r in refs) r.id: r};
    final day = service.dayKey(now);
    final today = progress.days[day] ?? const DayStat();
    final prior = resumable ? _contribution(existing) : (n: 0, r: 0, c: 0);
    final baseline = DayStat(
      n: max(0, today.n - prior.n),
      r: max(0, today.r - prior.r),
      c: max(0, today.c - prior.c),
      t: today.t,
    );

    var result = LearnState(
      session: session,
      refs: refs,
      byId: byId,
      entries: const <String, WordEntry>{},
      chunkSize: max(1, info.chunk),
      settings: settings,
      startedAt: now.millisecondsSinceEpoch,
      dayKey: day,
      dayBaseline: baseline,
    );
    result = _prepare(result, now);

    // 首步词条在 build 内同步加载，避免首帧闪空白。
    final firstId = result.currentId;
    if (firstId != null) {
      final entry = await _fetchEntry(result, firstId);
      if (entry != null) {
        result = result.copyWith(entries: {firstId: entry});
      }
    }
    if (intent != null) PendingSessionIntent.clear();
    return result;
  }

  /// 自增 token：用户手动评分/前进或有新的自动评分排期时，作废尚未执行的旧排期。
  int _autoRateToken = 0;

  StudySessionService _service(LearnState s) => StudySessionService(s.refs, fsrs: ref.read(fsrsSchedulerProvider));

  /// 会话对统计的贡献（用于恢复会话时扣除已计入部分，避免完成时重复记账）。
  ({int n, int r, int c}) _contribution(ActiveSession s) => (
        n: s.newIds.where(s.graded.containsKey).length,
        r: s.graded.length,
        c: s.graded.values.where((g) => g != Rating.again).length,
      );

  /// 单题计时上限：后台挂起或时钟回拨后，离线时长不应计入评分与学习统计。
  /// 90s 远高于 gradeFor 的最慢阈值（拼写 20s / 其他 9s），正常作答档位不变。
  int _elapsed(LearnState s, DateTime now) =>
      min(90_000, max(0, now.millisecondsSinceEpoch - s.startedAt));

  /// 应用从后台回到前台时重置本题计时起点。
  ///
  /// 移动端锁屏/切后台期间 [LearnState.startedAt] 不会前进，若直接作答会把整段
  /// 离线时间算进 gradeFor 与 DayStat.t，出现「答对却被判 hard」。未加载、
  /// 已完成或题目未就绪时保持原状态不变。
  void resyncClock() {
    if (!ref.mounted) return;
    final s = state.value;
    if (state is! AsyncData || s == null || s.finished || s.step == null) return;
    state = AsyncData(s.copyWith(startedAt: DateTime.now().millisecondsSinceEpoch));
  }

  int _cappedSeconds(int ms) => min(90, max(0, (ms / 1000).round()));

  int _recommended(LearnState s, QuizKind kind, bool correct, int ms, bool hinted) =>
      _service(s).gradeFor(kind, correct: correct, ms: ms, hinted: hinted);

  /// 进入新步骤：重置临时答题状态，并按 id 稳定洗牌选项。
  LearnState _prepare(LearnState s, DateTime now) {
    final step = s.step;
    List<String> options = const <String>[];
    if (step is StudyQuiz && step.options.isNotEmpty) {
      options = List<String>.from(step.options);
      shuffle(options, hashSeed('${s.session.id}:${step.id}:${step.kind.name}'));
    }
    return s.copyWith(
      options: options,
      selected: null,
      spellInput: '',
      revealed: false,
      correct: false,
      hinted: false,
      hintText: null,
      lastGrade: null,
      recommendedGrade: null,
      lastElapsedMs: 0,
      startedAt: now.millisecondsSinceEpoch,
    );
  }

  ActiveSession _advance(ActiveSession s, int now) {
    final index = s.index + 1;
    return s.copyWith(
      index: index,
      finished: index >= s.steps.length ? now : null,
    );
  }

  Future<WordEntry?> _fetchEntry(LearnState s, String id) async {
    final word = s.byId[id];
    if (word == null) return null;
    final source = ref.read(atlasSourceProvider);
    final chunk = await source.loadChunk(word.order ~/ s.chunkSize);
    for (final entry in chunk) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  /// 异步补齐当前词条（intro 需要例句/音标，quiz 仅作缓存）。
  Future<void> _ensureEntry() async {
    final s = state.requireValue;
    final id = s.currentId;
    if (id == null || s.entries.containsKey(id)) return;
    final entry = await _fetchEntry(s, id);
    if (!ref.mounted || entry == null) return;
    final current = state.requireValue;
    if (current.currentId != id) return;
    state = AsyncData(current.copyWith(entries: {...current.entries, id: entry}));
  }

  Future<void> _persist({
    required LearnState s,
    required ActiveSession session,
    required Map<String, CardState> cards,
    required Map<String, DayStat> days,
    required List<String> mistakes,
  }) async {
    if (session.finished != null) {
      // 完成时用 sessionStats 精确回写当天统计（覆盖逐题累加，避免重复计数）。
      // progressExempt（错词重练等 practice 语义）不计入复习额度：
      // r/c/n 维持基线不动，仅保留逐题累计的学习时长 t。
      if (!session.progressExempt) {
        final stats = _service(s).sessionStats(session);
        final contribution = _contribution(session);
        final base = s.dayBaseline;
        days[s.dayKey] = DayStat(
          n: base.n + contribution.n,
          r: base.r + stats.total,
          c: base.c + stats.correct,
          t: (days[s.dayKey] ?? base).t,
        );
      }
    }
    final store = ref.read(progressStoreProvider);
    await store.saveProgress(
      store.progress.copyWith(
        cards: cards,
        days: days,
        mistakes: mistakes,
        session: session,
      ),
    );
  }

  Future<void> _commit({
    required LearnState s,
    required ActiveSession session,
    Map<String, CardState>? cards,
    Map<String, DayStat>? days,
    List<String>? mistakes,
  }) async {
    final progress = ref.read(progressStoreProvider).progress;
    await _persist(
      s: s,
      session: session,
      cards: cards ?? Map<String, CardState>.from(progress.cards),
      days: days ?? Map<String, DayStat>.from(progress.days),
      mistakes: mistakes ?? List<String>.from(progress.mistakes),
    );
    if (!ref.mounted) return;
    state = AsyncData(_prepare(s.copyWith(session: session), DateTime.now()));
    await _ensureEntry();
  }

  /// 选择题作答：记录选项、正确性、耗时与推荐评分。
  void select(String id) {
    final s = state.requireValue;
    final step = s.step;
    if (step is! StudyQuiz || s.revealed) return;
    final now = DateTime.now();
    final ms = _elapsed(s, now);
    final correct = id == step.id;
    state = AsyncData(
      s.copyWith(
        selected: id,
        revealed: true,
        correct: correct,
        lastElapsedMs: ms,
        recommendedGrade: _recommended(s, step.kind, correct, ms, s.hinted),
      ),
    );
    if (!s.settings.expertRating) unawaited(autoRate());
  }

  /// 拼写题作答：归一化比较英文单词。
  void submitSpell(String value) {
    final s = state.requireValue;
    final step = s.step;
    if (step is! StudyQuiz || step.kind != QuizKind.spell || s.revealed) return;
    final word = s.byId[step.id];
    if (word == null) return;
    final now = DateTime.now();
    final ms = _elapsed(s, now);
    final correct = normalize(value) == normalize(word.word);
    state = AsyncData(
      s.copyWith(
        spellInput: value,
        selected: value,
        revealed: true,
        correct: correct,
        lastElapsedMs: ms,
        recommendedGrade: _recommended(s, step.kind, correct, ms, s.hinted),
      ),
    );
    if (!s.settings.expertRating) unawaited(autoRate());
  }

  /// 提示：拼写题给首字母与长度，其他题给音标与等级。
  void hint() {
    final s = state.requireValue;
    final step = s.step;
    if (step is! StudyQuiz || s.revealed) return;
    final word = s.byId[step.id];
    if (word == null) return;
    final text = step.kind == QuizKind.spell
        ? '${word.word.substring(0, 1)}${'·' * max(0, word.word.length - 1)}（${word.word.length} 个字母）'
        : '/${word.ipa}/ · ${word.zh}';
    state = AsyncData(s.copyWith(hinted: true, hintText: text));
  }

  /// 直接看答案：按放弃处理，计入一次 Again 评分建议。
  void reveal() {
    final s = state.requireValue;
    final step = s.step;
    if (step is! StudyQuiz || s.revealed) return;
    final ms = _elapsed(s, DateTime.now());
    state = AsyncData(
      s.copyWith(
        revealed: true,
        hinted: true,
        correct: false,
        lastElapsedMs: ms,
        recommendedGrade: _recommended(s, step.kind, false, ms, true),
      ),
    );
    if (!s.settings.expertRating) unawaited(autoRate());
  }

  /// 默认路径的自动评分：展示对错反馈后按推荐等级提交，复用 [rate]。
  ///
  /// [delay] 便于 UI 的“继续”按钮/键盘即时推进；[force] 供键盘在专家模式下
  /// 也按推荐等级推进（专家 UI 四按钮仍可手动覆盖）。
  Future<void> autoRate({
    Duration delay = const Duration(milliseconds: 1000),
    bool force = false,
  }) async {
    final scheduled = state.requireValue;
    if (scheduled.settings.expertRating && !force) return;
    if (!scheduled.revealed) return;
    final scheduledId = scheduled.currentId;
    if (scheduledId == null) return;
    final token = ++_autoRateToken;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (!ref.mounted || token != _autoRateToken) return;

    // 用户可能已手动评分/切题；只在同一题仍处于“已揭示”时提交。
    final current = state.value;
    if (current == null || !current.revealed || current.currentId != scheduledId) return;
    final step = current.step;
    if (step is! StudyQuiz) return;
    final grade = current.recommendedGrade ??
        _recommended(current, step.kind, current.correct, current.lastElapsedMs, current.hinted);
    await rate(grade);
  }

  /// 评分（UI 可覆盖 gradeFor 的推荐值），首次作答才更新 FSRS/统计，
  /// 答错时按参考逻辑在 index+4 插入换题型重试（最多 2 次），随后前进。
  ///
  /// 会话带 progressExempt（错词重练等 practice 语义）时：跳过 FSRS 卡片
  /// 调度与 `DayStat.r/c/n` 记账，但会话推进、换题型 retry、错词本更新与
  /// 学习时长 t 照常——练习成绩不改进度，真实学习时间仍有效。
  Future<void> rate(int grade) async {
    _autoRateToken++; // 手动评分优先：作废尚未执行的自动评分。
    final s = state.requireValue;
    final step = s.step;
    if (step is! StudyQuiz) {
      await next();
      return;
    }
    final now = DateTime.now();
    final service = _service(s);
    final ms = s.lastElapsedMs > 0 ? s.lastElapsedMs : _elapsed(s, now);
    final exempt = s.session.progressExempt;
    final cards = Map<String, CardState>.from(ref.read(progressStoreProvider).progress.cards);
    final days = Map<String, DayStat>.from(ref.read(progressStoreProvider).progress.days);
    final mistakes = List<String>.from(ref.read(progressStoreProvider).progress.mistakes);
    var session = s.session;

    final first = !session.graded.containsKey(step.id) && !step.retry;
    if (first) {
      // practice 语义：不写 FSRS 卡片调度（cards 原样保留）。
      if (!exempt) {
        cards[step.id] = service.fsrs.review(cards[step.id], grade, now);
      }
      session = session.copyWith(
        graded: {...session.graded, step.id: grade},
      );
      if (!s.correct) {
        mistakes.remove(step.id);
        mistakes.insert(0, step.id);
        if (mistakes.length > 300) {
          mistakes.removeRange(300, mistakes.length);
        }
      }
      final day = service.dayKey(now);
      final old = days[day] ?? const DayStat();
      final seconds = _cappedSeconds(ms);
      // practice 语义：r/c/n 不计入（不计复习次数/答对数/新词数），仅累计时长。
      days[day] = exempt
          ? old.copyWith(t: old.t + seconds)
          : old.copyWith(
              r: old.r + 1,
              c: old.c + (s.correct ? 1 : 0),
              n: old.n + (session.newIds.contains(step.id) ? 1 : 0),
              t: old.t + seconds,
            );
      if (!s.correct) {
        session = _insertRetry(s, session, step, service, now);
      }
    } else {
      final day = service.dayKey(now);
      final old = days[day] ?? const DayStat();
      days[day] = old.copyWith(t: old.t + _cappedSeconds(ms));
    }

    final graded = s.copyWith(lastGrade: grade);
    await _commit(
      s: graded,
      session: _advance(session, now.millisecondsSinceEpoch),
      cards: cards,
      days: days,
      mistakes: mistakes,
    );
  }

  ActiveSession _insertRetry(
    LearnState s,
    ActiveSession session,
    StudyQuiz step,
    StudySessionService service,
    DateTime now,
  ) {
    final retries = session.steps
        .where((x) => x is StudyQuiz && x.retry && x.id == step.id)
        .length;
    if (retries >= 2) return session;
    final word = s.byId[step.id];
    if (word == null) return session;

    final kind = step.kind == QuizKind.meaning
        ? (MediaFlag.has(word.media, MediaFlag.img) ? QuizKind.picture : QuizKind.listen)
        : QuizKind.meaning;
    final options = kind == QuizKind.spell
        ? <String>[]
        : service.distractors(word, kind, now.millisecondsSinceEpoch);
    final steps = List<StudyStep>.from(session.steps);
    steps.insert(
      min(steps.length, session.index + 4),
      StudyStep.quiz(
        id: step.id,
        kind: kind,
        retry: true,
        options: options,
      ),
    );
    return session.copyWith(steps: steps);
  }

  /// 前进到下一步；intro 步骤的“我认识了”也走这里。
  Future<void> next() async {
    _autoRateToken++;
    final s = state.requireValue;
    if (s.finished) return;
    final now = DateTime.now();
    final days = Map<String, DayStat>.from(ref.read(progressStoreProvider).progress.days);
    if (s.step is StudyQuiz) {
      final old = days[s.dayKey] ?? const DayStat();
      days[s.dayKey] = old.copyWith(t: old.t + _cappedSeconds(s.lastElapsedMs));
    }
    await _commit(
      s: s,
      session: _advance(s.session, now.millisecondsSinceEpoch),
      days: days,
    );
  }

  /// 立即结束会话（写 finished 与最终统计）。
  Future<void> finish() async {
    _autoRateToken++;
    final s = state.requireValue;
    if (s.session.finished != null) return;
    final now = DateTime.now();
    final session = s.session.copyWith(finished: now.millisecondsSinceEpoch);
    await _commit(s: s, session: session);
  }
}
