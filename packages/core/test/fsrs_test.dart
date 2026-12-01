import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';

void main() {
  final now = DateTime(2026, 1, 1, 9);

  test('新卡片首次 Good 复习产生有效状态', () {
    final s = FsrsScheduler();
    final card = s.newCard(now);
    final next = s.review(card, Rating.good, now);

    expect(next.reps, 1);
    expect(next.s, greaterThan(0));
    expect(next.d, greaterThanOrEqualTo(1));
    expect(next.due, greaterThan(now.millisecondsSinceEpoch));
  });

  test('Again 会降低稳定度并增加遗忘次数', () {
    final s = FsrsScheduler();
    final first = s.review(null, Rating.good, now);
    final again = s.review(first, Rating.again, now.add(const Duration(days: 1)));

    expect(again.s, lessThan(first.s));
    expect(again.lapses, 1);
    expect(again.st, 2);
  });

  test('稳定度足够时判定为已掌握', () {
    final s = FsrsScheduler();
    final mastered = CardState(
      due: now.millisecondsSinceEpoch,
      s: 30,
      d: 4,
      st: 2,
      seen: now.millisecondsSinceEpoch,
    );
    expect(s.isMastered(mastered), isTrue);
    expect(s.isMastered(null), isFalse);
  });

  test('间隔随目标记忆率降低而变长', () {
    final s = FsrsScheduler();
    final high = s.intervalDays(10, 0.95);
    final low = s.intervalDays(10, 0.8);
    expect(low, greaterThan(high));
  });

  test('formatInterval 输出可读中文', () {
    final s = FsrsScheduler();
    expect(s.formatInterval(const Duration(minutes: 1)), '1分');
    expect(s.formatInterval(const Duration(days: 3)), '3天');
  });
}
