import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_practice/src/practice_controller.dart';

TypingRound _round(int at) => TypingRound(
      at: at,
      mode: 'word',
      items: 5,
      wpm: 30,
      accuracy: 1,
    );

void main() {
  group('appendTypingRound', () {
    test('新成绩插到最前', () {
      final result = appendTypingRound([_round(1)], _round(2));
      expect(result.map((r) => r.at), [2, 1]);
    });

    test('最多保留最近 500 条，超出丢弃最旧记录', () {
      final history = List.generate(500, (i) => _round(i));
      final result = appendTypingRound(history, _round(999));
      expect(result, hasLength(kTypingHistoryLimit));
      expect(result.first.at, 999);
      expect(result.last.at, 498);
      // 最旧记录（at=499）被裁掉；新记录 999 与其余 499 条保留
      expect(result.map((r) => r.at), isNot(contains(499)));
      expect(result.map((r) => r.at), contains(0));
    });

    test('只写 typing：Progress 其它字段保持原值', () {
      final progress = Progress(
        cards: {'a': CardState(due: 0, seen: 1)},
        bookmarks: const ['b'],
        mistakes: const ['c'],
      );
      final next = progress.copyWith(
        typing: appendTypingRound(progress.typing, _round(1)),
      );
      expect(next.cards, progress.cards);
      expect(next.bookmarks, progress.bookmarks);
      expect(next.mistakes, progress.mistakes);
      expect(next.typing, hasLength(1));
    });
  });
}
