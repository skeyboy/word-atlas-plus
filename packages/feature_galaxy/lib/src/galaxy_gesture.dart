/// 星图手势纯逻辑层（GAL-02）。
///
/// 不依赖 Flutter，可独立单测：角度归一化、缩放钳制、围绕焦点缩放、
/// 命中反变换，以及「拖拽 / 捏合 / 点击」的手势识别状态机。
library;

import 'dart:math' as math;

/// 缩放范围。
const double kGalaxyMinScale = 0.8;
const double kGalaxyMaxScale = 3.0;

/// 拖拽旋转灵敏度：约 300px 拖拽 = 0.6rad。
const double kGalaxyRotationPerPx = 0.6 / 300;

/// 拖拽误触阈值（逻辑像素）：累计位移超过该值视为拖拽，抬起不再触发点击。
const double kGalaxyDragThresholdPx = 6;

/// 滚轮缩放灵敏度：factor = exp(-deltaY * 0.0012)。
const double kGalaxyWheelZoomPerDelta = 0.0012;

/// 长按选中 / 双击空白回到全景的时间窗口。
const Duration kGalaxyLongPressDuration = Duration(milliseconds: 500);
const Duration kGalaxyDwellDuration = Duration(milliseconds: 600);
const Duration kGalaxyDoubleTapDuration = Duration(milliseconds: 350);

/// 惯性初速下限（rad/s）与衰减系数。
const double kGalaxyInertiaMinVelocity = 0.4;
const double kGalaxyInertiaDecay = 4;

/// 把任意角度归一化到 -pi..pi。
double galaxyNormalizeAngle(double angle) {
  var a = angle % (2 * math.pi);
  if (a > math.pi) a -= 2 * math.pi;
  if (a < -math.pi) a += 2 * math.pi;
  return a;
}

/// 把缩放钳制到 [kGalaxyMinScale, kGalaxyMaxScale]。
double galaxyClampScale(double scale) =>
    scale.clamp(kGalaxyMinScale, kGalaxyMaxScale).toDouble();

/// 星图画布的视图变换。
///
/// 屏幕 = 画布中心 + pan + R(rotation)·scale·(画布点 - 画布中心)。
class GalaxyTransform {
  const GalaxyTransform({
    this.rotation = 0,
    this.scale = 1,
    this.panX = 0,
    this.panY = 0,
  });

  static const GalaxyTransform identity = GalaxyTransform();

  /// 旋转（弧度），已归一化到 -pi..pi。
  final double rotation;

  /// 缩放，位于 [kGalaxyMinScale, kGalaxyMaxScale]。
  final double scale;

  /// 缩放围绕非中心焦点时产生的平移补偿（屏幕坐标）。
  final double panX;
  final double panY;

  bool get isIdentity =>
      rotation == 0 && scale == 1 && panX == 0 && panY == 0;

  GalaxyTransform copyWith({
    double? rotation,
    double? scale,
    double? panX,
    double? panY,
  }) =>
      GalaxyTransform(
        rotation: rotation ?? this.rotation,
        scale: scale ?? this.scale,
        panX: panX ?? this.panX,
        panY: panY ?? this.panY,
      );

  /// 增量旋转（自动归一化）。
  GalaxyTransform rotatedBy(double delta) =>
      copyWith(rotation: galaxyNormalizeAngle(rotation + delta));

  /// 围绕屏幕焦点缩放：焦点在屏幕上保持不动。
  ///
  /// [focalDx]/[focalDy] 为焦点相对画布中心的屏幕坐标。
  /// 已到缩放边界时原样返回，避免平移补偿越推越远。
  GalaxyTransform zoomedBy(
    double factor, {
    required double focalDx,
    required double focalDy,
  }) {
    final target = galaxyClampScale(scale * factor);
    if (target == scale) return this;
    final k = target / scale;
    // 保持焦点不动：pan' = fRel - k·(fRel - pan)。
    return GalaxyTransform(
      rotation: rotation,
      scale: target,
      panX: focalDx - k * (focalDx - panX),
      panY: focalDy - k * (focalDy - panY),
    );
  }

  /// 滚轮缩放：按 deltaY 做 exp 缩放，围绕焦点。
  GalaxyTransform zoomedByWheel(
    double deltaY, {
    required double focalDx,
    required double focalDy,
  }) =>
      zoomedBy(
        math.exp(-deltaY * kGalaxyWheelZoomPerDelta),
        focalDx: focalDx,
        focalDy: focalDy,
      );

  /// 命中反变换：屏幕坐标 → 画布（星点原始）坐标。
  ///
  /// ([cx], [cy]) 为画布中心；星点绘制于 (x·宽, y·高)，把返回值除以
  /// 画布尺寸即得归一化坐标。
  ({double x, double y}) screenToCanvas({
    required double sx,
    required double sy,
    required double cx,
    required double cy,
  }) {
    final dx = sx - cx - panX;
    final dy = sy - cy - panY;
    final c = math.cos(-rotation);
    final s = math.sin(-rotation);
    final rx = dx * c - dy * s;
    final ry = dx * s + dy * c;
    return (x: cx + rx / scale, y: cy + ry / scale);
  }

  @override
  bool operator ==(Object other) =>
      other is GalaxyTransform &&
      other.rotation == rotation &&
      other.scale == scale &&
      other.panX == panX &&
      other.panY == panY;

  @override
  int get hashCode => Object.hash(rotation, scale, panX, panY);

  @override
  String toString() =>
      'GalaxyTransform(rotation: $rotation, scale: $scale, pan: ($panX, $panY))';
}

