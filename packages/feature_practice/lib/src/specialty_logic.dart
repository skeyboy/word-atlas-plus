import 'package:word_atlas_core/core.dart';

/// 每关 4 题（与线上同义替换数据一致）。
const int kParaphraseQuestionsPerLevel = 4;

/// 关卡地图上的星级：用累计答对数（上限为每关 4 题）交给 [paraphraseStars]。
///
/// 只增加不回退：错题重练也会累加 c，星级不会因多练一轮而变低。
/// 没练过返回 0 星；数据结构不新增字段，不改变 Progress.version。
int paraphraseLevelStars(DrillRecord? record) {
  if (record == null || record.n <= 0) return 0;
  return paraphraseStars(record.c, kParaphraseQuestionsPerLevel);
}

/// 某一组的通过状态（drill key 为 `conf:<id>`）。
bool confusableGroupPassed(
  Map<String, DrillRecord> drills,
  String id,
) =>
    confusablePassed(drills[confusableDrillKey(id)]);

/// 同义替换逐题作答状态。纯逻辑，便于 package:test 单测。
class ParaphraseRun {
  const ParaphraseRun({
    required this.questions,
    this.index = 0,
    this.selections = const <int?>[],
    this.checked = false,
    this.finished = false,
  });

  final List<ParaphraseQuestion> questions;
  final int index;

  /// 每题被选中的选项下标（0 基）；未作答为 null。
  final List<int?> selections;
  final bool checked;
  final bool finished;

  int get total => questions.length;
  bool get hasCurrent => index < total;
  ParaphraseQuestion? get current => hasCurrent ? questions[index] : null;

  int? get currentSelection =>
      index < selections.length ? selections[index] : null;

  /// 选项文本来自 core 的 [paraphraseOptions]。
  List<String> optionsOf(ParaphraseQuestion question) =>
      paraphraseOptions(question);

  bool isCorrectAt(int i) {
    if (i < 0 || i >= total) return false;
    final selection = i < selections.length ? selections[i] : null;
    if (selection == null) return false;
    final question = questions[i];
    final options = paraphraseOptions(question);
    if (selection < 0 || selection >= options.length) return false;
    return judgeParaphraseAnswer(question, selection);
  }

  int get correctCount {
    var n = 0;
    for (var i = 0; i < total; i++) {
      if (isCorrectAt(i)) n++;
    }
    return n;
  }

  List<int> get wrongIndices => [
        for (var i = 0; i < total; i++)
          if (i < selections.length && selections[i] != null && !isCorrectAt(i))
            i,
      ];

  int get stars => paraphraseStars(correctCount, total);

  ParaphraseRun copyWith({
    List<ParaphraseQuestion>? questions,
    int? index,
    List<int?>? selections,
    bool? checked,
    bool? finished,
  }) =>
      ParaphraseRun(
        questions: questions ?? this.questions,
        index: index ?? this.index,
        selections: selections ?? this.selections,
        checked: checked ?? this.checked,
        finished: finished ?? this.finished,
      );

  ParaphraseRun select(int value) {
    if (!hasCurrent || checked || finished) return this;
    final next = List<int?>.from(selections);
    while (next.length <= index) {
      next.add(null);
    }
    next[index] = value;
    return copyWith(selections: next);
  }

  ParaphraseRun check() =>
      hasCurrent && !checked && currentSelection != null
          ? copyWith(checked: true)
          : this;

  /// 进入下一题；最后一题后标记 finished。
  ParaphraseRun next() {
    if (!hasCurrent) return this;
    final nextIndex = index + 1;
    return copyWith(index: nextIndex, checked: false, finished: nextIndex >= total);
  }

  /// 错题重练：只保留做错的题，重新计数。
  factory ParaphraseRun.onlyWrong(ParaphraseRun run) => ParaphraseRun(
        questions: [for (final i in run.wrongIndices) run.questions[i]],
      );
}

/// 易混词小组小测状态。纯逻辑，判定走 core 的 [judgeConfusableQuiz]。
class ConfusableQuizRun {
  const ConfusableQuizRun({
    required this.questions,
    this.index = 0,
    this.selections = const <int?>[],
    this.checked = false,
    this.finished = false,
  });

  final List<ConfusableQuiz> questions;
  final int index;
  final List<int?> selections;
  final bool checked;
  final bool finished;

