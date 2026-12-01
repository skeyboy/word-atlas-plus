import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_today/src/today_logic.dart';

WordRef _ref(String id, {int cefr = 3, int media = 1, int order = 0}) => WordRef(
      id: id,
      word: id,
      zh: '$id 的释义',
      ipa: 'ipa',
      cefr: cefr,
      topic: 0,
      media: media,
      order: order,
    );

void main() {
  group('daypartOf', () {
    test('五个时段边界正确', () {
      expect(daypartOf(DateTime(2026, 12, 1, 0)), Daypart.dawn);
      expect(daypartOf(DateTime(2026, 12, 1, 4, 59)), Daypart.dawn);
      expect(daypartOf(DateTime(2026, 12, 1, 5)), Daypart.morning);
      expect(daypartOf(DateTime(2026, 12, 1, 10, 59)), Daypart.morning);
      expect(daypartOf(DateTime(2026, 12, 1, 11)), Daypart.noon);
      expect(daypartOf(DateTime(2026, 12, 1, 12, 59)), Daypart.noon);
      expect(daypartOf(DateTime(2026, 12, 1, 13)), Daypart.afternoon);
      expect(daypartOf(DateTime(2026, 12, 1, 17, 59)), Daypart.afternoon);
      expect(daypartOf(DateTime(2026, 12, 1, 18)), Daypart.evening);
      expect(daypartOf(DateTime(2026, 12, 1, 23, 59)), Daypart.evening);
    });
  });

  group('dayEyebrow', () {
    test('中文日期 + 周几', () {
      expect(dayEyebrow(DateTime(2026, 12, 1), zh: true), '12月1日 · 周二');
      expect(dayEyebrow(DateTime(2026, 12, 6), zh: true), '12月6日 · 周日');
    });

    test('英文日期 + 周几', () {
      expect(dayEyebrow(DateTime(2026, 12, 1), zh: false), 'Dec 1 · Tue');
      expect(dayEyebrow(DateTime(2026, 1, 4), zh: false), 'Jan 4 · Sun');
    });
  });

  group('wordOfTheDay', () {
    final refs = [
      _ref('a', cefr: 0),
      _ref('b', cefr: 3, media: 1),
      _ref('c', cefr: 3, media: 0),
      _ref('d', cefr: 4, media: 1),
    ];

    test('同日稳定，且优先 cefr>=2 且有图的词', () {
      final day = DateTime(2026, 12, 1);
      final first = wordOfTheDay(refs, day);
      final second = wordOfTheDay(refs, day);
      expect(first, isNotNull);
      expect(first!.id, second!.id);
      expect(first.cefr, greaterThanOrEqualTo(2));
      expect(MediaFlag.has(first.media, MediaFlag.img), isTrue);
      expect(['b', 'd'], contains(first.id));
    });

    test('无插画时回退到 cefr>=2，空库返回 null', () {
      final noImg = [_ref('a', cefr: 0), _ref('c', cefr: 3, media: 0)];
      expect(wordOfTheDay(noImg, DateTime(2026, 12, 1))!.id, 'c');
      expect(wordOfTheDay(const [], DateTime(2026, 12, 1)), isNull);
    });
  });

  group('answeredTargetFor', () {
    test('有会话时按会话步数 + min(due,60)', () {
      expect(answeredTargetFor(sessionSteps: 30, dueCount: 20, freshCount: 5), 50);
      expect(answeredTargetFor(sessionSteps: 300, dueCount: 80, freshCount: 10), 360);
    });

    test('无会话时按 plan 估算：review + fresh×2', () {
      expect(answeredTargetFor(sessionSteps: null, dueCount: 10, freshCount: 5), 20 + 10);
      expect(answeredTargetFor(sessionSteps: null, dueCount: 0, freshCount: 0), 0);
    });
  });

  group('weekBarsFor', () {
    test('返回近 7 天，最后一天是今天且读取 days.r', () {
      final now = DateTime(2026, 12, 1, 9);
      final bars = weekBarsFor(
        {'2026-12-01': const DayStat(r: 12), '2026-11-30': const DayStat(r: 4)},
        now,
      );
      expect(bars.length, 7);
      expect(bars.last.isToday, isTrue);
      expect(bars.last.answered, 12);
      expect(bars[5].answered, 4);
      expect(bars.first.day, DateTime(2026, 11, 25));
    });
  });
}
