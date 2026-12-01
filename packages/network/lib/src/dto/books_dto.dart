import 'package:word_atlas_core/core.dart';

/// 线上 books JSON 到 core 领域模型的转换器。
///
/// 只做纯数据转换，不持有网络状态。必填字段缺失或非法时抛 [FormatException]，
/// 可选/时间轴字段非法时降级（置空或忽略），保证正文始终可读。
class BooksIndexDto {
  BooksIndexDto.fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1) {
      throw const FormatException('书目数据不完整，请稍后重试。');
    }
    final raw = json['books'];
    if (raw is! List || raw.isEmpty || raw.length > 500) {
      throw const FormatException('书目数据不完整，请稍后重试。');
    }
    books = [
      for (final item in raw) _book(item),
    ];
  }

  late final List<Book> books;

  BooksIndex toDomain() => BooksIndex(books: books, v: 1);

  static Book _book(Object? raw) {
    final m = _obj(raw);
    final chapters = [
      for (final item in _list(m['chapters'], const FormatException('书目数据不完整，请稍后重试。')))
        _chapterMeta(item),
    ];
    for (var i = 0; i < chapters.length; i++) {
      if (chapters[i].n != i + 1) {
        throw const FormatException('书目数据不完整，请稍后重试。');
      }
    }
    final star = m['coverStar'];
    return Book(
      id: _str(m['id']),
      title: _str(m['title']),
      titleZh: _str(m['titleZh']),
      author: _str(m['author']),
      authorZh: _str(m['authorZh']),
      year: _positive(m['year']),
      accent: _oneOf(_str(m['accent']), const {'uk', 'us'}),
      level: _str(m['level']),
      chapterCount: chapters.isEmpty ? _positive(m['chapterCount']) : chapters.length,
      cover: _asset(_str(m['cover'])),
      coverSmall: _asset(_str(m['coverSmall'])),
      chapters: chapters,
      firstLine: _str(m['firstLine']),
      firstLineZh: _str(m['firstLineZh']),
      blurbZh: m['blurbZh'] is String ? m['blurbZh'] as String : '',
      tone: _str(m['tone']),
      coverStar: star is List
          ? [
              for (final v in star)
                if (v is num) v.toDouble(),
            ]
          : null,
      sourceZh: m['sourceZh'] is String ? m['sourceZh'] as String : null,
      translationZh: m['translationZh'] is String ? m['translationZh'] as String : null,
      credit: m['credit'] is String ? m['credit'] as String : null,
      keyLine: m['keyLine'] is Map
          ? KeyLine(
              en: _str((m['keyLine'] as Map)['en']),
              zh: _str((m['keyLine'] as Map)['zh']),
            )
          : null,
    );
  }

  static ChapterMeta _chapterMeta(Object? raw) {
    final m = _obj(raw);
    final plate = m['plate'];
    return ChapterMeta(
      n: _positive(m['n']),
      label: _str(m['label']),
      labelZh: _str(m['labelZh']),
      titleZh: m['titleZh'] is String ? m['titleZh'] as String : null,
      words: _positive(m['words']),
      minutes: _positive(m['minutes']),
      audio: m['audio'] is bool ? m['audio'] as bool : false,
      audioZh: m['audioZh'] is bool ? m['audioZh'] as bool : null,
      plate: plate is String && plate.isNotEmpty ? _asset(plate) : null,
      ready: m['ready'] is bool ? m['ready'] as bool : true,
    );
  }

  static Map<String, dynamic> _obj(Object? raw) {
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('书目数据不完整，请稍后重试。');
    }
    return raw;
  }

  static List<Object?> _list(Object? raw, Object reason) {
    if (raw is! List) throw reason;
    return raw;
  }

  static String _str(Object? raw) {
    if (raw is! String || raw.isEmpty) {
      throw const FormatException('书目数据不完整，请稍后重试。');
    }
    return raw;
  }

  static int _positive(Object? raw) {
    if (raw is! int || raw <= 0) {
      throw const FormatException('书目数据不完整，请稍后重试。');
    }
    return raw;
  }

  static String _oneOf(String value, Set<String> allowed) {
    if (!allowed.contains(value)) {
      throw const FormatException('书目数据不完整，请稍后重试。');
    }
    return value;
  }

  static String _asset(String path) {
    if (!RegExp(r'^books/[a-z0-9][a-z0-9/_-]*\.(webp|png|jpg|mp3|wav|ogg)$').hasMatch(path) ||
        path.contains('..')) {
      throw const FormatException('书目数据不完整，请稍后重试。');
    }
    return path;
  }
}

