/// 会话结尾逐一点亮（GAL-05）纯逻辑层。
///
/// 不依赖 Flutter 框架组件，可独立单测：
/// - [sessionStarIds]：从会话数据推导「今天新学且已评分 → 未评分」的星序；
/// - [sessionGlowDelay] / [litCountAt]：逐一点亮的节奏；
/// - [miniStarOffset]：mini 星图的确定性椭圆环布局。
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

/// 默认节奏：第一颗星延迟 1.4s（让用户先看到完成页），之后每 180ms 一颗。
const Duration kSessionGlowBase = Duration(milliseconds: 1400);
const Duration kSessionGlowStep = Duration(milliseconds: 180);

/// 单颗星从暗到亮的过渡时长（用于各星的 Interval 区间与总时长）。
const Duration kSessionGlowFade = Duration(milliseconds: 200);

/// 从学习会话推导本次会话点亮星的顺序。
///
/// - 先取 [graded]（保插入顺序，即实际评分顺序）中「今天新学」的词；
/// - 再补 [newIds] 中尚未评分的（去重保序）。
List<String> sessionStarIds({
  required List<String> newIds,
  required Map<String, int> graded,
}) {
  final newSet = newIds.toSet();
  final result = <String>[
    for (final id in graded.keys)
      if (newSet.contains(id)) id,
  ];
  for (final id in newIds) {
    if (!result.contains(id)) result.add(id);
  }
  return result;
}

/// 第 [index] 颗星（0 基）开始点亮的时间：base + step × index。
/// 负索引按 0 兜底，不抛异常。
Duration sessionGlowDelay(
  int index, {
  Duration base = kSessionGlowBase,
  Duration step = kSessionGlowStep,
}) {
  final i = math.max(0, index);
  return base + step * i;
}

/// 时间点 [elapsed] 时已点亮的星数（0..[total]）。
int litCountAt(
  Duration elapsed,
  int total, {
  Duration base = kSessionGlowBase,
  Duration step = kSessionGlowStep,
}) {
  if (total <= 0) return 0;
  var count = 0;
  for (var i = 0; i < total; i++) {
    if (sessionGlowDelay(i, base: base, step: step) <= elapsed) count++;
  }
  return count;
}

/// 第 [index] 颗星在 [total] 颗、画布 [size] 下的确定性位置。
///
/// 布局为椭圆环 + 基于 id 哈希的角/半径抖动：
/// - 同一 (id, index, total, size) 两次调用结果相同；
/// - 角度槽间隔 2π/total，抖动幅度小于半槽，保证同 total 下两两不重合；
/// - 半径在 75%–100% 椭圆内，点始终落在 [padding] 内边距内。
Offset miniStarOffset(
  String id,
  int index,
  int total,
  Size size, {
  double padding = 18,
}) {
  final cx = size.width / 2;
  final cy = size.height / 2;
  if (total <= 0 || size.width <= 2 * padding || size.height <= 2 * padding) {
    return Offset(cx, cy);
  }
  final hash = _fnv1a(id);
  final angleJitter = (hash & 0xFFFF) / 0x10000 * 0.6;
  final radiusJitter = ((hash >>> 16) & 0xFFFF) / 0x10000;
  final slot = 2 * math.pi / total;
  final angle = slot * (index + angleJitter) - math.pi / 2;
  final rx = (size.width / 2 - padding);
  final ry = (size.height / 2 - padding);
  final r = 0.75 + 0.25 * radiusJitter;
  return Offset(
    cx + rx * r * math.cos(angle),
    cy + ry * r * math.sin(angle),
  );
}

/// FNV-1a 32 位哈希：跨平台稳定，不依赖 String.hashCode 的实现细节。
int _fnv1a(String s) {
  var h = 0x811C9DC5;
  for (final c in s.codeUnits) {
    h ^= c & 0xFF;
    h = (h * 0x01000193) & 0xFFFFFFFF;
    h ^= (c >>> 8) & 0xFF;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h;
}
