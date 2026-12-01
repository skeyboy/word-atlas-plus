import 'dart:convert';

import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';

Map<String, dynamic> _word(
  String w, {
  String? id,
  String zh = '',
  String cefr = 'B1',
  String topic = '',
  List<Map<String, dynamic>> senses = const [],
  List<Object> ex = const [],
  String? img,
}) =>
    <String, dynamic>{
      if (id != null) 'id': id,
      'w': w,
      'zh': zh,
      'cefr': cefr,
      if (topic.isNotEmpty) 'topic': topic,
      'senses': senses,
      'ex': ex,
      if (img != null) 'img': img,
    };

String _book(List<Map<String, dynamic>> words, {String name = '测试词库'}) =>
    jsonEncode(<String, dynamic>{'name': name, 'words': words});

void main() {
  group('AtlasWordbook.tryParse', () {
    test('解析合法词库并统计元信息', () {
      final book = AtlasWordbook.tryParse(_book([
        _word('apple',
            zh: '苹果',
            senses: [
              {'pos': 'n.', 'zh': '苹果', 'en': 'a fruit'},
            ],
            ex: [
              {'en': 'I ate an apple.', 'zh': '我吃了一个苹果。'},
            ]),
        _word('run', zh: '跑'),
      ]))!;

      expect(book.name, '测试词库');
      expect(book.words, hasLength(2));
      expect(book.words.first.senses.single.pos, 'n.');
      expect(book.words.first.ex.single.en, 'I ate an apple.');

      final info = book.toInfo(chunk: 100);
      expect(info.count, 2);
      expect(info.examples, 1);
      expect(info.illustrated, 0);
      expect(info.voiced, 0);
      expect(info.chunk, 100);
      expect(info.cefr, ['A1', 'A2', 'B1', 'B2', 'C1', 'C2']);
    });

    test('缺 id 时按序号生成 local-N', () {
      final book = AtlasWordbook.tryParse(_book([
        _word('one'),
        _word('two', id: 'custom'),
        _word('three'),
      ]))!;

      expect(book.words.map((w) => w.id),
          ['local-1', 'custom', 'local-3']);
    });

    test('cefr 非法或缺失时兜底 B1，小写规范为大写', () {
      final book = AtlasWordbook.tryParse(_book([
        _word('a', cefr: 'z9'),
        _word('b', cefr: 'b2'),
        _word('c', cefr: ''),
      ]))!;

      expect(book.words.map((w) => w.cefr), ['B1', 'B2', 'B1']);
      // WordRef.cefr 为等级下标：B1 -> 2，B2 -> 3。
      expect(book.toRefs().map((r) => r.cefr), [2, 3, 2]);
    });

    test('words 为空数组返回 null', () {
      expect(AtlasWordbook.tryParse(_book(const [])), isNull);
      expect(AtlasWordbook.tryParse('{"name": "x", "words": []}'), isNull);
    });

    test('非法 JSON 或缺少 words 返回 null', () {
      expect(AtlasWordbook.tryParse('not-json'), isNull);
      expect(AtlasWordbook.tryParse('[]'), isNull);
      expect(AtlasWordbook.tryParse('{"name": "x"}'), isNull);
      expect(
        AtlasWordbook.tryParse('{"name": "x", "words": "oops"}'),
        isNull,
      );
    });

    test('有绝对图片地址时标记 media 并写入 WordEntry.media.img', () {
      const url = 'https://cdn.example.com/a.webp';
      final book = AtlasWordbook.tryParse(_book([
        _word('apple', img: url),
        _word('pear', img: 'relative/pear.webp'),
        _word('plum'),
      ]))!;

      final refs = book.toRefs();
      expect(MediaFlag.has(refs[0].media, MediaFlag.img), isTrue);
      expect(MediaFlag.has(refs[1].media, MediaFlag.img), isTrue);
      expect(MediaFlag.has(refs[2].media, MediaFlag.img), isFalse);

      final entries = book.chunk(0, 100);
      expect(entries[0].media?.img, url);
      expect(entries[1].media?.img, isNull);
      expect(entries[2].media, isNull);
      expect(entries.map((e) => e.m),
          [MediaFlag.img, MediaFlag.img, 0]);
      expect(book.toInfo().illustrated, 2);
    });

    test('topics 按出现顺序生成，WordRef.topic 为下标', () {
      final book = AtlasWordbook.tryParse(_book([
        _word('apple', topic: 'food'),
        _word('banana', topic: 'food'),
        _word('run', topic: 'sport'),
        _word('jump'),
      ]))!;

      expect(book.topics, [
        ['food', 'food'],
        ['sport', 'sport'],
        ['local', 'local'],
      ]);
      expect(book.toRefs().map((r) => r.topic), [0, 0, 1, 2]);
      expect(book.chunk(0, 100).map((e) => e.topic),
          ['food', 'food', 'sport', 'local']);
    });

    test('chunk 按固定大小切分，越界返回空列表', () {
      final book = AtlasWordbook.tryParse(_book([
        for (var i = 0; i < 5; i++) _word('w$i'),
      ]))!;

      expect(book.chunk(0, 2).map((e) => e.id),
          ['local-1', 'local-2']);
      expect(book.chunk(1, 2).map((e) => e.id),
          ['local-3', 'local-4']);
      expect(book.chunk(2, 2).map((e) => e.id), ['local-5']);
      expect(book.chunk(3, 2), isEmpty);
    });

    test('缺 word 字段的条目被跳过，全部无效时返回 null', () {
      final book = AtlasWordbook.tryParse(jsonEncode({
        'words': [
          {'zh': '没有单词'},
          {'word': 'hello'},
        ],
      }));
      expect(book, isNotNull);
      expect(book!.words.single.w, 'hello');

      expect(
        AtlasWordbook.tryParse(jsonEncode({
          'words': [
            {'zh': '只有释义'},
          ],
        })),
        isNull,
      );
    });
  });
}
