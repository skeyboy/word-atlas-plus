import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:test/test.dart';
import 'package:word_atlas_ui_kit/src/widgets/starlight_splash_logic.dart';

double _distance(Offset a, Offset b) {
  final dx = a.dx - b.dx;
  final dy = a.dy - b.dy;
  return math.sqrt(dx * dx + dy * dy);
}

void main() {
  group('shouldShowSplash', () {
    test('开关开启且今天未展示 → 展示', () {
      expect(
        shouldShowSplash(
          enabled: true,
          splashDate: '2026-11-30',
          todayKey: '2026-12-01',
        ),
        isTrue,
      );
    });

    test('从未展示（空日期）→ 展示', () {
      expect(
        shouldShowSplash(enabled: true, splashDate: '', todayKey: '2026-12-01'),
        isTrue,
      );
    });

    test('今天已展示 → 不展示', () {
      expect(
        shouldShowSplash(
          enabled: true,
          splashDate: '2026-12-01',
          todayKey: '2026-12-01',
        ),
        isFalse,
      );
    });

    test('开关关闭 → 即使从未展示也不展示', () {
      expect(
        shouldShowSplash(enabled: false, splashDate: '', todayKey: '2026-12-01'),
        isFalse,
      );
    });
  });

  group('todaySplashKey', () {
    test('yyyy-MM-dd 且月/日补零', () {
      expect(todaySplashKey(DateTime(2026, 1, 5)), '2026-01-05');
      expect(todaySplashKey(DateTime(2026, 12, 31)), '2026-12-31');
    });

    test('取本地日期：深夜 23:59 仍算当天，不因时区前移', () {
      final lateNight = DateTime(2026, 12, 1, 23, 59, 59, 999);
      expect(todaySplashKey(lateNight), '2026-12-01');
      final earlyMorning = DateTime(2026, 12, 2, 0, 0, 1);
      expect(todaySplashKey(earlyMorning), '2026-12-02');
    });

    test('UTC 时间先转本地时区', () {
      final utc = DateTime.utc(2026, 6, 15, 4, 30);
      expect(todaySplashKey(utc), todaySplashKey(utc.toLocal()));
    });
  });

  group('starLabel', () {
    test('labels 为 null → 回落「★ n」', () {
      expect(starLabel(null, 0), '★ 1');
      expect(starLabel(null, 2), '★ 3');
    });

    test('index 越界 → 回落「★ n」', () {
      final labels = <String>['apple', 'book'];
      expect(starLabel(labels, 2), '★ 3');
      expect(starLabel(labels, 99), '★ 100');
    });

    test('命中词形 → 返回词形本身', () {
      final labels = <String>['apple', 'well-known'];
      expect(starLabel(labels, 0), 'apple');
      expect(starLabel(labels, 1), 'well-known');
    });

    test('词形为空串 → 回落「★ n」', () {
      final labels = <String>['apple', '', 'book'];
      expect(starLabel(labels, 1), '★ 2');
    });

    test('词形为纯空白 → 回落「★ n」', () {
      expect(starLabel(<String>['   '], 0), '★ 1');
    });

    test('序号 0 与 4 均为 1 基：★ 1 / ★ 5', () {
      expect(starLabel(null, 0), '★ 1');
      expect(starLabel(const <String>[], 4), '★ 5');
    });
  });

  group('splashStarPositions', () {
    const size = Size(1440, 900);

    test('数量与请求一致（截断到上限 24）', () {
      expect(splashStarPositions(12, size).length, 12);
      expect(splashStarPositions(24, size).length, 24);
      expect(splashStarPositions(99, size).length, kSplashMaxStars);
    });

    test('空 / 负数入参返回空列表', () {
      expect(splashStarPositions(0, size), isEmpty);
      expect(splashStarPositions(-3, size), isEmpty);
    });

    test('全部落在 padding 内', () {
      const padding = 32.0;
      for (final p in splashStarPositions(18, size, padding: padding)) {
        expect(p.dx, greaterThanOrEqualTo(padding));
        expect(p.dy, greaterThanOrEqualTo(padding));
        expect(p.dx, lessThanOrEqualTo(size.width - padding));
        expect(p.dy, lessThanOrEqualTo(size.height - padding));
      }
    });

    test('两两距离 ≥ 24 逻辑像素', () {
      final stars = splashStarPositions(18, size);
      for (var i = 0; i < stars.length; i++) {
        for (var j = i + 1; j < stars.length; j++) {
          expect(
            _distance(stars[i], stars[j]),
            greaterThanOrEqualTo(kSplashStarMinGap),
            reason: '第 $i 颗与第 $j 颗过近',
          );
        }
      }
    });

    test('移动端窄画布也保持最小间距', () {
      const phone = Size(360, 640);
      final stars = splashStarPositions(14, phone);
      expect(stars.length, 14);
      for (var i = 0; i < stars.length; i++) {
        for (var j = i + 1; j < stars.length; j++) {
          expect(_distance(stars[i], stars[j]),
              greaterThanOrEqualTo(kSplashStarMinGap));
        }
      }
    });

    test('同 seed 完全可复现', () {
      final a = splashStarPositions(16, size, seed: 7);
      final b = splashStarPositions(16, size, seed: 7);
      expect(a.length, b.length);
      for (var i = 0; i < a.length; i++) {
        expect(a[i], b[i]);
      }
    });

    test('不同 seed 布局不同，但都满足约束', () {
      final a = splashStarPositions(16, size, seed: 0);
      final b = splashStarPositions(16, size, seed: 1);
      expect(a.length, b.length);
      expect(a, isNot(equals(b)));
      for (final p in b) {
        expect(p.dx, inInclusiveRange(32, size.width - 32));
        expect(p.dy, inInclusiveRange(32, size.height - 32));
      }
    });

    test('退化画布不抛异常，仍返回请求数量', () {
      expect(splashStarPositions(6, const Size(20, 20)).length, 6);
      expect(splashStarPositions(6, Size.zero).length, 6);
    });
  });
}
