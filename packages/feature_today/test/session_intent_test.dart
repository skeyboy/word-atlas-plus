import 'package:test/test.dart';
import 'package:word_atlas_feature_learn/src/session_intent.dart';

void main() {
  tearDown(PendingSessionIntent.clear);

  group('PendingSessionIntent', () {
    test('取走一次后清空，不会泄漏到下一轮会话', () {
      PendingSessionIntent.set(const SessionIntent(reviewOnly: true));
      final first = PendingSessionIntent.take();
      expect(first, isNotNull);
      expect(first!.reviewOnly, isTrue);
      expect(PendingSessionIntent.take(), isNull);
    });

    test('普通开始显式写入 null，不残留上一次意图', () {
      PendingSessionIntent.set(const SessionIntent(extraNew: 5));
      PendingSessionIntent.set(null);
      expect(PendingSessionIntent.take(), isNull);
    });
  });

  group('sessionDailyNew', () {
    test('无意图时返回 null（沿用持久化设置）', () {
      expect(sessionDailyNew(null, todayNew: 10), isNull);
      expect(sessionDailyNew(const SessionIntent(), todayNew: 10), isNull);
    });

    test('额外新词以「今日已学 + extra」为会话级额度', () {
      expect(sessionDailyNew(const SessionIntent(extraNew: 5), todayNew: 10), 15);
      expect(sessionDailyNew(const SessionIntent(extraNew: 5), todayNew: 0), 5);
    });

    test('显式覆盖优先', () {
      expect(
        sessionDailyNew(const SessionIntent(extraNew: 5, overrideDailyNew: 40), todayNew: 10),
        40,
      );
    });
  });

  test('isNone 用于识别空意图', () {
    expect(const SessionIntent().isNone, isTrue);
    expect(const SessionIntent(reviewOnly: true).isNone, isFalse);
    expect(const SessionIntent(extraNew: 5).isNone, isFalse);
    expect(const SessionIntent(progressExempt: true).isNone, isFalse);
  });
}
