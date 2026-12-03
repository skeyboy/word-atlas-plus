import 'package:word_atlas_core/core.dart';

/// 线上 `atlas/extras/confusables.json` → core 领域模型。
///
/// quiz 字段名在不同批次可能微调，这里按常见别名逐一探测；无法识别的字段
/// 仍保留在 [ConfusableQuiz.raw] 中供上层读取。不缓存、不落盘线上原文。
class ConfusablesDto {
  ConfusablesDto.fromJson(Map<String, dynamic> json) {
    final version = json['v'];
    final raw = json['groups'];
    if (!(version == 1 || version == '1') || raw is! List) {
      throw const FormatException('易混词数据暂不可用');
    }
    groups = [
      for (final item in raw)
        if (item is Map<String, dynamic>) _group(item),
    ];
  }

  late final List<ConfusableGroup> groups;

  List<ConfusableGroup> toDomain() => groups;

  static String _str(Object? v) {
    if (v == null) return '';
    if (v is Map) {
      for (final key in <String>['w', 'text', 'word', 'en', 'ans', 'value']) {
        final inner = v[key];
        if (inner != null && inner is! Map && inner is! List) {
          return inner.toString();
        }
      }
    }
    return v.toString();
  }

  static List<String> _strings(Object? v) {
    if (v is! List) return <String>[];
    return [for (final e in v) if (e != null) _str(e)];
  }

  static Map<String, dynamic> _obj(Object? v) =>
      v is Map<String, dynamic> ? v : <String, dynamic>{};

  static String _first(Map<String, dynamic> m, List<String> keys) {
    for (final key in keys) {
      final value = _str(m[key]);
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  static List<String> _firstList(Map<String, dynamic> m, List<String> keys) {
    for (final key in keys) {
      final values = _strings(m[key]);
      if (values.isNotEmpty) return values;
    }
    return <String>[];
  }

  static ConfusableGroup _group(Map<String, dynamic> m) {
    final words = [
      for (final item in _rawList(m['words']))
        ConfusableWord(
          word: _str(item['w']),
          pos: _str(item['pos']),
          zh: _str(item['zh']),
          id: _str(item['id']),
          cefr: _str(item['cefr']),
        ),
    ].where((w) => w.word.isNotEmpty).toList();
    final cefr = _str(m['cefr']);
    final derivedCefr = cefr.isNotEmpty
        ? cefr
        : words.firstWhere(
            (w) => w.cefr.isNotEmpty,
            orElse: () => const ConfusableWord(word: ''),
          ).cefr;
    return ConfusableGroup(
      id: _str(m['id']),
      words: words,
      core: _str(m['core']),
      points: _strings(m['points']),
      examples: [
        for (final item in _rawList(m['ex']))
          ConfusableExample(en: _str(item['en']), zh: _str(item['zh'])),
      ],
      quizzes: [
        for (final item in _rawList(m['quiz']))
          ConfusableQuiz(
            prompt: _first(item, const <String>[
              'q',
              's',
              'prompt',
              'stem',
              'text',
              'w',
              'en',
            ]),
            options: _firstList(item, const <String>[
              'opts',
              'options',
              'o',
              'choices',
              'list',
            ]),
            answer: _first(item, const <String>[
              'ans',
              'a',
              'answer',
              'key',
              'correct',
            ]),
            explanation: _first(item, const <String>[
              'why',
              'note',
              'ex',
              'tip',
              'explanation',
            ]),
            raw: Map<String, dynamic>.from(item),
          ),
      ],
      cefr: derivedCefr,
    );
  }

  static List<Map<String, dynamic>> _rawList(Object? v) => v is List
      ? [for (final item in v) _obj(item)]
      : <Map<String, dynamic>>[];
}