/// 章节 JSON → [Chapter]。章名/章号与请求不一致时抛异常。
class ChapterDto {
  ChapterDto.fromJson(Map<String, dynamic> json, this.expectedBook, this.expectedN) {
    final book = json['book'];
    final n = json['n'];
    if (book != expectedBook || n != expectedN) {
      throw const FormatException('章节数据不完整，请稍后重试。');
    }
    final raw = json['paras'];
    if (raw is! List || raw.length > 5000) {
      throw const FormatException('章节数据不完整，请稍后重试。');
    }
    final seen = <String>{};
    final paras = <Paragraph>[];
    for (final item in raw) {
      final para = _para(item);
      if (!seen.add(para.id)) {
        throw const FormatException('章节数据不完整，请稍后重试。');
      }
      paras.add(para);
    }
    chapter = Chapter(
      book: book as String,
      n: n as int,
      label: _str(json['label']),
      labelZh: _str(json['labelZh']),
      title: json['title'] is String ? json['title'] as String : null,
      titleZh: json['titleZh'] is String ? json['titleZh'] as String : null,
      paras: paras,
    );
  }

  final String expectedBook;
  final int expectedN;
  late final Chapter chapter;

  Chapter toDomain() => chapter;

  static Paragraph _para(Object? raw) {
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('章节数据不完整，请稍后重试。');
    }
    final id = raw['id'];
    if (id is! String || !RegExp(r'^p[1-9]\d{0,6}$').hasMatch(id)) {
      throw const FormatException('章节数据不完整，请稍后重试。');
    }
    final en = raw['en'];
    final zh = raw['zh'];
    if (en is! String || zh is! String) {
      throw const FormatException('章节数据不完整，请稍后重试。');
    }
    final kind = switch (raw['kind']) {
      'p' => ParagraphKind.p,
      'verse' => ParagraphKind.verse,
      'letter' => ParagraphKind.letter,
      'epigraph' => ParagraphKind.epigraph,
      'quote' => ParagraphKind.quote,
      _ => ParagraphKind.p,
    };
    final audio = raw['audio'];
    if (audio is! String || audio.isEmpty) {
      throw const FormatException('章节数据不完整，请稍后重试。');
    }
    return Paragraph(
      id: id,
      kind: kind,
      en: en,
      zh: zh,
      sents: _spans(raw['sents'], en.length),
      audio: audio,
      audioZh: raw['audioZh'] is String ? raw['audioZh'] as String : null,
      zhSents: raw['zhSents'] is List ? _spans(raw['zhSents'], zh.length) : null,
      words: _words(raw['words'], en.length),
      wt: _timings(raw['wt'], en.length),
      zwt: _timings(raw['zwt'], zh.length),
    );
  }

  static List<SentenceSpan> _spans(Object? raw, int length) {
    if (raw is! List) return const <SentenceSpan>[];
    final spans = <SentenceSpan>[];
    var cursor = 0;
    for (final item in raw) {
      if (item is! Map<String, dynamic>) return const <SentenceSpan>[];
      final a = item['a'];
      final b = item['b'];
      if (a is! int || b is! int || a != cursor || b <= a || b > length) {
        return const <SentenceSpan>[];
      }
      spans.add(
        SentenceSpan(
          a: a,
          b: b,
          t0: _number(item['t0']),
          t1: _number(item['t1']),
        ),
      );
      cursor = b;
    }
    if (spans.isNotEmpty && cursor != length) return const <SentenceSpan>[];
    return spans;
  }

  static List<WordToken> _words(Object? raw, int length) {
    if (raw is! List) return const <WordToken>[];
    final words = <WordToken>[];
    var lastEnd = 0;
    for (final item in raw) {
      if (item is! List || item.length != 4) continue;
      final a = item[0];
      final b = item[1];
      final word = item[2];
      final level = item[3];
      if (a is! int || b is! int || word is! String || word.isEmpty || level is! int) continue;
      if (a < lastEnd || b <= a || b > length || level < 0 || level > 3) continue;
      words.add(WordToken(start: a, end: b, word: word, level: level));
      lastEnd = b;
    }
    return words;
  }

  static List<WordTiming>? _timings(Object? raw, int length) {
    if (raw is! List || raw.isEmpty) return null;
    final result = <WordTiming>[];
    var last = -1.0;
    for (final item in raw) {
      if (item is! List || item.length != 4) return null;
      final a = item[0];
      final b = item[1];
      final t0 = _number(item[2]);
      final t1 = _number(item[3]);
      if (a is! int || b is! int || a < 0 || b <= a || b > length) return null;
      if (t0 == null || t1 == null || t1 <= t0 || t0 < last) return null;
      result.add(WordTiming(a: a, b: b, t0: t0, t1: t1));
      last = t1;
    }
    return result;
  }

  static double? _number(Object? raw) {
    if (raw is num) return raw.toDouble();
    return null;
  }

  static String _str(Object? raw) {
    if (raw is! String || raw.isEmpty) {
      throw const FormatException('章节数据不完整，请稍后重试。');
    }
    return raw;
  }
}
