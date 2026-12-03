import 'package:word_atlas_core/core.dart';

/// 线上 `atlas/extras/paraphrase.json` 的扁平条目 → 按词分组的关卡。
///
/// 只做纯数据转换。线上数据是未授权私有内容，不落盘、不进测试 fixture。
class ParaphraseDto {
  ParaphraseDto.fromJson(Map<String, dynamic> json) {
    final version = json['v'];
    final items = json['items'];
    if (!(version == 1 || version == '1') || items is! List) {
      throw const FormatException('同义替换数据暂不可用');
    }
    final byWord = <String, List<ParaphraseQuestion>>{};
    final order = <String>[];
    for (final raw in items) {
      if (raw is! Map<String, dynamic>) continue;
      final question = _question(raw);
      if (question == null || question.word.isEmpty) continue;
      final group =
          byWord.putIfAbsent(question.word, () => <ParaphraseQuestion>[]);
      group.add(question);
      if (byWord[question.word]!.length == 1) order.add(question.word);
    }
    levels = [
      for (final word in order)
        ParaphraseLevel(
          word: word,
          questions: List<ParaphraseQuestion>.unmodifiable(byWord[word]!),
          cefr: byWord[word]!.first.cefr,
        ),
    ];
  }

  late final List<ParaphraseLevel> levels;

  List<ParaphraseLevel> toDomain() => levels;

  static String _str(Object? v) => v == null ? '' : v.toString();

  static List<String> _strings(Object? v) => v is List
      ? [for (final e in v) if (e != null) _str(e)]
      : <String>[];

  static ParaphraseQuestion? _question(Map<String, dynamic> m) {
    final word = _str(m['w']);
    final source = _str(m['src']);
    final key = _str(m['key']);
    if (word.isEmpty || source.isEmpty || key.isEmpty) return null;
    return ParaphraseQuestion(
      word: word,
      source: source,
      key: key,
      paraphrase: _str(m['para']),
      answer: _str(m['ans']),
      options: _strings(m['opts']),
      note: _str(m['note']),
      cefr: _str(m['cefr']),
    );
  }
}
