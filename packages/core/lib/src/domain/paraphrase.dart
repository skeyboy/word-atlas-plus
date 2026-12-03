import 'package:freezed_annotation/freezed_annotation.dart';

part 'paraphrase.freezed.dart';
part 'paraphrase.g.dart';

/// 线上字段常见为短键且类型不总一致（cefr 可能是数字或 'B2'），
/// 这里统一收敛为字符串，避免领域层被原始数据形状牵着走。
String _paraText(Object? v) => v == null ? '' : v.toString();

List<String> _paraTexts(Object? v) => v is List
    ? [for (final e in v) if (e != null) e.toString()]
    : <String>[];

/// 同义替换单选题。
///
/// 线上条目形如 `{w, src, key, para, ans, opts:[3], note, cefr}`：
/// - [source]/[key]：原句与被替换的表达；
/// - [answer]/[options]：正确项与干扰项（[answer] 也可能是 [options] 的下标，
///   此时用 [paraphraseOptions] / [paraphraseCorrectIndex] 统一解析）；
/// - [paraphrase]/[note]：改写句与讲解，作答后展示。
@freezed
abstract class ParaphraseQuestion with _$ParaphraseQuestion {
  const factory ParaphraseQuestion({
    @JsonKey(name: 'w', fromJson: _paraText) required String word,
    @JsonKey(name: 'src', fromJson: _paraText) required String source,
    @JsonKey(name: 'key', fromJson: _paraText) required String key,
    @JsonKey(name: 'para', fromJson: _paraText) required String paraphrase,
    @JsonKey(name: 'ans', fromJson: _paraText) required String answer,
    @JsonKey(name: 'opts', fromJson: _paraTexts)
    @Default(<String>[])
    List<String> options,
    @JsonKey(fromJson: _paraText) @Default('') String note,
    @JsonKey(fromJson: _paraText) @Default('') String cefr,
  }) = _ParaphraseQuestion;

  factory ParaphraseQuestion.fromJson(Map<String, dynamic> json) =>
      _$ParaphraseQuestionFromJson(json);
}

/// 同一目标词的一关（线上共 400 关，每关 4 题）。
@freezed
abstract class ParaphraseLevel with _$ParaphraseLevel {
  const factory ParaphraseLevel({
    @JsonKey(name: 'w', fromJson: _paraText) required String word,
    required List<ParaphraseQuestion> questions,
    @JsonKey(fromJson: _paraText) @Default('') String cefr,
  }) = _ParaphraseLevel;

  factory ParaphraseLevel.fromJson(Map<String, dynamic> json) =>
      _$ParaphraseLevelFromJson(json);
}

/// 关卡星级：4 题全对 3 星，错 1 题 2 星，错 2 题及以上 1 星。
/// 无题或数据越界返回 0。
int paraphraseStars(int correct, int total) {
  if (total <= 0) return 0;
  final c = correct.clamp(0, total);
  final wrong = total - c;
  if (wrong == 0) return 3;
  if (wrong == 1) return 2;
  return 1;
}

/// 同义替换关卡 drill key：`para:<w>`，沿用 `DrillRecord{n,c,last}`。
String paraphraseDrillKey(String word) => 'para:$word';

/// '0'/'1'/'2' 或 'A'/'B'/'C' → 0 基下标；其余返回 -1。
int _optionIndex(Object? token, int length) {
  if (length <= 0) return -1;
  final s = token?.toString().trim().toLowerCase() ?? '';
  if (s.isEmpty) return -1;
  final n = int.tryParse(s);
  if (n != null) {
    if (n >= 0 && n < length) return n;
    // 个别数据用 1 基序号；仅在 0 基越界时兜底。
    if (n >= 1 && n <= length) return n - 1;
    return -1;
  }
  if (s.length == 1 && s.codeUnitAt(0) >= 97 && s.codeUnitAt(0) <= 122) {
    final i = s.codeUnitAt(0) - 97;
    return i < length ? i : -1;
  }
  return -1;
}

int _optionTextIndex(List<String> options, String text) {
  final needle = text.trim().toLowerCase();
  if (needle.isEmpty) return -1;
  for (var i = 0; i < options.length; i++) {
    if (options[i].trim().toLowerCase() == needle) return i;
  }
  return -1;
}

/// 题目选项：若 `ans` 是 `opts` 的下标则直接返回 `opts`，
/// 否则把正确项排在前面再拼接去重后的干扰项（通常 4 项）。
List<String> paraphraseOptions(ParaphraseQuestion question) {
  final options = List<String>.from(question.options);
  if (_optionIndex(question.answer, options.length) >= 0) {
    return List<String>.unmodifiable(options);
  }
  final answer = question.answer.trim();
  final merged = <String>[];
  if (answer.isNotEmpty) merged.add(answer);
  for (final option in options) {
    if (!merged.any((e) => e.trim().toLowerCase() == option.trim().toLowerCase())) {
      merged.add(option);
    }
  }
  return List<String>.unmodifiable(merged);
}

/// 正确项在 [paraphraseOptions] 中的下标；无法确定返回 -1。
int paraphraseCorrectIndex(ParaphraseQuestion question) {
  final options = paraphraseOptions(question);
  final indexed = _optionIndex(question.answer, options.length);
  if (indexed >= 0 && indexed < options.length) return indexed;
  return _optionTextIndex(options, question.answer);
}

/// 判定作答；[selection] 可为选项下标（int / 数字字符串 / 'A'..）或选项文本。
bool judgeParaphraseAnswer(ParaphraseQuestion question, Object? selection) {
  final correct = paraphraseCorrectIndex(question);
  if (correct < 0) return false;
  final options = paraphraseOptions(question);
  final byIndex = _optionIndex(selection, options.length);
  if (byIndex >= 0) return byIndex == correct;
  if (selection is String && _optionTextIndex(options, selection) == correct) {
    return true;
  }
  return false;
}
