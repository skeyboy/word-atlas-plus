import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_localization/localization.dart';

import '../state/app_providers.dart';
import 'starlight_splash_logic.dart';

/// 星光开场（TL-26）：每天第一次进入今日页时，在内容之上铺一层星点夜空。
///
/// 用法（宿主只需包一层，无需改路由）：
/// ```dart
/// StarlightSplashGate(
///   onStarTap: (i) => showTodayWordSheet(i), // 可选，见下
///   child: TodayBody(),
/// )
/// ```
/// 展示条件由 `shouldShowSplash` 决定（`settings.splash` 开关 + 当天未展示）。
/// 需求宿主把本组件放在**有界尺寸**的位置（Scaffold body / 今日内容根节点）；
/// 覆盖层铺满宿主给它的区域，Stack 内的 child 保持原有元素位置，不会重建。
///
/// `onStarTap` 收到 0 基星点序号。数据接入由宿主完成，推荐做法：
/// 读今日词列表（`todayWordsProvider` 一类），按
/// `index % words.length` 取词，再弹出释义 / 词卡详情；本组件只负责
/// 「第几颗被点了」这一事件与视觉反馈，不直接依赖词库。
///
/// 可选 [starLabels] 为该星点对应的文案（如计划词形）：hover 时在星点旁
/// 显示提示、点击气泡与无障碍标签也改用该文案；缺省 / 越界 / 空串回落
/// 「★ n」。宿主按与 `onStarTap` 相同的序号约定传入即可。
///
/// 关闭（轻触任意处 / 跳过按钮 / 逐颗点亮结束）后把当天日期写入
/// `AppSettings.splashDate` 并刷新 `appSettingsProvider`；关闭是幂等的，
/// 连点或动画与手势同时触发都只会落盘一次，当天不再弹出。
class StarlightSplashGate extends ConsumerStatefulWidget {
  const StarlightSplashGate({
    super.key,
    required this.child,
    this.onStarTap,
    this.starLabels,
  });

  final Widget child;

  /// 星点被点击（0 基序号）。宿主可据此展示当日词。
  final ValueChanged<int>? onStarTap;

  /// 每颗星的文案（按星点序号索引），通常是今日计划词形。
  ///
  /// 为空 / 越界 / 空串时该星点回落显示 `★ n`，见 [starLabel]。
  final List<String>? starLabels;

  @override
  ConsumerState<StarlightSplashGate> createState() => _StarlightSplashGateState();
}

class _StarlightSplashGateState extends ConsumerState<StarlightSplashGate> {
  /// 本次会话已关闭过：即使落盘还没完成也不再重复弹出。
  bool _closed = false;

  /// 当天布局种子：同一天内星点位置稳定，换天换布局。
  int _seedFor(DateTime now) => now.year * 372 + now.month * 31 + now.day;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final now = DateTime.now();
    final show = !_closed &&
        shouldShowSplash(
          enabled: settings.splash,
          splashDate: settings.splashDate,
          todayKey: todaySplashKey(now),
        );

    // 始终是 Stack：child 的元素位置固定在第 0 个，覆盖层出现 / 消失时
    // 不会重建今日页内容（避免播放动画期间整页重排）。
    return Stack(
      fit: StackFit.passthrough,
      children: [
        IgnorePointer(
          ignoring: show,
          child: ExcludeSemantics(excluding: show, child: widget.child),
        ),
        if (show)
          Positioned.fill(
            child: _SplashOverlay(
              seed: _seedFor(now),
              // 降低动态效果（或开屏开关关闭）时不播动画，静止全亮等用户点一下。
              reduceMotion: MediaQuery.disableAnimationsOf(context) ||
                  !settings.splash,
              onDismiss: _dismiss,
              onStarTap: widget.onStarTap,
              starLabels: widget.starLabels,
            ),
          ),
      ],
    );
  }

  /// 关闭并持久化。幂等：落盘前先置 [_closed]，重复调用直接返回。
  Future<void> _dismiss() async {
    if (_closed) return;
    setState(() => _closed = true);
    final todayKey = todaySplashKey(DateTime.now());
    try {
      final store = ref.read(progressStoreProvider);
      final settings = store.settings;
      if (settings.splashDate != todayKey) {
        await store.saveSettings(settings.copyWith(splashDate: todayKey));
      }
      if (!mounted) return;
      ref.invalidate(appSettingsProvider);
    } catch (_) {
      // 落盘失败不影响本次关闭；下次启动会再展示一次。
    }
  }
}

/// 夜空渐变（写死的深色背景，保证金色星点与白色文案的对比度）。
const Color _skyTop = Color(0xFF070B18);
const Color _skyMid = Color(0xFF141033);
const Color _skyBottom = Color(0xFF251A4A);

