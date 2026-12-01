/// Mini 星图：会话结尾 / 今日页的逐一点亮画布（GAL-05）。
///
/// 单个 AnimationController 驱动全部星点：每颗星按 [sessionGlowDelay]
/// 的 Interval 区间做 scale/opacity/glow 过渡；背景透明跟随主题。
/// 关闭动画（设置 / 系统减少动态效果 / animate=false）时一次性全亮。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'session_glow.dart';

/// 暗星 → 逐颗点亮：[ids] 为空时渲染空盒子。
class MiniGalaxy extends ConsumerStatefulWidget {
  const MiniGalaxy({
    super.key,
    required this.ids,
    this.height = 148,
    this.animate = true,
    this.onFinished,
  });

  /// 按点亮顺序排列的星点 id。
  final List<String> ids;

  /// 画布高度。
  final double height;

  /// 是否播放逐一点亮动画（false 时一次性全亮）。
  final bool animate;

  /// 全部点亮（或静态全亮）后回调。
  final VoidCallback? onFinished;

  @override
  ConsumerState<MiniGalaxy> createState() => _MiniGalaxyState();
}

class _MiniGalaxyState extends ConsumerState<MiniGalaxy>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _notified = false;
  int _sfxPlayed = 0;

  Duration get _totalDuration =>
      sessionGlowDelay(widget.ids.length - 1) + kSessionGlowFade;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _totalDuration)
      ..addListener(_onTick)
      ..addStatusListener(_onStatus);
  }

  @override
  void didUpdateWidget(covariant MiniGalaxy oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ids.length != oldWidget.ids.length) {
      _controller.duration = _totalDuration;
      _sfxPlayed = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final settings = ref.watch(appSettingsProvider);
    final disable = MediaQuery.disableAnimationsOf(context);
    final shouldAnimate = widget.animate && settings.starLit && !disable;
    if (!shouldAnimate) {
      // 关闭动画：直接全亮（关闭后一次性点亮）。
      _controller.stop();
      if (_controller.value < 1.0) {
        _controller.value = 1.0;
        _sfxPlayed = widget.ids.length;
      }
      _notifyFinished();
    } else if (_controller.value == 0.0 && !_controller.isAnimating) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onTick)
      ..removeStatusListener(_onStatus)
      ..dispose();
    super.dispose();
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _notifyFinished();
  }

  void _notifyFinished() {
    if (_notified) return;
    _notified = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onFinished?.call();
    });
  }

  /// 每颗星进入点亮区间时按设置播一次点击音（异常吞掉，不干扰动画）。
  void _onTick() {
    if (!ref.read(appSettingsProvider).sfx) return;
    final lit =
        litCountAt(_totalDuration * _controller.value, widget.ids.length);
    while (_sfxPlayed < lit) {
      _sfxPlayed++;
      try {
        SystemSound.play(SystemSoundType.click);
      } catch (_) {
        break;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    if (widget.ids.isEmpty) return const SizedBox.shrink();
    return Semantics(
      label: t.galaxy.sessionCount.replaceAll('{n}', '${widget.ids.length}'),
      child: SizedBox(
        height: widget.height,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => CustomPaint(
            painter: _MiniGalaxyPainter(
              ids: widget.ids,
              progress: _controller.value,
              unlitColor:
                  Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.28),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniGalaxyPainter extends CustomPainter {
  _MiniGalaxyPainter({
    required this.ids,
    required this.progress,
    required this.unlitColor,
  });

  final List<String> ids;
  final double progress;
  final Color unlitColor;

  /// 第 [i] 颗星的过渡进度（0..1，经 easeOutBack 弹出）。
  double _starT(int i) {
    final startUs = sessionGlowDelay(i).inMicroseconds;
    final endUs = (sessionGlowDelay(i) + kSessionGlowFade).inMicroseconds;
    final raw = ((progress * _total.inMicroseconds - startUs) /
            math.max(1, endUs - startUs))
        .clamp(0.0, 1.0);
    return Curves.easeOutBack.transform(raw);
  }

  Duration get _total => sessionGlowDelay(ids.length - 1) + kSessionGlowFade;

  @override
  void paint(Canvas canvas, Size size) {
    final glow = Paint()
      ..color = AppColors.gold.withValues(alpha: 0.28)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    final core = Paint()..color = AppColors.goldSoft;
    final dot = Paint()..color = unlitColor;
    for (var i = 0; i < ids.length; i++) {
      final offset = miniStarOffset(ids[i], i, ids.length, size);
      // 未点亮：低饱和暗点常驻。
      canvas.drawCircle(offset, 1.6, dot);
      final t = _starT(i);
      if (t <= 0) continue;
      final r = t.clamp(0.0, 1.0);
      canvas.drawCircle(offset, 9.0 * r, glow);
      canvas.drawCircle(offset, 3.0 * r, core);
      canvas.drawCircle(offset, 1.1 * r, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _MiniGalaxyPainter old) =>
      old.ids != ids || old.progress != progress || old.unlitColor != unlitColor;
}
