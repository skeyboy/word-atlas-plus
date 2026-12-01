import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';

void main() {
  final now = DateTime(2026, 1, 1, 9);
  final s = FsrsScheduler();

  group('FSRS-6 参数与公式', () {
    test('默认权重为 21 个官方参数', () {
      expect(FsrsScheduler.defaultWeights.length, 21);
      expect(FsrsScheduler.defaultWeights.last, 0.1542);
      expect(s.factor, greaterThan(0.9));
      expect(s.factor, lessThan(1.1));
    });

    test('初始稳定度随评分递增', () {
      expect(s.initStability(Rating.easy), greaterThan(s.initStability(Rating.good)));
      expect(s.initStability(Rating.good), greaterThan(s.initStability(Rating.hard)));
      expect(s.initStability(Rating.hard), greaterThan(s.initStability(Rating.again)));
    });

    test('可提取性 R(S) 约等于 0.9 且随时间单调下降', () {
      final card = s.review(null, Rating.good, now);
      final atS = s.forgettingCurve(card.s, card.s);
      expect(atS, closeTo(0.9, 0.001));
      expect(s.forgettingCurve(0, card.s), 1.0);
      expect(s.forgettingCurve(card.s * 10, card.s), lessThan(atS));
    });

    test('目标记忆率越低间隔越长', () {
      expect(s.intervalDays(10, 0.8), greaterThan(s.intervalDays(10, 0.95)));
      expect(s.intervalDays(10, 0.9), closeTo(10, 0.5));
    });
  });

  group('状态机', () {
    test('新卡片 Good 进入 Learning 且记忆参数有效', () {
      final card = s.newCard(now);
      final next = s.review(card, Rating.good, now);
      expect(next.st, FsrsScheduler.stateLearning);
      expect(next.reps, 1);
      expect(next.s, closeTo(s.initStability(Rating.good), 0.001));
      expect(next.d, greaterThanOrEqualTo(1));
      expect(next.due, greaterThan(now.millisecondsSinceEpoch));
    });

    test('连续 Good 后从 Learning 毕业为 Review', () {
      var card = s.review(null, Rating.good, now);
      card = s.review(card, Rating.good, now.add(const Duration(minutes: 10)));
      expect(card.st, FsrsScheduler.stateReview);
    });

    test('Review 卡片 Again 进入 Relearning 并增加 lapses', () {
      final reviewCard = s.review(null, Rating.easy, now);
      expect(reviewCard.st, FsrsScheduler.stateReview);
      final again = s.review(reviewCard, Rating.again, now.add(const Duration(days: 3)));
      expect(again.st, FsrsScheduler.stateRelearning);
      expect(again.lapses, 1);
      expect(again.s, lessThan(reviewCard.s));
    });

    test('preview 与 review 的间隔完全一致', () {
      final card = s.review(null, Rating.good, now);
      final preview = s.preview(card, now);
      for (final g in [Rating.again, Rating.hard, Rating.good, Rating.easy]) {
        expect(preview[g], s.review(card, g, now).due - now.millisecondsSinceEpoch);
      }
    });

    test('掌握判定基于 Review 状态与稳定度阈值', () {
      final mastered = CardState(
        due: now.millisecondsSinceEpoch,
        s: 30,
        d: 4,
        st: FsrsScheduler.stateReview,
        seen: now.millisecondsSinceEpoch,
      );
      expect(s.isMastered(mastered), isTrue);
      expect(s.isMastered(mastered.copyWith(st: FsrsScheduler.stateLearning)), isFalse);
      expect(s.isMastered(null), isFalse);
    });
  });

  test('formatInterval 输出可读中文', () {
    expect(s.formatInterval(const Duration(minutes: 1)), '1分');
    expect(s.formatInterval(const Duration(days: 3)), '3天');
    expect(s.formatInterval(const Duration(days: 400)), '1.1年');
  });
}