/// 星点命中框边长（≥ 28 逻辑像素，方便手指点中）。
const double _starHitSize = 44;

/// 单颗星星的视觉半径与光晕。
const double _starMaxRadius = 3.2;

/// 星点文案气泡的宽度范围：随词形长短自适应，超过上限单行省略。
const double _minBadgeWidth = 64;
const double _maxBadgeWidth = 200;

class _SplashOverlay extends StatefulWidget {
  const _SplashOverlay({
    required this.seed,
    required this.reduceMotion,
    required this.onDismiss,
    this.onStarTap,
    this.starLabels,
  });

  final int seed;
  final bool reduceMotion;
  final VoidCallback onDismiss;
  final ValueChanged<int>? onStarTap;
  final List<String>? starLabels;

  @override
  State<_SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<_SplashOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: kSplashRevealDuration,
    value: widget.reduceMotion ? 1 : 0,
  );

  /// 已通知宿主关闭，避免动画结束与点击同时触发两次。
  bool _notified = false;

  List<Offset> _stars = const <Offset>[];
  Size _size = Size.zero;
  int? _hovered;
  int? _active;

  @override
  void initState() {
    super.initState();
    if (!widget.reduceMotion) {
      _controller.addStatusListener(_onStatus);
      _controller.forward();
    }
  }

  void _onStatus(AnimationStatus status) {
    // 逐颗点亮自然结束（≤ 2.2s）也算一次展示，直接收起。
    if (status == AnimationStatus.completed) _close();
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_onStatus);
    _controller.dispose();
    super.dispose();
  }

  /// 星点数量随画布面积变化，限制在 8–18 颗之间。
  int _starCountFor(Size size) {
    final side = math.sqrt(size.width * size.height);
    return math.min(18, math.max(8, (side / 42).round()));
  }

  void _ensureLayout(Size size) {
    if (size == _size) return;
    _size = size;
    _stars = splashStarPositions(
      _starCountFor(size),
      size,
      seed: widget.seed,
    );
    _hovered = null;
    _active = null;
  }

  void _close() {
    if (_notified) return;
    _notified = true;
    widget.onDismiss();
  }

  void _tapStar(int index) {
    widget.onStarTap?.call(index);
    setState(() => _active = index);
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // 背景恒为深色夜空，正文取「在深色上可读」的浅色；不使用 onSurface
    // （浅色主题下它是近黑色，压在夜空上不可读）。气泡用主题卡片色。
    final onSky = ThemeData.estimateBrightnessForColor(_skyMid) ==
            Brightness.dark
        ? Colors.white
        : Colors.black87;

    return LayoutBuilder(
      builder: (context, constraints) {
        final media = MediaQuery.sizeOf(context);
        final size = Size(
          constraints.maxWidth.isFinite ? constraints.maxWidth : media.width,
          constraints.maxHeight.isFinite ? constraints.maxHeight : media.height,
        );
        _ensureLayout(size);

        return Semantics(
          container: true,
          label: t.today.splashHint,
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 背景 + 星点；点空白处关闭。
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _close,
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) => CustomPaint(
                      painter: _StarfieldPainter(
                        stars: _stars,
                        progress: _controller.value,
                        hovered: _hovered,
                        active: _active,
                      ),
                    ),
                  ),
                ),
                // 星点命中区：移动端点击、桌面 hover 高亮。
                for (var i = 0; i < _stars.length; i++)
                  Positioned(
                    left: _stars[i].dx - _starHitSize / 2,
                    top: _stars[i].dy - _starHitSize / 2,
                    width: _starHitSize,
                    height: _starHitSize,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      onEnter: (_) => setState(() => _hovered = i),
                      onExit: (_) => setState(() {
                        if (_hovered == i) _hovered = null;
                      }),
                      child: Semantics(
                        button: true,
                        label: starLabel(widget.starLabels, i),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _tapStar(i),
                        ),
                      ),
                    ),
                  ),
                // 桌面 hover：星点旁显示词形；点击气泡已在同一位置展示时省略。
                if (_hovered != null &&
                    _hovered! < _stars.length &&
                    _hovered != _active)
                  _starBadge(context, scheme, _hovered!, hover: true),
                // 点击气泡：有词形显示词形，否则回落「★ n」。
                if (_active != null && _active! < _stars.length)
                  _starBadge(context, scheme, _active!, hover: false),
                // 底部提示 + 跳过。
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 28,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 文字不吃手势：点提示语也算「轻触任意处」。
                      IgnorePointer(
                        child: Text(
                          t.today.splashHint,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: onSky.withValues(alpha: 0.92),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextButton(
                        onPressed: _close,
                        style: TextButton.styleFrom(
                          foregroundColor: onSky.withValues(alpha: 0.7),
                        ),
                        child: Text(t.today.splashSkip),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 星点文案气泡：`hover` 为桌面悬停提示（夜空上深色底 + 浅色字，无阴影），
  /// 否则为点击反馈（主题卡片色 + 阴影），两者位置一致，hover 后点击不会跳动。
  ///
  /// 文案取自 [starLabel]（词形优先，缺失时 `★ n`）；宽度按文本自适应，
  /// 超过 [_maxBadgeWidth] 单行省略，保证长词形也放得下且不溢出画布。
  Widget _starBadge(
    BuildContext context,
    ColorScheme scheme,
    int index, {
    required bool hover,
  }) {
    final theme = Theme.of(context);
    final star = _stars[index];
    final text = starLabel(widget.starLabels, index);
    final style = theme.textTheme.bodySmall?.copyWith(
      fontWeight: FontWeight.w700,
      color: hover ? Colors.white : scheme.onSurface,
    );
    final maxWidth = math.min(
      _maxBadgeWidth,
      math.max(_minBadgeWidth, _size.width - 16),
    );
    final width = math.min(
      maxWidth,
      math.max(_minBadgeWidth, _measureLabelWidth(context, text, style) + 22),
    );
    const height = 36.0;
    final left = math.min(
      math.max(star.dx - width / 2, 8.0),
      math.max(8.0, _size.width - width - 8),
    );
    final top = math.min(
      math.max(star.dy - height - 14, 8.0),
      math.max(8.0, _size.height - height - 8),
    );
    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: IgnorePointer(
        child: Material(
          color: hover
              ? const Color(0xE6141033)
              : scheme.surfaceContainerHighest,
          elevation: hover ? 0 : 3,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: hover
                ? BorderSide(color: Colors.white.withValues(alpha: 0.35))
                : BorderSide.none,
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                text,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: style,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 单行文本宽度（含无障碍字号缩放），用于把气泡宽度贴合词形长度。
  double _measureLabelWidth(
    BuildContext context,
    String text,
    TextStyle? style,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: 1,
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
    )..layout();
    return painter.width;
  }
}

/// 夜空渐变 + 逐颗点亮的金色星点。
class _StarfieldPainter extends CustomPainter {
  _StarfieldPainter({
    required this.stars,
    required this.progress,
    required this.hovered,
    required this.active,
  });

  final List<Offset> stars;

  /// 0 → 全暗，1 → 全部点亮。
  final double progress;
  final int? hovered;
  final int? active;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[_skyTop, _skyMid, _skyBottom],
          stops: <double>[0, 0.55, 1],
        ).createShader(rect),
    );
    // 左上角一点极淡的星云感，避免大面积纯色。
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.75),
          radius: 1.0,
          colors: <Color>[Color(0x33312A6B), Color(0x00000000)],
        ).createShader(rect),
    );

    for (var i = 0; i < stars.length; i++) {
      // 逐颗点亮：单颗起始时刻在前 55% 内均匀铺开，收尾在 2.2s 内完成。
      final start = stars.length <= 1 ? 0.0 : 0.55 * i / (stars.length - 1);
      final local = ((progress - start) / 0.45).clamp(0.0, 1.0);
      final lit = Curves.easeOutCubic.transform(local);
      final alpha = 0.10 + 0.90 * lit;
      final radius = 1.2 + ((i * 37) % 7) / 7.0 * (_starMaxRadius - 1.2);
      final position = stars[i];
      final isHovered = hovered == i;
      final isActive = active == i;
      final boost = isHovered || isActive ? 1.0 : 0.0;

      // 光晕
      canvas.drawCircle(
        position,
        radius * (2.2 + 1.4 * boost),
        Paint()
          ..color = const Color(0xFFE8B44A).withValues(alpha: alpha * 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      // 星芯
      canvas.drawCircle(
        position,
        radius * (1 + 0.25 * boost),
        Paint()
          ..color = Color.lerp(
            const Color(0xFFE8B44A),
            const Color(0xFFF6DFAE),
            lit,
          )!
              .withValues(alpha: alpha),
      );
      // 桌面 hover / 点击星的提示环
      if (isHovered || isActive) {
        canvas.drawCircle(
          position,
          radius + 9,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = isActive ? 1.6 : 1.0
            ..color = Colors.white.withValues(alpha: isActive ? 0.55 : 0.3),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_StarfieldPainter old) =>
      old.progress != progress ||
      old.hovered != hovered ||
      old.active != active ||
      !identical(old.stars, stars);
}
