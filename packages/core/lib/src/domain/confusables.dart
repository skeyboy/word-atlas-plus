import 'package:freezed_annotation/freezed_annotation.dart';

import 'reading.dart';

part 'confusables.freezed.dart';
part 'confusables.g.dart';

String _confText(Object? v) => v == null ? '' : v.toString();

List<String> _confTexts(Object? v) => v is List
    ? [for (final e in v) if (e != null) e.toString()]
    : <String>[];

/// 易混词组中的一个词。可选 [id] 用于把词与条目 / 音频对齐。
@freezed
abstract class ConfusableWord with _$ConfusableWord {
  const factory ConfusableWord({
    @JsonKey(name: 'w', fromJson: _confText) required String word,
    @JsonKey(fromJson: _confText) @Default('') String pos,
    @JsonKey(fromJson: _confText) @Default('') String zh,
    @JsonKey(fromJson: _confText) @Default('') String cefr,
    @JsonKey(fromJson: _confText) @Default('') String id,
  }) = _ConfusableWord;

  factory ConfusableWord.fromJson(Map<String, dynamic> json) =>
      _$ConfusableWordFromJson(json);
}

/// 中英对照例句。
@freezed
abstract class ConfusableExample with _$ConfusableExample {
  const factory ConfusableExample({
    @JsonKey(fromJson: _confText) required String en,
    @JsonKey(fromJson: _confText) required String zh,
  }) = _ConfusableExample;

  factory ConfusableExample.fromJson(Map<String, dynamic> json) =>
      _$ConfusableExampleFromJson(json);
}

/// 每组的小测题（线上每组 3 题）。线上 quiz 字段形状可能随数据微调，
/// 这里保留 [raw] 供 UI 读取额外信息，常用字段已归一化。
@freezed
abstract class ConfusableQuiz with _$ConfusableQuiz {
  const factory ConfusableQuiz({
    @JsonKey(fromJson: _confText) @Default('') String prompt,
    @JsonKey(name: 'opts', fromJson: _confTexts)
    @Default(<String>[])
    List<String> options,
    @JsonKey(fromJson: _confText) @Default('') String answer,
    @JsonKey(fromJson: _confText) @Default('') String explanation,
    @Default(<String, dynamic>{}) Map<String, dynamic> raw,
  }) = _ConfusableQuiz;

  factory ConfusableQuiz.fromJson(Map<String, dynamic> json) =>
      _$ConfusableQuizFromJson(json);
}

/// 一组易混词（线上共 226 组）。
@freezed
abstract class ConfusableGroup with _$ConfusableGroup {
  const factory ConfusableGroup({
    @JsonKey(fromJson: _confText) required String id,
    @Default(<ConfusableWord>[]) List<ConfusableWord> words,
    @JsonKey(fromJson: _confText) @Default('') String core,
    @JsonKey(fromJson: _confTexts) @Default(<String>[]) List<String> points,
    @JsonKey(name: 'ex') @Default(<ConfusableExample>[])
    List<ConfusableExample> examples,
    @JsonKey(name: 'quiz') @Default(<ConfusableQuiz>[])
    List<ConfusableQuiz> quizzes,
    @JsonKey(fromJson: _confText) @Default('') String cefr,
  }) = _ConfusableGroup;

  factory ConfusableGroup.fromJson(Map<String, dynamic> json) =>
      _$ConfusableGroupFromJson(json);
}

/// 筛选面板的通过状态维度。
enum ConfusableStatusFilter {
  all,
  passed,
  pending;

  static ConfusableStatusFilter from(String v) => ConfusableStatusFilter.values
      .firstWhere(
        (e) => e.name == v,
        orElse: () => ConfusableStatusFilter.all,
      );
}

/// 易混词 drill key：`conf:<id>`，沿用 `DrillRecord{n,c,last}`。
String confusableDrillKey(String id) => 'conf:$id';

/// 累计答对 3 次视为通过（每组 3 题）。
bool confusablePassed(DrillRecord? record) =>
    record != null && record.c >= 3;

/// 难度档位：A1..C2 → 0..5；也接受 0..5 数字。数据未提供时返回 null，
/// UI 不要为缺失 cefr 的组硬造难度。
int? confusableDifficulty(ConfusableGroup group) {
  final raw = group.cefr.trim();
  if (raw.isEmpty) return null;
  const levels = <String>['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];
  final upper = raw.toUpperCase();
  final named = levels.indexOf(upper);
  if (named >= 0) return named;
  final n = int.tryParse(raw);
  if (n != null && n >= 0 && n <= 5) return n;
  return null;
}

/// 按通过状态与 CEFR 档位筛选；[cefrLevels] 为 null / 空集表示不限难度，
/// 没有难度数据的组只在不限难度时保留。
List<ConfusableGroup> filterConfusableGroups(
  Iterable<ConfusableGroup> groups, {
  Map<String, DrillRecord> drills = const <String, DrillRecord>{},
  ConfusableStatusFilter status = ConfusableStatusFilter.all,
  Set<int>? cefrLevels,
}) {
  final levels = cefrLevels ?? const <int>{};
  return groups.where((group) {
    if (levels.isNotEmpty) {
      final difficulty = confusableDifficulty(group);
      if (difficulty == null || !levels.contains(difficulty)) return false;
    }
    if (status == ConfusableStatusFilter.all) return true;
    final passed = confusablePassed(drills[confusableDrillKey(group.id)]);
    return status == ConfusableStatusFilter.passed ? passed : !passed;
  }).toList();
}

int _confOptionIndex(Object? token, int length) {
  if (length <= 0) return -1;
  final s = token?.toString().trim().toLowerCase() ?? '';
  if (s.isEmpty) return -1;
  final n = int.tryParse(s);
  if (n != null) {
    if (n >= 0 && n < length) return n;
    if (n >= 1 && n <= length) return n - 1;
    return -1;
  }
  if (s.length == 1 && s.codeUnitAt(0) >= 97 && s.codeUnitAt(0) <= 122) {
    final i = s.codeUnitAt(0) - 97;
    return i < length ? i : -1;
  }
  return -1;
}

int _confOptionTextIndex(List<String> options, String text) {
  final needle = text.trim().toLowerCase();
  if (needle.isEmpty) return -1;
  for (var i = 0; i < options.length; i++) {
    if (options[i].trim().toLowerCase() == needle) return i;
  }
  return -1;
}

/// 正确项在 [ConfusableQuiz.options] 中的下标；无法确定返回 -1。
int confusableCorrectIndex(ConfusableQuiz quiz) {
  final indexed = _confOptionIndex(quiz.answer, quiz.options.length);
  if (indexed >= 0) return indexed;
  return _confOptionTextIndex(quiz.options, quiz.answer);
}

/// 判定小组作答；[selection] 可为下标（int / '0' / 'A'）或选项文本。
bool judgeConfusableQuiz(ConfusableQuiz quiz, Object? selection) {
  final correct = confusableCorrectIndex(quiz);
  if (correct < 0) return false;
  final byIndex = _confOptionIndex(selection, quiz.options.length);
  if (byIndex >= 0) return byIndex == correct;
  if (selection is String &&
      _confOptionTextIndex(quiz.options, selection) == correct) {
    return true;
  }
  return false;
}