/// 手势阶段：空闲 / 单指旋转（含待点击）/ 双指捏合。
enum GalaxyGesturePhase { idle, rotating, pinching }

/// 一次 move 需要应用到变换上的增量。
class GalaxyGestureDelta {
  const GalaxyGestureDelta({
    this.rotationDelta = 0,
    this.zoomFactor = 1,
    required this.focalX,
    required this.focalY,
  });

  /// 本帧旋转增量（弧度）。
  final double rotationDelta;

  /// 本帧缩放因子（1 表示不缩放）。
  final double zoomFactor;

  /// 手势焦点（组件本地坐标），用于围绕焦点缩放。
  final double focalX;
  final double focalY;

  bool get rotates => rotationDelta != 0;
  bool get zooms => zoomFactor != 1;
}

/// 手势识别状态机（纯逻辑）：
///
/// - 单指按下进入 rotating；累计位移 ≤ [kGalaxyDragThresholdPx] 且从未捏合时
///   抬起视为一次点击；
/// - 第二根手指按下进入 pinching，双指距离比值作为缩放因子，中点为焦点；
/// - pinch 结束后余指继续旋转，但剩余位移被标记为拖拽，不会误触点击。
class GalaxyGestureRecognizer {
  GalaxyGesturePhase _phase = GalaxyGesturePhase.idle;
  final _pointers = <int, ({double x, double y, int ts})>{};
  double _moved = 0;
  double _pinchDist = 0;
  bool _pinched = false;
  double _rotationVelocity = 0;

  GalaxyGesturePhase get phase => _phase;

  /// 是否已越过拖拽阈值（用于取消长按 / dwell）。
  bool get isDrag => _moved > kGalaxyDragThresholdPx;

  /// 本次手势是否发生过捏合。
  bool get hasPinched => _pinched;

  /// 平滑后的旋转速度（rad/s），用于抬起后的惯性。
  double get rotationVelocity => _rotationVelocity;

  /// 手指按下。([x], [y]) 为组件本地坐标，[timestampMs] 为事件时间戳。
  void down(int pointer, {required double x, required double y, required int timestampMs}) {
    _pointers[pointer] = (x: x, y: y, ts: timestampMs);
    if (_pointers.length == 1) {
      _phase = GalaxyGesturePhase.rotating;
      _moved = 0;
      _pinched = false;
      _rotationVelocity = 0;
    } else if (_pointers.length == 2) {
      _phase = GalaxyGesturePhase.pinching;
      _pinched = true;
      _pinchDist = _distance();
      // 捏合属于拖拽范畴，杜绝 pinch 后误触点击。
      _moved = kGalaxyDragThresholdPx + 1;
      _rotationVelocity = 0;
    }
  }

  /// 手指移动；返回需应用的增量，指针不存在或无操作时返回 null。
  GalaxyGestureDelta? move(int pointer, {required double x, required double y, required int timestampMs}) {
    final prev = _pointers[pointer];
    if (prev == null) return null;
    _pointers[pointer] = (x: x, y: y, ts: timestampMs);

    if (_phase == GalaxyGesturePhase.pinching && _pointers.length >= 2) {
      final newDist = _distance();
      final factor = _pinchDist > 0 ? newDist / _pinchDist : 1.0;
      _pinchDist = newDist;
      final pts = _pointers.values.toList(growable: false);
      return GalaxyGestureDelta(
        zoomFactor: factor,
        focalX: (pts[0].x + pts[1].x) / 2,
        focalY: (pts[0].y + pts[1].y) / 2,
      );
    }
    if (_phase == GalaxyGesturePhase.rotating && _pointers.length == 1) {
      final dx = x - prev.x;
      final dy = y - prev.y;
      _moved += dx.abs() + dy.abs();
      final dRot = dx * kGalaxyRotationPerPx;
      final dt = (timestampMs - prev.ts) / 1000;
      if (dt > 0) {
        final v = dRot / dt;
        // 指数平滑，抑制采样抖动。
        _rotationVelocity = _rotationVelocity * 0.6 + v * 0.4;
      }
      return GalaxyGestureDelta(
        rotationDelta: dRot,
        focalX: x,
        focalY: y,
      );
    }
    return null;
  }

  /// 手指抬起；返回是否构成一次点击（未拖拽、未捏合、单指旋转阶段）。
  bool up(int pointer) {
    final tapLike = _phase == GalaxyGesturePhase.rotating &&
        _moved <= kGalaxyDragThresholdPx &&
        !_pinched;
    _pointers.remove(pointer);
    if (_pointers.isEmpty) {
      _phase = GalaxyGesturePhase.idle;
    } else if (_pointers.length == 1 && _phase == GalaxyGesturePhase.pinching) {
      // 余指继续旋转，但视为拖拽，不允许点击。
      _phase = GalaxyGesturePhase.rotating;
      _moved = kGalaxyDragThresholdPx + 1;
      _rotationVelocity = 0;
    }
    return tapLike;
  }

  /// 手势被打断（滚出画布 / 系统抢占）。
  void cancel() {
    _pointers.clear();
    _phase = GalaxyGesturePhase.idle;
  }

  /// 当前两指间距。
  double _distance() {
    final pts = _pointers.values.toList(growable: false);
    if (pts.length < 2) return 0;
    final dx = pts[0].x - pts[1].x;
    final dy = pts[0].y - pts[1].y;
    return math.sqrt(dx * dx + dy * dy);
  }
}
