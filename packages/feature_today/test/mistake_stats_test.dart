import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_today/src/mistake_stats.dart';

CardState _card(int due) => CardState(due: due, seen: 1);

void main() {
  group('accuracyPercent', () {
    test('无作答为 0，按四舍五入取整数百分比', () {
      expect(accuracyPercent(0, 0), 0);
      expect(accuracyPercent(3, 4), 75);
      expect(accuracyPercent(2, 3), 67);
      expect(accuracyPercent(5, 5), 100);
    });

    test('异常数据 clamp 到 0–100', () {
      expect(accuracyPercent(12, 10), 100);
      expect(accuracyPercent(-1, 10), 0);
    });
  });

  group('mistakeRetryIds', () {
    test('按最近答错优先、去重、过滤陈旧 id', () {
      final progress = Progress(
        cards: {'a': _card(1), 'b': _card(2), 'c': _card(3)},
        mistakes: ['c', 'b', 'a', 'c', 'gone'],
      );
      expect(mistakeRetryIds(progress), ['c', 'b', 'a']);
    });

    test('最多取 kMistakeRetryLimit 个，可自定义上限', () {
      final cards = {for (var i = 0; i < 10; i++) '$i': _card(i)};
      final progress = Progress(
        cards: cards,
        mistakes: [for (var i = 0; i < 10; i++) '$i'],
      );
      expect(mistakeRetryIds(progress, limit: 3), ['0', '1', '2']);
      expect(kMistakeRetryLimit, 120);
    });
  });

  group('MistakeStats.of', () {
    final now = DateTime(2026, 12, 1, 10);

    test('今日与累计口径均取 DayStat 的 r/c，错词数为 r-c', () {
      final stats = MistakeStats.of(
        Progress(
          cards: {'a': _card(1), 'b': _card(2), 'c': _card(3)},
          days: {
            '2026-12-01': const DayStat(n: 2, r: 10, c: 7, t: 30),
            '2026-11-30': const DayStat(r: 10, c: 4, t: 20),
          },
          mistakes: ['c', 'a'],
        ),
        now: now,
      );
      expect(stats.todayAnswers, 10);
      expect(stats.todayCorrect, 7);
      expect(stats.todayWrong, 3);
      expect(stats.todayAccuracy, 70);
      expect(stats.totalAnswers, 20);
      expect(stats.totalCorrect, 11);
      expect(stats.totalWrong, 9);
      expect(stats.totalAccuracy, 55);
      expect(stats.retryIds, ['c', 'a']);
      expect(stats.mistakeBookCount, 2);
      expect(stats.canRetry, isTrue);
    });

    test('无记录时全为 0 且不可重练', () {
      final stats = MistakeStats.of(const Progress(), now: now);
      expect(stats.todayWrong, 0);
      expect(stats.todayAccuracy, 0);
      expect(stats.totalWrong, 0);
      expect(stats.totalAccuracy, 0);
      expect(stats.mistakeBookCount, 0);
      expect(stats.canRetry, isFalse);
    });

    test('错词本只计仍存在于 cards 的词', () {
      final stats = MistakeStats.of(
        Progress(cards: {'a': _card(1)}, mistakes: ['a', 'stale']),
        now: now,
      );
      expect(stats.mistakeBookCount, 1);
      expect(stats.retryIds, ['a']);
    });
  });

  group('mistakeRetrySession', () {
    test('ids 逗号连接，意图为只复习且不追加新词', () {
      final retry = mistakeRetrySession(['c', 'a']);
      expect(retry.ids, 'c,a');
      expect(retry.intent.reviewOnly, isTrue);
      expect(retry.intent.extraNew, 0);
      expect(retry.intent.overrideDailyNew, isNull);
      expect(retry.intent.isNone, isFalse);
    });

    test('错词重练为 practice 语义：不计入复习进度', () {
      final retry = mistakeRetrySession(['c', 'a']);
      expect(retry.intent.progressExempt, isTrue);
    });

    test('空词表不产生有效 ids', () {
      expect(mistakeRetrySession(const []).ids, isEmpty);
    });
  });
}
