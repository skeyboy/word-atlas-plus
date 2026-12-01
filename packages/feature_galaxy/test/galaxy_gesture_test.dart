// GAL-02 手势纯逻辑单测：不依赖 Flutter，只测 galaxy_gesture.dart。
import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:word_atlas_feature_galaxy/src/galaxy_gesture.dart';

void main() {
  group('galaxyNormalizeAngle', () {
    test('归一化到 -pi..pi', () {
      expect(galaxyNormalizeAngle(0), 0);
      expect(galaxyNormalizeAngle(math.pi), closeTo(math.pi, 1e-9));
      expect(galaxyNormalizeAngle(3 * math.pi / 2), closeTo(-math.pi / 2, 1e-9));
      expect(galaxyNormalizeAngle(-3 * math.pi / 2), closeTo(math.pi / 2, 1e-9));
      expect(galaxyNormalizeAngle(4 * math.pi), closeTo(0, 1e-9));
      expect(galaxyNormalizeAngle(math.pi + 0.1), closeTo(-math.pi + 0.1, 1e-9));
    });
  });

  group('galaxyClampScale / 缩放钳制', () {
    test('钳制到 0.8..3.0 边界', () {
      expect(galaxyClampScale(0.1), kGalaxyMinScale);
      expect(galaxyClampScale(0.8), kGalaxyMinScale);
      expect(galaxyClampScale(1.5), 1.5);
      expect(galaxyClampScale(3.0), kGalaxyMaxScale);
      expect(galaxyClampScale(99), kGalaxyMaxScale);
    });

    test('zoomedBy 在边界处不再推进', () {
      const tr = GalaxyTransform(scale: kGalaxyMaxScale);
      // 已到上限：原样返回，不产生平移补偿。
      expect(tr.zoomedBy(2, focalDx: 100, focalDy: 100), same(tr));
      const small = GalaxyTransform(scale: kGalaxyMinScale);
      expect(small.zoomedBy(0.1, focalDx: -80, focalDy: -80), same(small));
    });
  });

  group('GalaxyTransform 命中反变换', () {
    test('恒等变换下反变换即原坐标', () {
      const tr = GalaxyTransform.identity;
      final p = tr.screenToCanvas(sx: 120, sy: 80, cx: 200, cy: 150);
      expect(p.x, 120);
      expect(p.y, 80);
    });

    test('旋转 + 缩放后 roundtrip 一致（正反变换互逆）', () {
      final tr = const GalaxyTransform()
          .rotatedBy(0.7)
          .zoomedBy(2.0, focalDx: 0, focalDy: 0);
      const cx = 200.0;
      const cy = 150.0;
      // 正变换：screen = center + pan + R·s·(p - center)。
      const px = 260.0;
      const py = 90.0;
      final dx = px - cx;
      final dy = py - cy;
      final c = math.cos(tr.rotation);
      final s = math.sin(tr.rotation);
      final sx = cx + tr.scale * (dx * c - dy * s);
      final sy = cy + tr.scale * (dx * s + dy * c);
      final back = tr.screenToCanvas(sx: sx, sy: sy, cx: cx, cy: cy);
      expect(back.x, closeTo(px, 1e-9));
      expect(back.y, closeTo(py, 1e-9));
    });

    test('旋转后的命中点在画布空间还原（星点旋转 90° 后仍可命中）', () {
      // 星点在画布 (300, 100)，画布中心 (200, 150)。
      // 旋转 pi/2 后星点屏幕位置 = center + R(90°)·(100, -50) = (250, 250)。
      final tr = const GalaxyTransform().rotatedBy(math.pi / 2);
      final p = tr.screenToCanvas(sx: 250, sy: 250, cx: 200, cy: 150);
      expect(p.x, closeTo(300, 1e-9));
      expect(p.y, closeTo(100, 1e-9));
    });

    test('带平移补偿的逆变换 roundtrip 一致', () {
      final tr = const GalaxyTransform()
          .rotatedBy(-1.1)
          .zoomedBy(2.5, focalDx: 120, focalDy: -40);
      const cx = 200.0;
      const cy = 150.0;
      const px = 310.0;
      const py = 60.0;
      final dx = px - cx;
      final dy = py - cy;
      final c = math.cos(tr.rotation);
      final s = math.sin(tr.rotation);
      final sx = cx + tr.panX + tr.scale * (dx * c - dy * s);
      final sy = cy + tr.panY + tr.scale * (dx * s + dy * c);
      final back = tr.screenToCanvas(sx: sx, sy: sy, cx: cx, cy: cy);
      expect(back.x, closeTo(px, 1e-9));
      expect(back.y, closeTo(py, 1e-9));
    });
  });

  group('焦点缩放', () {
    test('焦点在屏幕上保持不动', () {
      const cx = 200.0;
      const cy = 150.0;
      final fDx = 120.0; // 焦点相对中心
      final fDy = -60.0;
      final before = const GalaxyTransform()
          .rotatedBy(0.5)
          .zoomedBy(1.4, focalDx: 30, focalDy: 10);
      final after = before.zoomedBy(1.6, focalDx: fDx, focalDy: fDy);
      // 焦点的画布坐标在缩放前后应一致。
      final c1 = before.screenToCanvas(sx: cx + fDx, sy: cy + fDy, cx: cx, cy: cy);
      final c2 = after.screenToCanvas(sx: cx + fDx, sy: cy + fDy, cx: cx, cy: cy);
      expect(c2.x, closeTo(c1.x, 1e-9));
      expect(c2.y, closeTo(c1.y, 1e-9));
    });

    test('围绕中心缩放不引入平移', () {
      final tr = const GalaxyTransform().zoomedBy(2, focalDx: 0, focalDy: 0);
      expect(tr.scale, 2);
      expect(tr.panX, 0);
      expect(tr.panY, 0);
    });

    test('缩放不越界：越界请求钳制并停止平移补偿增长', () {
      var tr = const GalaxyTransform();
      for (var i = 0; i < 20; i++) {
        tr = tr.zoomedBy(1.5, focalDx: 150, focalDy: 100);
      }
      expect(tr.scale, kGalaxyMaxScale);
      // 边界处 zoomedBy 返回原对象，pan 不再增长。
      final frozen = tr.zoomedBy(1.5, focalDx: 150, focalDy: 100);
      expect(frozen, same(tr));
      for (var i = 0; i < 20; i++) {
        tr = tr.zoomedByWheel(120, focalDx: -100, focalDy: 50);
      }
      expect(tr.scale, kGalaxyMinScale);
    });
  });

  group('GalaxyGestureRecognizer 拖拽误触判定', () {
    test('小位移抬起视为点击', () {
      final r = GalaxyGestureRecognizer();
      r.down(1, x: 10, y: 10, timestampMs: 0);
      r.move(1, x: 12, y: 13, timestampMs: 16);
      expect(r.isDrag, isFalse);
      expect(r.up(1), isTrue);
    });

    test('拖拽超过阈值后抬起不触发点击', () {
      final r = GalaxyGestureRecognizer();
      r.down(1, x: 0, y: 0, timestampMs: 0);
      r.move(1, x: 5, y: 3, timestampMs: 16); // 累计 8 > 6
      expect(r.isDrag, isTrue);
      expect(r.up(1), isFalse);
    });

    test('拖拽 300px 产生 0.6rad 旋转增量', () {
      final r = GalaxyGestureRecognizer();
      r.down(1, x: 0, y: 0, timestampMs: 0);
      final d = r.move(1, x: 300, y: 0, timestampMs: 32)!;
      expect(d.rotationDelta, closeTo(0.6, 1e-9));
      expect(r.up(1), isFalse);
    });

    test('拖拽速度平滑输出非零（用于惯性）', () {
      final r = GalaxyGestureRecognizer();
      r.down(1, x: 0, y: 0, timestampMs: 0);
      r.move(1, x: 150, y: 0, timestampMs: 50);
      r.move(1, x: 300, y: 0, timestampMs: 100);
      expect(r.rotationVelocity, greaterThan(0));
    });
  });

  group('GalaxyGestureRecognizer pinch 与点击互斥', () {
    test('pinch 产生围绕中点的缩放因子', () {
      final r = GalaxyGestureRecognizer();
      r.down(1, x: 100, y: 100, timestampMs: 0);
      r.down(2, x: 200, y: 100, timestampMs: 0);
      final d = r.move(2, x: 300, y: 100, timestampMs: 16)!;
      expect(r.phase, GalaxyGesturePhase.pinching);
      expect(d.zoomFactor, closeTo(2.0, 1e-9));
      expect(d.focalX, closeTo(200, 1e-9));
      expect(d.focalY, closeTo(100, 1e-9));
    });

    test('pinch 后抬起任何手指都不触发点击', () {
      final r = GalaxyGestureRecognizer();
      r.down(1, x: 100, y: 100, timestampMs: 0);
      r.down(2, x: 200, y: 100, timestampMs: 0);
      r.move(2, x: 220, y: 100, timestampMs: 16);
      expect(r.up(2), isFalse);
      // 余指继续旋转，但视为拖拽。
      expect(r.phase, GalaxyGesturePhase.rotating);
      final d = r.move(1, x: 110, y: 100, timestampMs: 32);
      expect(d, isNotNull);
      expect(r.up(1), isFalse);
    });

    test('三指与未知指针安全', () {
      final r = GalaxyGestureRecognizer();
      r.down(1, x: 0, y: 0, timestampMs: 0);
      r.down(2, x: 10, y: 0, timestampMs: 0);
      r.down(3, x: 20, y: 0, timestampMs: 0);
      expect(r.move(99, x: 0, y: 0, timestampMs: 16), isNull);
      r.cancel();
      expect(r.phase, GalaxyGesturePhase.idle);
      expect(r.up(1), isFalse);
    });
  });
}
