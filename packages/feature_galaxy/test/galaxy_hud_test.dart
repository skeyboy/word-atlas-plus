// GAL-03 HUD 纯逻辑单测：不依赖 Flutter，只测 galaxy_hud_logic.dart。
import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:word_atlas_feature_galaxy/src/galaxy_gesture.dart';
import 'package:word_atlas_feature_galaxy/src/galaxy_hud_logic.dart';

void main() {
  group('缩放边界按钮状态', () {
    test('放大按钮在下限/中间可用，上限禁用', () {
      expect(galaxyCanZoomIn(kGalaxyMinScale), isTrue);
      expect(galaxyCanZoomIn(1.0), isTrue);
      expect(galaxyCanZoomIn(kGalaxyMaxScale), isFalse);
    });

    test('缩小按钮在上限/中间可用，下限禁用', () {
      expect(galaxyCanZoomOut(kGalaxyMaxScale), isTrue);
      expect(galaxyCanZoomOut(1.0), isTrue);
      expect(galaxyCanZoomOut(kGalaxyMinScale), isFalse);
    });

    test('HUD 缩放因子在边界处不再推进（复用 zoomedBy）', () {
      const tr = GalaxyTransform(scale: kGalaxyMaxScale);
      expect(tr.zoomedBy(1.3, focalDx: 0, focalDy: 0), tr);
      const min = GalaxyTransform(scale: kGalaxyMinScale);
      expect(min.zoomedBy(1 / 1.3, focalDx: 0, focalDy: 0), min);
    });
  });

  group('随机选星不越界', () {
    test('空列表返回 null', () {
      expect(galaxyRandomLearnedId(const <String>[], math.Random(1)), isNull);
    });

    test('非空列表：多次抽样始终落在列表内', () {
      const ids = ['w1', 'w2', 'w3', 'w4', 'w5'];
      final rng = math.Random(7);
      for (var i = 0; i < 500; i++) {
        final picked = galaxyRandomLearnedId(ids, rng);
        expect(picked, isNotNull);
        expect(ids, contains(picked));
      }
    });
  });

  group('居中 pan 计算', () {
    // 正向变换：screen = 画布中心 + pan + R(rotation)·scale·(p - 画布中心)。
    // 用 GalaxyTransform.screenToCanvas 反变换验证星点确实落在屏幕中心。
    ({double x, double y}) screenToCanvasAtCenter(
      double px,
      double py,
      double w,
      double h,
      double rotation,
      double scale,
    ) {
      final pan = galaxyPanToCenter(
        px: px,
        py: py,
        canvasW: w,
        canvasH: h,
        rotation: rotation,
        scale: scale,
      );
      final tr = GalaxyTransform(
        rotation: rotation,
        scale: scale,
        panX: pan.panX,
        panY: pan.panY,
      );
      return tr.screenToCanvas(
        sx: w / 2,
        sy: h / 2,
        cx: w / 2,
        cy: h / 2,
      );
    }

    test('旋转 0 / scale 1：直接居中', () {
      final p = screenToCanvasAtCenter(0.2 * 800, 0.7 * 600, 800, 600, 0, 1);
      expect(p.x, closeTo(0.2 * 800, 1e-9));
      expect(p.y, closeTo(0.7 * 600, 1e-9));
    });

    test('带旋转与缩放时依然命中', () {
      for (final rotation in [0.3, -1.2, math.pi, 2.7]) {
        for (final scale in [1.4, 2.0, kGalaxyMaxScale]) {
          final p = screenToCanvasAtCenter(
            0.85 * 1024,
            0.15 * 768,
            1024,
            768,
            rotation,
            scale,
          );
          expect(p.x, closeTo(0.85 * 1024, 1e-6), reason: 'rotation=$rotation scale=$scale');
          expect(p.y, closeTo(0.15 * 768, 1e-6), reason: 'rotation=$rotation scale=$scale');
        }
      }
    });

    test('已是中心的星点 pan 保持为 0', () {
      final pan = galaxyPanToCenter(
        px: 400,
        py: 300,
        canvasW: 800,
        canvasH: 600,
        rotation: 0.7,
        scale: 1.8,
      );
      expect(pan.panX, closeTo(0, 1e-9));
      expect(pan.panY, closeTo(0, 1e-9));
    });
  });

  group('galaxyFocusScale', () {
    test('低于 1.4 提到 1.4，高于保持不变，越界钳制', () {
      expect(galaxyFocusScale(1.0), closeTo(1.4, 1e-9));
      expect(galaxyFocusScale(0.9), closeTo(1.4, 1e-9));
      expect(galaxyFocusScale(2.0), closeTo(2.0, 1e-9));
      expect(galaxyFocusScale(99), closeTo(kGalaxyMaxScale, 1e-9));
    });
  });
}
