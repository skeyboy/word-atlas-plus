import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_practice/src/practice_selection.dart';

WordRef _ref(String id, {int cefr = 0, int order = 0, String word = 'w'}) =>
    WordRef(
      id: id,
      word: word.isEmpty ? '' : '$word$id',
      zh: '$id 释义',
      ipa: 'ipa',
      cefr: cefr,
      topic: 0,
      media: 0,
      order: order,
    );

CardState _card({int? last}) => CardState(due: 0, seen: 1, last: last);

Progress _progress({
  Map<String, CardState> cards = const {},
  List<String> mistakes = const [],
  List<String> bookmarks = const [],
}) =>
    Progress(cards: cards, mistakes: mistakes, bookmarks: bookmarks);

void main() {
  final refs = [
    _ref('a', cefr: 0, order: 0),
    _ref('b', cefr: 1, order: 1),
    _ref('c', cefr: 2, order: 2),
    _ref('d', cefr: 3, order: 3),
    _ref('empty', order: 9, word: ''),
  ];

  group('practicePoolIds', () {
    test('recent 按 last 降序，过滤未知 id 与空词条', () {
      final ids = practicePoolIds(
        refs: refs,
        progress: _progress(cards: {
          'a': _card(last: 100),
          'c': _card(last: 300),
          'ghost': _card(last: 999),
          'b': _card(last: 200),
          'empty': _card(last: 500),
        }),
        startLevel: 0,
        scope: PracticeScope.recent,
      );
      expect(ids, ['c', 'b', 'a']);
    });

    test('mistakes 保留错词本顺序并去重', () {
      final ids = practicePoolIds(
        refs: refs,
        progress: _progress(mistakes: ['d', 'b', 'd', 'ghost']),
        startLevel: 0,
        scope: PracticeScope.mistakes,
      );
      expect(ids, ['d', 'b']);
    });

    test('saved 取收藏（bookmarks）', () {
      final ids = practicePoolIds(
        refs: refs,
        progress: _progress(bookmarks: ['c', 'a']),
        startLevel: 0,
        scope: PracticeScope.saved,
      );
      expect(ids, ['c', 'a']);
    });

    test('path 按 cefr >= startLevel 且 order 升序取词', () {
      final ids = practicePoolIds(
        refs: refs,
        progress: _progress(),
        startLevel: 2,
        scope: PracticeScope.path,
      );
      expect(ids, ['c', 'd']);
    });

    test('path 上限 400 个词', () {
      final many = List.generate(405, (i) => _ref('w$i', order: i));
      final ids = practicePoolIds(
        refs: many,
        progress: _progress(),
        startLevel: 0,
        scope: PracticeScope.path,
      );
      expect(ids, hasLength(kPracticePathLimit));
      expect(ids.first, 'w0');
      expect(ids.last, 'w399');
    });

    test('空词库返回空池', () {
      expect(
        practicePoolIds(
          refs: const [],
          progress: _progress(),
          startLevel: 0,
          scope: PracticeScope.path,
        ),
        isEmpty,
      );
    });
  });

  group('defaultPracticeScope', () {
    test('有学习记录 → recent；无记录 → path', () {
      expect(defaultPracticeScope(_progress()), PracticeScope.path);
      expect(
        defaultPracticeScope(_progress(cards: {'a': _card()})),
        PracticeScope.recent,
      );
    });
  });

  group('pickPracticeIds', () {
    test('同种子结果确定，取前 count 个且不越界', () {
      final pool = List.generate(20, (i) => 'w$i');
      final a = pickPracticeIds(pool, 42, 5);
      final b = pickPracticeIds(pool, 42, 5);
      expect(a, b);
      expect(a, hasLength(5));
      expect(a.toSet(), hasLength(5));
      expect(pickPracticeIds(pool, 42, 100), hasLength(20));
      expect(pickPracticeIds(const [], 42, 5), isEmpty);
      expect(pickPracticeIds(pool, 42, 0), isEmpty);
    });
  });
}
