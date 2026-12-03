import 'dart:ui' show lerpDouble;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'word_detail_content.dart';
import 'word_morph_geometry.dart';

export 'word_morph_geometry.dart';

/// 网格词卡 → 详情面板的 morph 转场入口。
/// 路由遮罩（黑色 54% 透明度）随路由动画淡入，点击面板外区域即关闭；
/// 系统返回键同样正常 pop。
Future<void> showWordMorph(
  BuildContext context, {
  required String id,
  required Rect from,
  required String imageUrl,
}) {
  return Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black54,
      barrierDismissible: true,
      transitionDuration: const Duration(milliseconds: 300),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, __, ___) =>
          _WordMorphPanel(id: id, from: from, imageUrl: imageUrl),
      transitionsBuilder: (_, animation, __, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

/// morph 详情面板：插画从卡片位置 FLIP 放大到头部目标矩形，
/// 正文面板自底部轻微上移并在 t>0.55 后淡入；t=1 时移除 overlay，
/// 由面板内同位置、同 URL、同尺寸的头部图接管，保证交接无闪烁。
class _WordMorphPanel extends StatefulWidget {
  const _WordMorphPanel({
    required this.id,
    required this.from,
    required this.imageUrl,
  });

  final String id;
  final Rect from;
  final String imageUrl;

  @override
  State<_WordMorphPanel> createState() => _WordMorphPanelState();
}

class _WordMorphPanelState extends State<_WordMorphPanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  )..forward();

  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );

  final ScrollController _scrollController = ScrollController();

  /// t=1 后移除飞行 overlay，由面板头部图接管。
  bool _showOverlay = true;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _showOverlay) {
      setState(() => _showOverlay = false);
    }
  }

  @override
  void dispose() {
    _controller
      ..removeStatusListener(_onStatus)
      ..dispose();
    _curve.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final target = morphImageRect(media.size, topInset: media.padding.top);
    final t = _curve.value;
    final panelTop = target.top;
    final panelHeight = media.size.height - panelTop - 24;
    // 正文面板：t>0.55 后淡入，同时自底部 40px 上移归位。
    final panelOpacity = ((t - 0.55) / 0.45).clamp(0.0, 1.0);
    final panelOffset = Offset(0, (1 - t) * 40);

    return Stack(
      children: [
        // 正文面板：顶部插画精确占据 [target]，下方为可滚动正文。
        Positioned(
          left: target.left,
          top: panelTop,
          width: target.width,
          height: panelHeight,
          child: Transform.translate(
            offset: panelOffset,
            child: Opacity(
              opacity: panelOpacity,
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                elevation: 8,
                child: Column(
                  children: [
                    Stack(
                      children: [
                        _MorphImage(
                          imageUrl: widget.imageUrl,
                          height: target.height,
                          radius: 0,
                        ),
                        Positioned(
                          top: 4,
                          right: 4,
                          child: IconButton(
                            tooltip: MaterialLocalizations.of(
                              context,
                            ).closeButtonTooltip,
                            icon: const Icon(Icons.close),
                            // 图片底色不可控，加半透明深色底盘保证关闭按钮可读。
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.black54,
                            ),
                            color: Colors.white,
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ),
                      ],
                    ),
                    Expanded(
                      child: WordDetailContent(
                        id: widget.id,
                        controller: _scrollController,
                        showImage: false,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        // 飞行中的插画 overlay：卡片缩略图 → 详情头部。
        if (_showOverlay)
          Positioned.fromRect(
            rect: morphRect(widget.from, target, t),
            child: _MorphImage(
              imageUrl: widget.imageUrl,
              height: null,
              radius: lerpDouble(12, 16, t)!,
            ),
          ),
      ],
    );
  }
}

/// 共用插画：morph 全程同 URL，缓存命中后交接无缝。
/// `fadeInDuration: Duration.zero` 避免动画中出现二次淡入；
/// `useOldImageOnUrlChange` 防 URL 更新时闪白。
class _MorphImage extends StatelessWidget {
  const _MorphImage({
    required this.imageUrl,
    required this.radius,
    this.height,
  });

  final String imageUrl;

  /// null 表示撑满父级（overlay 按 morphRect 定位）。
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final image = CachedNetworkImage(
      imageUrl: imageUrl,
      width: double.infinity,
      height: height,
      fit: BoxFit.cover,
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      useOldImageOnUrlChange: true,
      placeholder: (_, __) => Container(color: AppPalette.of(context).card),
      errorWidget: (_, __, ___) => Container(
        color: AppPalette.of(context).card,
        child: Icon(Icons.auto_stories, color: AppPalette.of(context).muted),
      ),
    );
    if (radius <= 0) return image;
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: image);
  }
}