  int get total => questions.length;
  bool get hasCurrent => index < total;
  ConfusableQuiz? get current => hasCurrent ? questions[index] : null;

  int? get currentSelection =>
      index < selections.length ? selections[index] : null;

  bool isCorrectAt(int i) {
    if (i < 0 || i >= total) return false;
    final selection = i < selections.length ? selections[i] : null;
    if (selection == null) return false;
    final quiz = questions[i];
    if (selection < 0 || selection >= quiz.options.length) return false;
    return judgeConfusableQuiz(quiz, selection);
  }

  int get correctCount {
    var n = 0;
    for (var i = 0; i < total; i++) {
      if (isCorrectAt(i)) n++;
    }
    return n;
  }

  List<int> get wrongIndices => [
        for (var i = 0; i < total; i++)
          if (i < selections.length && selections[i] != null && !isCorrectAt(i))
            i,
      ];

  ConfusableQuizRun copyWith({
    List<ConfusableQuiz>? questions,
    int? index,
    List<int?>? selections,
    bool? checked,
    bool? finished,
  }) =>
      ConfusableQuizRun(
        questions: questions ?? this.questions,
        index: index ?? this.index,
        selections: selections ?? this.selections,
        checked: checked ?? this.checked,
        finished: finished ?? this.finished,
      );

  ConfusableQuizRun select(int value) {
    if (!hasCurrent || checked || finished) return this;
    final next = List<int?>.from(selections);
    while (next.length <= index) {
      next.add(null);
    }
    next[index] = value;
    return copyWith(selections: next);
  }

  ConfusableQuizRun check() =>
      hasCurrent && !checked && currentSelection != null
          ? copyWith(checked: true)
          : this;

  ConfusableQuizRun next() {
    if (!hasCurrent) return this;
    final nextIndex = index + 1;
    return copyWith(index: nextIndex, checked: false, finished: nextIndex >= total);
  }

  factory ConfusableQuizRun.onlyWrong(ConfusableQuizRun run) =>
      ConfusableQuizRun(
        questions: [for (final i in run.wrongIndices) run.questions[i]],
      );
}

/// 易混词组筛选：先按词形 / 中文搜索，再委托 core 的状态与档位筛选。
///
/// 搜索命中词组里的任意单词（英文或中文释义）或辨析要点。
List<ConfusableGroup> searchConfusableGroups(
  Iterable<ConfusableGroup> groups, {
  String query = '',
  Map<String, DrillRecord> drills = const <String, DrillRecord>{},
  ConfusableStatusFilter status = ConfusableStatusFilter.all,
  Set<int>? cefrLevels,
}) {
  final needle = query.trim().toLowerCase();
  final matched = needle.isEmpty
      ? groups
      : groups.where((group) {
          if (group.words.any(
                (w) =>
                    w.word.toLowerCase().contains(needle) ||
                    w.zh.toLowerCase().contains(needle),
              )) {
            return true;
          }
          return group.core.toLowerCase().contains(needle) ||
              group.points.any((p) => p.toLowerCase().contains(needle));
        });
  return filterConfusableGroups(
    matched,
    drills: drills,
    status: status,
    cefrLevels: cefrLevels,
  );
}

/// 把一次专项作答写回 `progress.drills` 并保存。
///
/// 只用 `mergeDrillRecord` + `withDrillRecord`，沿用 `{n,c,last}`，不写
/// cards/days/mistakes；持久化失败时吞掉异常并返回 null，不影响作答流程。
class SpecialtyDrillWriter {
  SpecialtyDrillWriter(this._store);

  final ProgressStore _store;

  Future<DrillRecord?> write(
    String key, {
    required int correct,
    required int total,
    int? now,
  }) async {
    final progress = _store.progress;
    final record = mergeDrillRecord(
      progress.drills[key],
      correct: correct,
      total: total,
      now: now ?? DateTime.now().millisecondsSinceEpoch,
    );
    try {
      await _store.saveProgress(
        progress.copyWith(
          drills: withDrillRecord(progress.drills, key, record),
        ),
      );
    } on Object {
      return null;
    }
    // 只读进度端口会静默忽略写入；此时不把未落盘的结果当成通过。
    if (_store.progress.drills[key] != record) return null;
    return record;
  }
}
