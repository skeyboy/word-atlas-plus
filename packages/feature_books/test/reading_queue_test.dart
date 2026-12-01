import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_books/src/reader_audio.dart';
import 'package:word_atlas_feature_books/src/vocab.dart';

Paragraph _para(
  String id, {
  String audio = 'a-en.mp3',
  String audioZh = 'a-zh.mp3',
  String en = '',
  String zh = '',
  List<SentenceSpan>? sents,
  List<SentenceSpan>? zhSents,
  List<WordToken> words = const <WordToken>[],
}) {
  return Paragraph(
    id: id,
    kind: ParagraphKind.p,
    en: en,
    zh: zh,
    sents: sents ?? const <SentenceSpan>[],
    audio: audio,
    audioZh: audioZh,
    zhSents: zhSents,
    words: words,
  );
}

void main() {
  test('buildReadingQueue：按语言展开句级队列，无音频段落跳过', () {
    final chapter = Chapter(
      book: 'the-little-prince',
      n: 1,
      label: 'I',
      labelZh: '第一章',
      paras: [
        _para('p1', audio: '', en: 'Hello world.', zh: '你好。'),
        _para(
          'p2',
          en: 'Once upon a time. It was fine.',
          zh: '很久以前。很好。',
          sents: const [
            SentenceSpan(a: 0, b: 18, t0: 0.2, t1: 2.0),
            SentenceSpan(a: 19, b: 31, t0: 2.1, t1: 4.0),
          ],
          zhSents: const [
            SentenceSpan(a: 0, b: 4, t0: 0.0, t1: 1.5),
            SentenceSpan(a: 5, b: 8, t0: 1.6, t1: 3.0),
          ],
        ),
        _para(
          'p3',
          audioZh: '',
          en: 'No zh audio here.',
          zh: '这里没有中文音频。',
          sents: const [SentenceSpan(a: 0, b: 17, t0: 0.0, t1: 2.0)],
          zhSents: const [SentenceSpan(a: 0, b: 8, t0: 0.0, t1: 2.0)],
        ),
      ],
    );

    String? urlOf(String pid, {bool zh = false}) {
      // p1 无英文音频、p3 无中文音频，模拟数据源返回 null。
      if (zh) return pid == 'p3' ? null : 'url-$pid-zh';
      return pid == 'p1' ? null : 'url-$pid-en';
    }

    final en = buildReadingQueue(chapter, 'en', urlOf);
    expect(en, hasLength(3));
    expect(en[0].pid, 'p2');
    expect(en[0].text, 'Once upon a time. ');
    expect(en[0].t0, 0.2);
    expect(en[2].pid, 'p3');
    expect(en.every((s) => !s.isZh), isTrue);

    final zh = buildReadingQueue(chapter, 'zh', urlOf);
    expect(zh, hasLength(2));
    expect(zh.every((s) => s.isZh), isTrue);
    expect(zh[0].text, '很久以前');
    expect(zh[1].text, '很好。');
  });

  test('buildChapterVocab：去重、level 降序、同 level 保序、上限 24', () {
    WordToken w(String word, int level) =>
        WordToken(start: 0, end: word.length, word: word, level: level);
    final paras = <Paragraph>[
      _para('p1', words: [
        w('apple', 2),
        w('Apple', 3), // 同小写不同大小写 → 去重
        w('basic', 1),
        w('serene', 3),
      ]),
      _para('p2', words: [
        w('apple', 2), // 重复 → 去重
        w('melancholy', 2),
      ]),
    ];

    final vocab = buildChapterVocab(paras, maxCount: 24);
    expect(vocab.map((t) => t.word).toList(), ['serene', 'apple', 'melancholy']);

    // 上限：25 个 level 3 词只取 24 个，且按首次出现保序。
    final many = List<Paragraph>.generate(
      2,
      (p) => _para(
        'p$p',
        words: List<WordToken>.generate(
          13,
          (i) => w('w${p * 13 + i}', 3),
        ),
      ),
    );
    final capped = buildChapterVocab(many, maxCount: 24);
    expect(capped, hasLength(24));
    expect(capped.first.word, 'w0');
    expect(capped.last.word, 'w23');
  });
}
