// GAL-05 会话结尾逐一点亮：纯逻辑单测（session_glow.dart）。
import 'dart:ui' show Size;

import 'package:test/test.dart';
import 'package:word_atlas_feature_galaxy/src/session_glow.dart';

void main() {
  group('sessionStarIds', () {
    test('全为新学且已评分时按 graded 插入顺序', () {
      final ids = sessionStarIds(
        newIds: ['a', 'b', 'c'],
        graded: {'c': 3, 'a': 2, 'b': 4},
      );
      expect(ids, ['c', 'a', 'b']);
    });

    test('含非新学 id 被剔除（复习词不点亮）', () {
      final ids = sessionStarIds(
        newIds: ['a', 'b'],
        graded: {'a': 2, 'old': 3, 'b': 4},
      );
      expect(ids, ['a', 'b']);
      expect(ids.contains('old'), isFalse);
    });

    test('未评分的新词按 newIds 顺序补在尾部', () {
      final ids = sessionStarIds(
        newIds: ['a', 'b', 'c'],
        graded: {'b': 3},
      );
      expect(ids, ['b', 'a', 'c']);
    });

    test('空输入为空', () {
      expect(sessionStarIds(newIds: const [], graded: const {}), isEmpty);
    });

    test('重复 id 去重保序', () {
      final ids = sessionStarIds(
        newIds: ['a', 'a', 'b', 'a'],
        graded: {'b': 2},
      );
      expect(ids, ['b', 'a']);
    });
  });

  group('sessionGlowDelay', () {
    const base = Duration(milliseconds: 1000);
    const step = Duration(milliseconds: 200);

    test('index 0 为 base', () {
      expect(sessionGlowDelay(0, base: base, step: step), base);
    });

    test('index 2 递增两步', () {
      expect(
        sessionGlowDelay(2, base: base, step: step),
        const Duration(milliseconds: 1400),
      );
    });

    test('负索引兜底按 0 处理，不抛异常', () {
      expect(sessionGlowDelay(-3, base: base, step: step), base);
    });
  });

  group('litCountAt', () {
    const base = Duration(milliseconds: 1000);
    const step = Duration(milliseconds: 200);

    test('按节奏计数：0 / 中间 / 全部', () {
      expect(litCountAt(const Duration(milliseconds: 999), 3, base: base, step: step), 0);
      expect(litCountAt(const Duration(milliseconds: 1000), 3, base: base, step: step), 1);
      expect(litCountAt(const Duration(milliseconds: 1199), 3, base: base, step: step), 1);
      expect(litCountAt(const Duration(milliseconds: 1200), 3, base: base, step: step), 2);
      expect(litCountAt(const Duration(milliseconds: 9999), 3, base: base, step: step), 3);
    });

    test('total 为 0 恒为 0', () {
      expect(litCountAt(const Duration(seconds: 99), 0), 0);
    });
  });

  group('miniStarOffset', () {
    const size = Size(320, 148);
    const padding = 18.0;

    test('所有点都落在 padding 内边距内', () {
      final ids = List.generate(12, (i) => 'word-$i');
      for (var i = 0; i < ids.length; i++) {
        final p = miniStarOffset(ids[i], i, ids.length, size, padding: padding);
        expect(p.dx, greaterThanOrEqualTo(padding));
        expect(p.dx, lessThanOrEqualTo(size.width - padding));
        expect(p.dy, greaterThanOrEqualTo(padding));
        expect(p.dy, lessThanOrEqualTo(size.height - padding));
      }
    });

    test('同一 total 下不同 id 的点互不重合', () {
      const total = 10;
      final points = [
        for (var i = 0; i < total; i++)
          miniStarOffset('star-id-$i', i, total, size),
      ];
      for (var i = 0; i < points.length; i++) {
        for (var j = i + 1; j < points.length; j++) {
          final d = (points[i] - points[j]).distance;
          expect(d, greaterThan(1.0), reason: '点 $i 与 $j 距离 $d 过近');
        }
      }
    });

    test('同一 id/index 两次调用结果相同（确定性）', () {
      const id = 'deterministic';
      final a = miniStarOffset(id, 3, 7, size);
      final b = miniStarOffset(id, 3, 7, size);
      expect(a.dx, b.dx);
      expect(a.dy, b.dy);
    });
  });
}
