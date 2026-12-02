import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';

DrillRecord drill(int n, int c, DateTime at) =>
    DrillRecord(n: n, c: c, last: at.millisecondsSinceEpoch);

void main() {
  // 固定基准日，避免测试受运行当天影响。
  final now = DateTime(2026, 3, 10, 12, 30);
  final nowMs = now.millisecondsSinceEpoch;
  final today = DateTime(2026, 3, 10);

  ReadingStats statsOf(Map<String, DrillRecord> drills) =>
      computeReadingStats(drills: drills, now: nowMs);

  group('阅读活跃度统计', () {
    test('空数据：所有指标为 0，分档 none', () {
      final s = statsOf(const {});
      expect(s.articlesPracticed, 0);
      expect(s.rounds, 0);
      expect(s.perfectRounds, 0);
      expect(s.perfectRate, 0);
      expect(s.activeDays7, 0);
      expect(s.streak, 0);
      expect(s.lastPracticeAt, 0);
      expect(s.level, ReadingActivityLevel.none);
    });

    test('忽略非 read: 前缀及空 id 的 key', () {
      final s = statsOf({
        'write:a': drill(3, 3, today),
        'card:x': drill(2, 2, today),
        'read:': drill(9, 9, today),
        'Read:a': drill(4, 4, today),
        'read:a': drill(1, 1, today),
      });
      expect(s.articlesPracticed, 1);
      expect(s.rounds, 1);
      expect(s.perfectRounds, 1);
    });

    test('忽略 n<=0 或 last<=0 的脏记录', () {
      final s = statsOf({
        'read:zero': drill(0, 0, today),
        'read:negative': drill(-2, 1, today),
        'read:noTime': drill(3, 3, DateTime.fromMillisecondsSinceEpoch(0)),
        'read:ok': drill(2, 1, today),
      });
      expect(s.articlesPracticed, 1);
      expect(s.rounds, 2);
      expect(s.perfectRounds, 1);
      expect(s.lastPracticeAt, today.millisecondsSinceEpoch);
    });

    test('单篇：轮数、全对数与分档 light', () {
      final s = statsOf({
        'read:a': drill(3, 2, DateTime(2026, 3, 10, 9)),
      });
      expect(s.articlesPracticed, 1);
      expect(s.rounds, 3);
      expect(s.perfectRounds, 2);
      expect(s.perfectRate, closeTo(2 / 3, 1e-12));
      expect(s.activeDays7, 1);
      expect(s.streak, 1);
      expect(s.level, ReadingActivityLevel.light);
    });

    test('多篇：累计轮数与全对率跨篇合并', () {
      final s = statsOf({
        'read:a': drill(2, 2, today),
        'read:b': drill(1, 1, today),
        'read:c': drill(2, 0, today),
      });
      expect(s.articlesPracticed, 3);
      expect(s.rounds, 5);
      expect(s.perfectRounds, 3);
      expect(s.perfectRate, closeTo(0.6, 1e-12));
      expect(s.level, ReadingActivityLevel.steady);
    });

    test('分档边界：6 篇进入 avid', () {
      final drills = {
        for (var i = 0; i < 6; i++) 'read:$i': drill(1, 1, today),
      };
      expect(statsOf(drills).level, ReadingActivityLevel.avid);
      expect(
        statsOf({
          for (var i = 0; i < 5; i++) 'read:$i': drill(1, 1, today),
        }).level,
        ReadingActivityLevel.steady,
      );
    });

    test('同一天多篇/多轮按本地日历日去重', () {
      final s = statsOf({
        'read:a': drill(2, 2, DateTime(2026, 3, 10, 8)),
        'read:b': drill(1, 1, DateTime(2026, 3, 10, 23, 59)),
      });
      expect(s.activeDays7, 1);
      expect(s.streak, 1);
    });

    test('最近 7 天窗口：today-6 计入，today-7 不计入', () {
      final s = statsOf({
        'read:edge': drill(1, 1, DateTime(2026, 3, 4, 9)),
        'read:old': drill(1, 1, DateTime(2026, 3, 3, 9)),
      });
      expect(s.activeDays7, 1);
      expect(s.rounds, 2);
      expect(s.streak, 0); // 6 天前有记录，但今天与昨天都没练。
    });

    test('连续活跃：跨月连续 3 天', () {
      final s = statsOf({
        'read:today': drill(1, 1, DateTime(2026, 3, 10, 9)),
        'read:yesterday': drill(1, 1, DateTime(2026, 3, 9, 9)),
        'read:month': drill(1, 1, DateTime(2026, 3, 8, 9)),
      });
      expect(s.streak, 3);
      expect(s.activeDays7, 3);
    });

    test('断签：中间缺一天则从今天重新起算', () {
      final s = statsOf({
        'read:today': drill(1, 1, DateTime(2026, 3, 10, 9)),
        'read:yesterday': drill(1, 1, DateTime(2026, 3, 9, 9)),
        'read:gap': drill(1, 1, DateTime(2026, 3, 7, 9)),
      });
      expect(s.streak, 2);
      expect(s.activeDays7, 3);
    });

    test('今天未练、昨天练过：连续天数不断签', () {
      final s = statsOf({
        'read:yesterday': drill(1, 1, DateTime(2026, 3, 9, 23, 59)),
        'read:dayBefore': drill(1, 1, DateTime(2026, 3, 8, 8)),
      });
      expect(s.streak, 2);
      expect(s.activeDays7, 2);
    });

    test('今天与昨天都没练：连续天数为 0', () {
      final s = statsOf({
        'read:old': drill(1, 1, DateTime(2026, 3, 8, 9)),
      });
      expect(s.streak, 0);
      expect(s.activeDays7, 1);
    });

    test('未来时间戳：不计入活跃天数，但仍取 max last', () {
      final future = DateTime(2026, 3, 11, 9);
      final s = statsOf({'read:future': drill(1, 1, future)});
      expect(s.articlesPracticed, 1);
      expect(s.activeDays7, 0);
      expect(s.streak, 0);
      expect(s.lastPracticeAt, future.millisecondsSinceEpoch);
    });

    test('全对率除零安全，且 c 越界被夹取到 0..n', () {
      final zero = statsOf({'read:a': drill(4, 0, today)});
      expect(zero.perfectRounds, 0);
      expect(zero.perfectRate, 0);

      final clamped = statsOf({
        'read:negativeC': drill(3, -5, today),
        'read:overflowC': drill(2, 9, today),
      });
      expect(clamped.perfectRounds, 2);
      expect(clamped.perfectRate, closeTo(2 / 5, 1e-12));
    });

    test('确定性：相同数据不同插入顺序得到相同快照', () {
      final a = statsOf({
        'read:a': drill(2, 1, DateTime(2026, 3, 10, 8)),
        'read:b': drill(1, 1, DateTime(2026, 3, 9, 8)),
        'read:c': drill(3, 0, DateTime(2026, 3, 8, 8)),
      });
      final b = statsOf({
        'read:c': drill(3, 0, DateTime(2026, 3, 8, 8)),
        'read:b': drill(1, 1, DateTime(2026, 3, 9, 8)),
        'read:a': drill(2, 1, DateTime(2026, 3, 10, 8)),
      });
      expect(a, b);
      expect(
        statsOf({
          'read:a': drill(2, 1, DateTime(2026, 3, 10, 8)),
          'read:b': drill(1, 1, DateTime(2026, 3, 9, 8)),
          'read:c': drill(3, 0, DateTime(2026, 3, 8, 8)),
        }),
        a,
      );
    });

    test('最近 7 天活跃天数最多为 7', () {
      final drills = {
        for (var i = 0; i <= 7; i++)
          'read:$i': drill(1, 1, DateTime(2026, 3, 10 - i, 9)),
      };
      final s = statsOf(drills);
      expect(s.activeDays7, 7);
      expect(s.streak, 8);
    });
  });
}
