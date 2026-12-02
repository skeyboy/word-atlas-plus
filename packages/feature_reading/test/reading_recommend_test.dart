import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_reading/src/reading_recommend.dart';

ReadingMeta meta(String id, {int cefr = 2, List<String> ids = const ['a']}) =>
    ReadingMeta(
      id: id,
      title: id,
      titleZh: id,
      topic: 'daily',
      cefr: cefr,
      ids: ids,
    );

DrillRecord drill(int n, int last) => DrillRecord(n: n, c: n, last: last);

void main() {
  const order = <String, int>{'a': 10, 'b': 20, 'c': 30};

  group('筛选与分页', () {
    test('CEFR 为 null 返回全部，否则仅保留对应难度', () {
      final items = [meta('r1', cefr: 1), meta('r2', cefr: 3)];
      expect(filterReadings(items, null).map((e) => e.id), ['r1', 'r2']);
      expect(filterReadings(items, 3).map((e) => e.id), ['r2']);
    });

    test('不足一页原样返回；超过时按可见数量截取', () {
      final items = List.generate(30, (i) => meta('r$i'));
      expect(visibleReadings(items.take(6), 6), hasLength(6));
      expect(visibleReadings(items, 12).length, 12);
      expect(visibleReadings(items, 24).length, 24);
      expect(visibleReadings(items, 999).length, 30);
    });
  });

  group('排序与推荐', () {
    test('已学词多的优先，其次未练习优先', () {
      final items = [
        meta('low', ids: const ['a']),
        meta('high', ids: const ['a', 'b', 'c']),
      ];
      final ranked = rankReadings(
        items,
        const {'a', 'b', 'c'},
        {readingDrillKey('high'): drill(1, 100)},
        (id) => order[id] ?? -1,
      );
      expect(ranked.map((e) => e.id), ['high', 'low']);
    });

    test('相同已学数时，词序更小者优先', () {
      final items = [meta('late', ids: const ['c']), meta('early', ids: const ['a'])];
      final ranked = rankReadings(items, const {'a', 'c'}, const {}, (id) => order[id] ?? -1);
      expect(ranked.map((e) => e.id), ['early', 'late']);
    });

    test('pickNext 排除当前文章、优先未练习', () {
      final items = [meta('cur'), meta('done'), meta('fresh')];
      final reads = {readingDrillKey('done'): drill(1, 100)};
      final next = pickNextReading(
        items,
        currentId: 'cur',
        learned: const {'a'},
        reads: reads,
        order: (id) => order[id] ?? -1,
      );
      expect(next?.id, 'fresh');
    });

    test('全部练习过时按最久未练优先', () {
      final items = [meta('old'), meta('new')];
      final reads = {
        readingDrillKey('old'): drill(2, 100),
        readingDrillKey('new'): drill(1, 200),
      };
      final next = pickNextReading(
        items,
        currentId: null,
        learned: const {'a'},
        reads: reads,
        order: (id) => order[id] ?? -1,
      );
      expect(next?.id, 'old');
    });

    test('只有当前文章时返回 null', () {
      expect(
        pickNextReading(
          [meta('only')],
          currentId: 'only',
          learned: const {},
          reads: const {},
          order: (id) => -1,
        ),
        isNull,
      );
    });

    test('drills 键与已练习状态使用 read: 前缀', () {
      expect(readingDrillKey('r1'), 'read:r1');
      final reads = {readingDrillKey('r1'): drill(1, 10)};
      expect(isReadingPracticed(reads, 'r1'), isTrue);
      expect(isReadingPracticed(reads, 'r2'), isFalse);
      expect(practicedReadingCount([meta('r1'), meta('r2')], reads), 1);
    });
  });

  group('题目与字号', () {
    test('无效题被过滤', () {
      final quizzes = [
        ReadingQuiz(statement: 'Valid?', answer: QuizAnswer.t, why: 'Because.'),
        ReadingQuiz(statement: ' ', answer: QuizAnswer.f, why: 'Because.'),
        ReadingQuiz(statement: 'No why', answer: QuizAnswer.ng, why: '  '),
      ];
      expect(validQuizzes(quizzes), hasLength(1));
    });

    test('五档字号倍率与线上一致', () {
      expect(readingFontScales, [0.9, 1.0, 1.1, 1.22, 1.36]);
    });
  });
}
