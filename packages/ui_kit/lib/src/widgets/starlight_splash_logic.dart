/// 星光开场（TL-26）纯逻辑层。
///
/// 只依赖 `dart:ui` 的 [Offset] / [Size]，不含任何 Flutter 组件，
/// 便于独立单测：
/// - [shouldShowSplash]：今天是否该展示开场；
/// - [todaySplashKey]：本地时区的 yyyy-MM-dd 存档键；
/// - [splashStarPositions]：确定性星点布局（可复现、界内、最小间距）；
/// - [starLabel]：星点文案（有词形用词形，否则 `★ n`）。
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

/// 星点两两之间的最小逻辑像素间距。
const double kSplashStarMinGap = 24;

/// 单次开场最多绘制的星点数（与布局函数的上限一致）。
const int kSplashMaxStars = 24;

/// 星点逐颗点亮的总时长上限。
const Duration kSplashRevealDuration = Duration(milliseconds: 2200);

/// 是否展示星光开场：开关开启且今天还没展示过。
///
/// [splashDate] 为空串表示从未展示；[todayKey] 由 [todaySplashKey] 生成。
bool shouldShowSplash({
  required bool enabled,
  required String splashDate,
  required String todayKey,
}) => enabled && splashDate != todayKey;

/// 本地时区的日期键 `yyyy-MM-dd`（存档用）。
///
/// 传入 UTC 时间会先转成本地时区，避免跨零点时把「昨天」写成今天。
String todaySplashKey(DateTime now) {
  final local = now.isUtc ? now.toLocal() : now;
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// 星点文案：有对应词形时用词形，否则回落到序号 `★ n`（n 为 1 基）。
///
/// [labels] 为空、`index` 越界或对应词形为空串 / 全空白时，均返回
/// `'★ ${index + 1}'`，保证星点在任何数据状态下都有可读文案。
String starLabel(List<String>? labels, int index) {
  if (labels != null && index >= 0 && index < labels.length) {
    final label = labels[index].trim();
    if (label.isNotEmpty) return label;
  }
  return '★ ${index + 1}';
}

/// 在 [size] 画布上生成 [count] 颗星的确定性位置。
///
/// - [count] 超过 [kSplashMaxStars] 时按上限截断，≤ 0 返回空列表；
/// - 所有点落在 [padding] 内（扣除 padding 后的矩形内）；
/// - 两两距离 ≥ [kSplashStarMinGap]（简单最小距离拒绝采样，
///   固定 `Random(seed)`，同一组入参两次调用结果完全一致）；
/// - 画布小到物理上放不下该间距时退化为等距网格，仍保证数量与界内。
List<Offset> splashStarPositions(
  int count,
  Size size, {
  double padding = 32,
  int seed = 0,
}) {
  if (count <= 0) return const <Offset>[];
  final n = math.min(count, kSplashMaxStars);

  final usableWidth = size.width - 2 * padding;
  final usableHeight = size.height - 2 * padding;
  // 退化画布：无有效可用区域时全部堆到中心（正常尺寸不会走到这里）。
  if (!size.width.isFinite ||
      !size.height.isFinite ||
      usableWidth <= 0 ||
      usableHeight <= 0) {
    final center = size.isFinite
        ? Offset(size.width / 2, size.height / 2)
        : Offset.zero;
    return List<Offset>.filled(n, center);
  }

  final rand = math.Random(seed);
  final accepted = <Offset>[];
  const maxTriesPerStar = 400;
  for (var i = 0; i < n; i++) {
    Offset? pick;
    for (var t = 0; t < maxTriesPerStar; t++) {
      final candidate = Offset(
        padding + rand.nextDouble() * usableWidth,
        padding + rand.nextDouble() * usableHeight,
      );
      if (_farEnough(candidate, accepted)) {
        pick = candidate;
        break;
      }
    }
    if (pick == null) break;
    accepted.add(pick);
  }

  if (accepted.length == n) return accepted;

  // 拒绝采样失败说明画布放不下 24px 间距：退化为确定性的等距网格，
  // 保证数量与界内（此时间距按可用空间均分，可能小于 24）。
  return _gridPositions(n, size, padding, usableWidth, usableHeight);
}

bool _farEnough(Offset candidate, List<Offset> accepted) {
  const minSq = kSplashStarMinGap * kSplashStarMinGap;
  for (final p in accepted) {
    final dx = p.dx - candidate.dx;
    final dy = p.dy - candidate.dy;
    if (dx * dx + dy * dy < minSq) return false;
  }
  return true;
}

List<Offset> _gridPositions(
  int n,
  Size size,
  double padding,
  double usableWidth,
  double usableHeight,
) {
  final cols = math.max(1, math.sqrt(n * usableWidth / usableHeight).round());
  final rows = (n / cols).ceil();
  final cellW = usableWidth / cols;
  final cellH = usableHeight / rows;
  return <Offset>[
    for (var i = 0; i < n; i++)
      Offset(
        padding + (i % cols + 0.5) * cellW,
        padding + (i ~/ cols + 0.5) * cellH,
      ),
  ];
}
