import 'package:flutter/material.dart';
import 'package:test/test.dart';
import 'package:word_atlas_feature_atlas/src/word_morph_geometry.dart';

void main() {
  group('morphRect', () {
    const from = Rect.fromLTWH(10, 20, 56, 56);
    const to = Rect.fromLTWH(110, 220, 320, 160);

    test('t=0 返回起点矩形', () {
      expect(morphRect(from, to, 0), equals(from));
    });

    test('t=1 返回终点矩形', () {
      expect(morphRect(from, to, 1), equals(to));
    });

    test('t=0.5 为几何中点', () {
      final mid = morphRect(from, to, 0.5);
      expect(mid.left, closeTo((10 + 110) / 2, 1e-9));
      expect(mid.top, closeTo((20 + 220) / 2, 1e-9));
      expect(mid.width, closeTo((56 + 320) / 2, 1e-9));
      expect(mid.height, closeTo((56 + 160) / 2, 1e-9));
    });
  });

  group('morphImageRect', () {
    test('窄屏 360×640 不越界且符合约束（含 topInset）', () {
      const size = Size(360, 640);
      const topInset = 24.0;
      final r = morphImageRect(size, topInset: topInset);
      expect(r.width, greaterThanOrEqualTo(0));
      expect(r.width, lessThanOrEqualTo(720));
      expect(r.height, inInclusiveRange(160, 240));
      // 水平居中
      expect(r.left, closeTo((360 - r.width) / 2, 1e-9));
      expect(r.right, lessThanOrEqualTo(360));
      // 顶部偏移与底部不越界
      expect(r.top, closeTo(topInset + 12, 1e-9));
      expect(r.bottom, lessThanOrEqualTo(640));
    });

    test('窄屏高度不足 160 时被 clamp 到 160', () {
      final r = morphImageRect(const Size(360, 640));
      // 360-40=320 → 320*0.42=134.4 → clamp 160
      expect(r.height, closeTo(160, 1e-9));
    });

    test('宽屏 1600×1000 宽度上限 720、高度 clamp 到 240', () {
      final r = morphImageRect(const Size(1600, 1000));
      expect(r.width, closeTo(720, 1e-9));
      // 720*0.42=302.4 → clamp 240
      expect(r.height, closeTo(240, 1e-9));
      expect(r.left, closeTo((1600 - 720) / 2, 1e-9));
      expect(r.right, lessThanOrEqualTo(1600));
      expect(r.bottom, lessThanOrEqualTo(1000));
    });
  });

  group('shouldMorph', () {
    test('grid + 有插画 + 无 reduce-motion → true', () {
      expect(
        shouldMorph(isGrid: true, hasImage: true, reduceMotion: false),
        isTrue,
      );
    });

    test('非 grid（list/galaxy）→ false', () {
      expect(
        shouldMorph(isGrid: false, hasImage: true, reduceMotion: false),
        isFalse,
      );
    });

    test('无插画 → false', () {
      expect(
        shouldMorph(isGrid: true, hasImage: false, reduceMotion: false),
        isFalse,
      );
    });

    test('reduce-motion → false', () {
      expect(
        shouldMorph(isGrid: true, hasImage: true, reduceMotion: true),
        isFalse,
      );
    });
  });
}
