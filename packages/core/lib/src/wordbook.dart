import 'dart:convert';

import 'domain/atlas.dart';

/// 标准 CEFR 等级顺序（与公开词库一致）。
const List<String> _cefrLevels = <String>['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];

/// 本地私有词库中的一条词。
///
/// 字段均为宽松解析结果，缺失时使用安全默认值；`id` 缺失会按序号生成。
class WordbookWord {
  const WordbookWord({
    required this.id,
    required this.w,
    this.zh = '',
    this.ipa = '',
    this.cefr = 'B1',
    this.topic = 'local',
    this.senses = const <Sense>[],
    this.ex = const <Example>[],
    this.img,
  });

  final String id;
  final String w;
  final String zh;
  final String ipa;

  /// 已规范到 [A1..C2]，非法值兜底 `B1`。
  final String cefr;

  /// 话题 key，缺省 `local`。
  final String topic;

  final List<Sense> senses;
  final List<Example> ex;

  /// 插画地址；相对/绝对均可，空串视为没有图。
  final String? img;

  bool get hasImage => img != null && img!.trim().isNotEmpty;
}

/// 本地私有词库（`{"name": "...", "words": [...]}`）。
class AtlasWordbook {
  AtlasWordbook._(this.name, this.words, this.topics);

  final String name;
  final List<WordbookWord> words;

  /// `[key, 显示名]` 列表，按单词出现顺序生成。
  final List<List<String>> topics;

  /// 解析失败（非法 JSON / 缺 words / words 为空）返回 null，不抛异常。
  static AtlasWordbook? tryParse(String json) {
    try {
      final root = jsonDecode(json);
      if (root is! Map) return null;
      final rawWords = root['words'];
      if (rawWords is! List || rawWords.isEmpty) return null;

      final words = <WordbookWord>[];
      for (var i = 0; i < rawWords.length; i++) {
        final item = rawWords[i];
        if (item is! Map) continue;
        final word = _parseWord(item.cast<String, dynamic>(), i);
        if (word != null) words.add(word);
      }
      if (words.isEmpty) return null;

      final name = _text(root['name']);
      final topics = <List<String>>[];
      for (final word in words) {
        if (!topics.any((t) => t[0] == word.topic)) {
          topics.add(<String>[word.topic, word.topic]);
        }
      }
      return AtlasWordbook._(
        name.isEmpty ? '本地词库' : name,
        words,
        topics,
      );
    } catch (_) {
      return null;
    }
  }

  /// 词库元信息；`chunk` 由调用方决定（本地默认 100）。
  AtlasInfo toInfo({int chunk = 100}) => AtlasInfo(
        id: 'word-atlas-private',
        name: name,
        count: words.length,
        examples: words.fold<int>(0, (sum, w) => sum + w.ex.length),
        illustrated: words.where((w) => w.hasImage).length,
        voiced: 0,
        chunk: chunk,
        topics: topics,
        cefr: _cefrLevels,
      );

  /// 紧凑索引引用，`topic` 为 [topics] 下标。
  List<WordRef> toRefs() => <WordRef>[
        for (var i = 0; i < words.length; i++)
          WordRef(
            id: words[i].id,
            word: words[i].w,
            zh: words[i].zh,
            ipa: words[i].ipa,
            cefr: _cefrLevels.indexOf(words[i].cefr),
            topic: topics.indexWhere((t) => t[0] == words[i].topic),
            media: words[i].hasImage ? MediaFlag.img : 0,
            order: i,
          ),
      ];

  /// 按固定大小切分完整词条。
  List<WordEntry> chunk(int index, int size) {
    if (size <= 0) return const <WordEntry>[];
    final start = index * size;
    if (start < 0 || start >= words.length) return const <WordEntry>[];
    final end = start + size < words.length ? start + size : words.length;
    return <WordEntry>[
      for (var i = start; i < end; i++) _entry(words[i]),
    ];
  }

  WordEntry _entry(WordbookWord word) {
    final media = word.hasImage
        ? MediaUrls(img: _absoluteUrl(word.img))
        : null;
    return WordEntry(
      id: word.id,
      w: word.w,
      uk: '',
      us: '',
      senses: word.senses,
      ex: word.ex,
      cefr: word.cefr,
      topic: word.topic,
      m: word.hasImage ? MediaFlag.img : 0,
      media: media,
    );
  }

  static WordbookWord? _parseWord(Map<String, dynamic> json, int index) {
    final w = _text(json['w']).isNotEmpty ? _text(json['w']) : _text(json['word']);
    if (w.isEmpty) return null;
    final id = _text(json['id']);
    return WordbookWord(
      id: id.isEmpty ? 'local-${index + 1}' : id,
      w: w,
      zh: _text(json['zh']),
      ipa: _text(json['ipa']),
      cefr: _normalizeCefr(_text(json['cefr'])),
      topic: _text(json['topic']).isEmpty ? 'local' : _text(json['topic']),
      senses: _parseSenses(json['senses']),
      ex: _parseExamples(json['ex'] ?? json['examples']),
      img: _text(json['img']).isEmpty ? null : _text(json['img']),
    );
  }

  static String _normalizeCefr(String raw) {
    final value = raw.trim().toUpperCase();
    return _cefrLevels.contains(value) ? value : 'B1';
  }

  static List<Sense> _parseSenses(Object? raw) {
    if (raw is! List) return const <Sense>[];
    return <Sense>[
      for (final item in raw)
        if (item is Map)
          Sense(
            pos: _text(item['pos'] ?? item['p']),
            zh: _text(item['zh'] ?? item['z']),
            en: _text(item['en'] ?? item['e']),
          ),
    ];
  }

  static List<Example> _parseExamples(Object? raw) {
    if (raw is! List) return const <Example>[];
    return <Example>[
      for (final item in raw)
        if (item is String)
          Example(en: item, zh: '')
        else if (item is Map)
          Example(
            en: _text(item['en'] ?? item['e'] ?? item['sentence']),
            zh: _text(item['zh'] ?? item['z']),
          ),
    ];
  }

  static String _text(Object? value) => value == null ? '' : '$value'.trim();

  static String? _absoluteUrl(String? url) {
    final value = url?.trim();
    if (value == null || value.isEmpty) return null;
    final lower = value.toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://')
        ? value
        : null;
  }
}

/// 词库校验报告（[validateWordbook] 的返回值）。
class WordbookReport {
  const WordbookReport({
    required this.ok,
    this.words = 0,
    this.topics = 0,
    this.issues = const <String>[],
  });

  /// 结构合法且至少含 1 条有效词；重复项等提示不影响该值。
  final bool ok;

  /// 有效词条数（含单词字段的条目）。
  final int words;

  /// 去重后的话题数。
  final int topics;

  /// 问题列表；warning 也计入，但不会把 [ok] 置为 false。
  final List<String> issues;
}

/// 单条问题展示上限与总条数上限。
const int _issueMaxLength = 40;
const int _issueMaxCount = 10;

/// 逐条校验词库 JSON，收集问题而不抛异常。
///
/// 顶层非 Map / 缺 `words` / `words` 非数组时给出唯一根因并直接返回；
/// 其余问题逐条收集（缺单词、重复 id / 重复单词），最多 10 条，
/// 超出部分合并为「另有 N 处问题」。
WordbookReport validateWordbook(String json) {
  Object? root;
  try {
    root = jsonDecode(json);
  } catch (_) {
    return const WordbookReport(ok: false, issues: <String>['不是合法的 JSON']);
  }
  if (root is! Map) {
    return const WordbookReport(ok: false, issues: <String>['顶层不是 JSON 对象']);
  }
  final rawWords = root['words'];
  if (rawWords == null) {
    return const WordbookReport(ok: false, issues: <String>['缺少 words 数组']);
  }
  if (rawWords is! List) {
    return const WordbookReport(ok: false, issues: <String>['words 不是数组']);
  }
  if (rawWords.isEmpty) {
    return const WordbookReport(ok: false, issues: <String>['words 数组为空']);
  }

  final issues = <String>[];
  final seenIds = <String>{};
  final seenWords = <String>{};
  final topics = <String>{};
  var valid = 0;

  for (var i = 0; i < rawWords.length; i++) {
    final no = i + 1;
    final item = rawWords[i];
    if (item is! Map) {
      issues.add('第 $no 条不是对象');
      continue;
    }
    final w = _textOf(item['w']).isNotEmpty
        ? _textOf(item['w'])
        : _textOf(item['word']);
    if (w.isEmpty) {
      issues.add('第 $no 条缺少单词');
      continue;
    }
    valid++;
    final id = _textOf(item['id']);
    if (id.isNotEmpty) {
      if (!seenIds.add(id)) issues.add('第 $no 条 id 重复：$id');
    }
    if (!seenWords.add(w.toLowerCase())) {
      issues.add('第 $no 条单词重复：$w');
    }
    final topic = _textOf(item['topic']);
    topics.add(topic.isEmpty ? 'local' : topic);
  }

  return WordbookReport(
    ok: valid > 0,
    words: valid,
    topics: topics.length,
    issues: _trimIssues(issues),
  );
}

/// 可直接导入的词库模板；3 条示例中第 2 条故意缺 `id` 展示自动生成。
String wordbookTemplate() => const JsonEncoder.withIndent('  ').convert(
      <String, dynamic>{
        'name': '我的词库',
        'words': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'tpl-1',
            'w': 'serendipity',
            'zh': '意外发现美好事物的运气',
            'ipa': '/ˌserənˈdɪpəti/',
            'cefr': 'C1',
            'topic': 'life',
          },
          <String, dynamic>{
            'w': 'resilient',
            'zh': '有韧性的',
            'ipa': '/rɪˈzɪliənt/',
            'cefr': 'B2',
            'topic': 'character',
          },
          <String, dynamic>{
            'id': 'tpl-3',
            'w': 'orbit',
            'zh': '轨道',
            'ipa': '/ˈɔːbɪt/',
            'cefr': 'B1',
            'topic': 'space',
          },
        ],
      },
    );

/// 截断过长问题；总条数超过上限时保留前 9 条并合并其余。
List<String> _trimIssues(List<String> issues) {
  if (issues.length <= _issueMaxCount) {
    return <String>[for (final issue in issues) _clip(issue)];
  }
  final shown = <String>[
    for (final issue in issues.take(_issueMaxCount - 1)) _clip(issue),
  ];
  shown.add('另有 ${issues.length - (_issueMaxCount - 1)} 处问题');
  return shown;
}

String _clip(String issue) => issue.length <= _issueMaxLength
    ? issue
    : '${issue.substring(0, _issueMaxLength - 1)}…';

String _textOf(Object? value) => value == null ? '' : '$value'.trim();
