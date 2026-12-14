import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_localization/localization.dart';

import '../widgets/starlight_splash_logic.dart' show splashStarPositions;

/// 启动页停留时长。
///
/// 刻意以 [Duration.zero] 为默认值：widget 测试与纯路由 matcher 都直接使用
/// 默认 [ProviderScope]，启动页首帧即完成、把导航让给主页面，既不拖慢测试，
/// 也无需为每个既有测试补 override。两端 `main()` 会 override 为
/// [kStartupSplashDuration]（真实冷启动停留时长）。
final startupDurationProvider = Provider<Duration>((ref) => Duration.zero);

/// 生产冷启动的启动页停留时长（两端 main 统一 override 的值）。
const Duration kStartupSplashDuration = Duration(seconds: 2);

/// 夜空配色（与品牌 app-icon.svg / 星光开场一致，固定深色，不随主题翻转）。
const Color _skyTop = Color(0xFF141B33);
const Color _skyBottom = Color(0xFF2B2A5C);
const Color _gold = Color(0xFFF2C14E);
const Color _paper = Color(0xFFFDF8EF);

/// 启动页（独立路由）。
///
/// 倒计时由 [startupDurationProvider] 决定：结束时调用 [onFinished]（幂等）。
/// 宿主用 `router.replaceAll([MainRoute()])` 接收回调——启动页不会留在导航栈里，
/// 因此进入 tabbar 后按返回键回不到启动页。
///
/// 当 provider 为 [Duration.zero]（测试默认）时，首帧后直接完成，便于既有
/// 「pumpWidget 即见 tabbar」的测试无需改动。
class StartupSplashPage extends ConsumerStatefulWidget {
  const StartupSplashPage({super.key, required this.onFinished});

  /// 倒计时结束 / 立即完成回调，保证只调用一次。
  final VoidCallback onFinished;

  @override
  ConsumerState<StartupSplashPage> createState() => _StartupSplashPageState();
}

class _StartupSplashPageState extends ConsumerState<StartupSplashPage>
    with SingleTickerProviderStateMixin {
  late final Duration _duration;
  AnimationController? _controller;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _duration = ref.read(startupDurationProvider);
    if (_duration <= Duration.zero) {
      // 测试默认路径：等首帧渲染完再导航，避免在 initState 期间改导航栈。
      WidgetsBinding.instance.addPostFrameCallback((_) => _finish());
      return;
    }
    _controller = AnimationController(vsync: this, duration: _duration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _finish();
      })
      ..forward();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    widget.onFinished();
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final controller = _controller;

    // 进度与秒数必须在 builder 内部逐帧计算：若在 build() 里先算好再被闭包捕获，
    // AnimatedBuilder 重建时仍读旧值，环形进度和倒计时数字会整段冻结。
    final progress = AnimatedBuilder(
      animation: controller ?? const AlwaysStoppedAnimation<double>(1),
      builder: (context, _) {
        final value = controller?.value ?? 1;
        final remainingMs = ((1 - value) * _duration.inMilliseconds).round();
        final seconds = _duration <= Duration.zero
            ? 0
            : (remainingMs / 1000).ceil().clamp(1, 999);
        return Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 54,
              height: 54,
              child: CircularProgressIndicator(
                value: value,
                strokeWidth: 3,
                color: _gold,
                backgroundColor: _gold.withValues(alpha: 0.18),
              ),
            ),
            Text(
              '$seconds',
              style: const TextStyle(
                color: _paper,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        );
      },
    );

    return Scaffold(
      backgroundColor: _skyTop,
      body: Semantics(
        container: true,
        label: t.appName,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, constraints) => CustomPaint(
                    painter: _SkyPainter(
                      size: Size(constraints.maxWidth, constraints.maxHeight),
                    ),
                  ),
                ),
              ),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 128,
                      height: 128,
                      child: CustomPaint(painter: _BrandMarkPainter()),
                    ),
                    const SizedBox(height: 28),
                    Text(
                      t.appName,
                      style: const TextStyle(
                        color: _paper,
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      t.tagline,
                      style: TextStyle(
                        color: _gold.withValues(alpha: 0.9),
                        fontSize: 14,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 56,
                child: Center(child: progress),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 夜空渐变 + 确定性星点（复用星光开场的布局函数，保证同一画布稳定）。
class _SkyPainter extends CustomPainter {
  const _SkyPainter({required this.size});

  final Size size;

  @override
  void paint(Canvas canvas, Size _) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[_skyTop, _skyBottom],
          stops: <double>[0, 1],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.7),
          radius: 1.0,
          colors: <Color>[Color(0x33312A6B), Color(0x00000000)],
        ).createShader(rect),
    );
    for (final star in splashStarPositions(14, size, seed: 7)) {
      canvas.drawCircle(
        star,
        1.6,
        Paint()..color = _paper.withValues(alpha: 0.35),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SkyPainter old) => old.size != size;
}

/// 品牌标记：圆角深蓝底 + 纸白双页 + 金色主/副星（对应 app-icon.svg 造型）。
class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final radius = size.shortestSide * 0.22;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[_skyTop, _skyBottom],
        ).createShader(rect),
    );

    final unit = size.shortestSide / 100;
    // 书页：左右双页，中间竖缝露出底色作书脊。
    final pageTop = 44 * unit;
    final pageH = 36 * unit;
    final pageW = 25 * unit;
    final cx = size.width / 2;
    final pagePaint = Paint()..color = _paper;
    final corner = Radius.circular(2 * unit);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - 2 * unit - pageW, pageTop, pageW, pageH),
        corner,
      ),
      pagePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx + 2 * unit, pageTop, pageW, pageH),
        corner,
      ),
      pagePaint,
    );

    _sparkle(canvas, Offset(cx, 31 * unit), 12 * unit, _gold);
    _sparkle(canvas, Offset(cx + 22 * unit, 21 * unit), 5 * unit,
        _gold.withValues(alpha: 0.62));
  }

  /// 四角星：腰身最细处靠近中心，形状贴近品牌图标。
  void _sparkle(Canvas canvas, Offset c, double r, Color color) {
    final k = r * 0.16;
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx + k, c.dy - k, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx + k, c.dy + k, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx - k, c.dy + k, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx - k, c.dy - k, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _BrandMarkPainter old) => false;
}
