import 'package:test/test.dart';
import 'package:word_atlas_feature_practice/src/practice_judge.dart';
import 'package:word_atlas_feature_practice/src/practice_metrics.dart';

void main() {
  group('practiceAccuracy', () {
    test('总量为 0 记 100%', () {
      expect(practiceAccuracy(correct: 0, total: 0), 1.0);
    });

    test('按字符口径裁剪到 [0,1]', () {
      expect(practiceAccuracy(correct: 3, total: 4), 0.75);
      expect(practiceAccuracy(correct: 9, total: 4), 1.0);
      expect(practiceAccuracy(correct: -1, total: 4), 0.0);
    });
  });

  group('practiceWpm', () {
    test('用时不足 1 秒归零', () {
      expect(practiceWpm(units: 100, elapsedMs: 999), 0.0);
      expect(practiceWpm(units: 100, elapsedMs: 1000), greaterThan(0));
    });

    test('每 5 个正确字符折算 1 词', () {
      // 100 字符 / 5 / (30s/60) = 40 WPM。
      expect(practiceWpm(units: 100, elapsedMs: 30000), closeTo(40, 1e-9));
    });

    test('听写 WPM 上限 400', () {
      expect(
        dictationWpm(correctWords: 1000, elapsedMs: 1000),
        kPracticeDictationWpmCap.toDouble(),
      );
      expect(dictationWpm(correctWords: 1, elapsedMs: 5000), lessThan(400));
    });
  });

  group('自动跳题', () {
    test('归一化后去尾部空格完全一致才跳', () {
      expect(shouldPracticeAutoAdvance('Hello  ', 'hello'), isTrue);
      expect(shouldPracticeAutoAdvance('Hello!', 'hello'), isFalse);
      expect(shouldPracticeAutoAdvance('Hello world', 'hello'), isFalse);
      expect(shouldPracticeAutoAdvance('', ''), isFalse);
      expect(
        shouldPracticeAutoAdvance('Hello', 'hello', enabled: false),
        isFalse,
      );
    });

    test('260ms 判定', () {
      expect(practiceAutoAdvanceReady(259), isFalse);
      expect(practiceAutoAdvanceReady(260), isTrue);
      expect(practiceAutoAdvanceReady(1000), isTrue);
    });
  });

  group('dictationAccuracy', () {
    test('词级 score 平均，空值 100%', () {
      expect(dictationAccuracy(const []), 1.0);
      final a = judgePracticeWords('a b', 'a b');
      final b = judgePracticeWords('a b', 'a x');
      expect(dictationAccuracy([a, b]), closeTo(0.75, 1e-9));
    });
  });
}
