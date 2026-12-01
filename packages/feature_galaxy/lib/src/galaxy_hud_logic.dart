/// 星图 HUD 纯逻辑层（GAL-03）。
///
/// 不依赖 Flutter，可独立单测：缩放边界按钮状态、随机选星、
/// 把指定星点平移到画布中心的 pan 计算。
library;

import 'dart:math' as math;

import 'galaxy_gesture.dart';

/// 放大 / 缩小按钮是否可用：已到缩放边界时禁用。
bool galaxyCanZoomIn(double scale) => scale < kGalaxyMaxScale;
bool galaxyCanZoomOut(double scale) => scale > kGalaxyMinScale;

/// 随机已学按钮的目标缩放：至少提到 [floor]，但不超过全局上限。
double galaxyFocusScale(double currentScale, {double floor = 1.4}) =>
    math.max(currentScale, floor).clamp(kGalaxyMinScale, kGalaxyMaxScale).toDouble();

/// 从已学词 id 列表中随机取一个；列表为空返回 null（不越界）。
String? galaxyRandomLearnedId(List<String> learnedIds, math.Random rng) {
  if (learnedIds.isEmpty) return null;
  return learnedIds[rng.nextInt(learnedIds.length)];
}

/// 计算 pan，使画布上的点 ([px], [py]) 落到画布中心（保持 rotation/scale）。
///
/// 正向变换为 screen = 画布中心 + pan + R(rotation)·scale·(p - 画布中心)，
/// 故 pan = -R(rotation)·scale·(p - 画布中心)。
({double panX, double panY}) galaxyPanToCenter({
  required double px,
  required double py,
  required double canvasW,
  required double canvasH,
  required double rotation,
  required double scale,
}) {
  final dx = px - canvasW / 2;
  final dy = py - canvasH / 2;
  final c = math.cos(rotation);
  final s = math.sin(rotation);
  return (panX: -scale * (dx * c - dy * s), panY: -scale * (dx * s + dy * c));
}
