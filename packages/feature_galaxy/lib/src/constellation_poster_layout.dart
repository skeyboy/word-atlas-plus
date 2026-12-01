/// 星座海报（1080×1350）布局纯函数（GAL-04）。
///
/// 不依赖 Flutter（Offset/Size/Color 都不用基本类型表达），
/// 便于 `dart test` 直接单测尺寸与映射；绘制在 constellation_poster.dart。
library;

/// 海报逻辑尺寸（像素），像素比由渲染侧缩放。
const double kPosterWidth = 1080;
const double kPosterHeight = 1350;

/// 进度环半径（逻辑像素）。
const double kPosterRingRadius = 190;

/// 海报星点输入：归一化坐标（来自 Star.x/y）+ 是否已学。
class PosterStarInput {
  const PosterStarInput({
    required this.x,
    required this.y,
    required this.learned,
  });

  final double x;
  final double y;
  final bool learned;
}

/// 映射后的海报星点（逻辑像素坐标）。
class PosterStarPoint {
  const PosterStarPoint({
    required this.dx,
    required this.dy,
    required this.learned,
  });

  final double dx;
  final double dy;
  final bool learned;
}

/// 海报布局结果：各区域的逻辑像素几何。
class PosterLayout {
  const PosterLayout({
    required this.width,
    required this.height,
    required this.stars,
    required this.ringCenterDx,
    required this.ringCenterDy,
    required this.ringRadius,
    required this.starFieldTop,
    required this.starFieldBottom,
    required this.starFieldLeft,
    required this.starFieldRight,
    required this.progressPercent,
    required this.progressValue,
  });

  final double width;
  final double height;

  /// 已映射到画布区域的星点。
  final List<PosterStarPoint> stars;

  /// 进度环圆心与半径。
  final double ringCenterDx;
  final double ringCenterDy;
  final double ringRadius;

  /// 星点绘制区域（标题/星座名以下、底部小字以上）。
  final double starFieldTop;
  final double starFieldBottom;
  final double starFieldLeft;
  final double starFieldRight;

  /// 进度百分比 0..100（四舍五入）与 0..1 值（供画弧）。
  final int progressPercent;
  final double progressValue;
}

/// 计算海报布局：星点按归一化坐标映射到中部星点区域，
/// 进度环居中放在星点区域中央上方留白处。
PosterLayout posterLayout({
  required int total,
  required int learned,
  required List<PosterStarInput> stars,
  double width = kPosterWidth,
  double height = kPosterHeight,
}) {
  // 垂直分区：顶部文案（标题/副标题/星座名）约 0..360，
  // 进度环圆心 510（半径 190，占 320..700），星点区域 730..1210，
  // 底部小字 1210..1350。
  const ringCenterY = 510.0;
  const bottomFooterHeight = 140.0;
  const starFieldTop = 730.0;
  final starFieldBottom = height - bottomFooterHeight;
  const starFieldLeft = 90.0;
  final starFieldRight = width - 90.0;

  // 星点映射：Star.x/y (0..1) → 区域内缩 40px，避免贴边裁切。
  const inset = 40.0;
  final mapped = <PosterStarPoint>[];
  for (final s in stars) {
    final fx = s.x.isFinite ? s.x.clamp(0.0, 1.0).toDouble() : 0.5;
    final fy = s.y.isFinite ? s.y.clamp(0.0, 1.0).toDouble() : 0.5;
    final dx = starFieldLeft +
        inset + fx * (starFieldRight - starFieldLeft - inset * 2);
    final dy = starFieldTop +
        inset + fy * (starFieldBottom - starFieldTop - inset * 2);
    mapped.add(PosterStarPoint(dx: dx, dy: dy, learned: s.learned));
  }

  // 进度环：顶部文案与星点区域之间的固定位置。
  final ringCenterDx = width / 2;
  const ringCenterDy = ringCenterY;

  final percent = total <= 0 ? 0 : (learned * 100 / total).round();
  return PosterLayout(
    width: width,
    height: height,
    stars: mapped,
    ringCenterDx: ringCenterDx,
    ringCenterDy: ringCenterDy,
    ringRadius: kPosterRingRadius,
    starFieldTop: starFieldTop,
    starFieldBottom: starFieldBottom,
    starFieldLeft: starFieldLeft,
    starFieldRight: starFieldRight,
    progressPercent: percent.clamp(0, 100),
    progressValue: total <= 0 ? 0 : (learned / total).clamp(0.0, 1.0),
  );
}
