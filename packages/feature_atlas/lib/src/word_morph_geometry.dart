import 'package:flutter/material.dart';

/// morph 转场的纯几何函数：无任何 UI/包依赖（仅 dart:ui 类型），
/// 可被纯 Dart 测试独立验证，也不受并行修改的 UI 包编译影响。

/// 是否应走 morph 转场：仅网格视图 + 有插画 + 未开启 reduce-motion。
bool shouldMorph({
  required bool isGrid,
  required bool hasImage,
  required bool reduceMotion,
}) =>
    isGrid && hasImage && !reduceMotion;

/// t∈[0,1] 线性插值 `from → to`；缓动曲线由调用方施加（easeOutCubic）。
Rect morphRect(Rect from, Rect to, double t) => Rect.lerp(from, to, t)!;

/// 详情头部插画的目标矩形：宽度 `min(屏宽-40, 720)` 居中，
/// 高度 `(宽×0.42).clamp(160, 240)`，顶部 `topInset + 12`。
Rect morphImageRect(Size screenSize, {double topInset = 0}) {
  final width = (screenSize.width - 40).clamp(0.0, 720.0).toDouble();
  final height = (width * 0.42).clamp(160.0, 240.0).toDouble();
  final left = (screenSize.width - width) / 2;
  return Rect.fromLTWH(left, topInset + 12, width, height);
}
