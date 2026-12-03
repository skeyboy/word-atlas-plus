import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// 图片 provider 工厂：默认走 CachedNetworkImageProvider，
/// 测试可注入 MemoryImage 等本地 provider，不依赖真实网络。
typedef WordImageProviderFactory =
    ImageProvider<Object> Function(String url, {int? memCacheWidth});

/// 默认工厂：`memCacheWidth` 交给 provider 层做解码限宽，
/// 避免 7000+ 张图按原始分辨率驻留内存。
const WordImageProviderFactory defaultWordImageProviderFactory =
    _cachedNetworkImageFactory;

ImageProvider<Object> _cachedNetworkImageFactory(
  String url, {
  int? memCacheWidth,
}) => CachedNetworkImageProvider(url, maxWidth: memCacheWidth);

/// 渐进式图片：缩略图立刻显示，大图加载完成后淡入替换。
///
/// - 缩略图按显示尺寸 × devicePixelRatio 限宽解码（[defaultWordImageProviderFactory]）；
/// - 大图完成后以 [fadeInDuration]（默认 200ms）淡入，全程缩略图垫底，
///   不闪白、不跳尺寸；
/// - 大图加载失败时保留缩略图，不抛异常。
class WordImage extends StatefulWidget {
  const WordImage({
    super.key,
    required this.thumbUrl,
    this.fullUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.colorFilter,
    this.placeholderColor,
    this.fadeInDuration = const Duration(milliseconds: 200),
    this.providerFactory = defaultWordImageProviderFactory,
  });

  /// 缩略图 URL，立即可见；通常等于 `AtlasSource.imageUrl(id, thumb: true)`。
  final String thumbUrl;

  /// 大图 URL；为 null 时只显示缩略图。
  final String? fullUrl;

  final double? width;
  final double? height;
  final BoxFit fit;

  /// 可选颜色过滤（如「经典插画」的降饱和矩阵）。
  final ColorFilter? colorFilter;

  /// 加载期间的底色；不传时透明。
  final Color? placeholderColor;

  final Duration fadeInDuration;
  final WordImageProviderFactory providerFactory;

  @override
  State<WordImage> createState() => _WordImageState();
}

class _WordImageState extends State<WordImage> {
  ImageStream? _fullStream;
  ImageStreamListener? _fullListener;
  bool _fullReady = false;
  bool _fullFailed = false;
  ImageProvider<Object>? _fullProvider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _subscribeFull();
  }

  @override
  void didUpdateWidget(WordImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fullUrl != widget.fullUrl) {
      _unsubscribe();
      _fullReady = false;
      _fullFailed = false;
      _subscribeFull();
    }
  }

  @override
  void dispose() {
    _unsubscribe();
    super.dispose();
  }

  void _subscribeFull() {
    final url = widget.fullUrl;
    if (url == null || _fullStream != null) return;
    final provider = widget.providerFactory(url);
    _fullProvider = provider;
    final listener = ImageStreamListener(
      (info, syncCall) {
        if (!mounted || _fullReady) return;
        _markFullReady(syncCall);
      },
      onError: (Object error, StackTrace? stack) {
        if (!mounted || _fullReady) return;
        // 大图失败：保留缩略图，不抛异常、不进入替换流程。
        setState(() => _fullFailed = true);
      },
    );
    _fullListener = listener;
    _fullStream = provider.resolve(createLocalImageConfiguration(context));
    _fullStream!.addListener(listener);
  }

  /// 标记大图就绪；同步回调（如 MemoryImage）发生在 build 阶段，
  /// 推迟到帧末再 setState。
  void _markFullReady(bool syncCall) {
    if (syncCall) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_fullReady) setState(() => _fullReady = true);
      });
    } else {
      setState(() => _fullReady = true);
    }
  }

  void _unsubscribe() {
    final stream = _fullStream;
    final listener = _fullListener;
    if (stream != null && listener != null) stream.removeListener(listener);
    _fullStream = null;
    _fullListener = null;
    _fullProvider = null;
  }

  /// 可选颜色过滤包装：`Image` 不接收裸 ColorFilter，需套一层 ColorFiltered。
  Widget _filtered(Widget image) => widget.colorFilter == null
      ? image
      : ColorFiltered(colorFilter: widget.colorFilter!, child: image);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final displayWidth = widget.width ?? constraints.maxWidth;
        final memCacheWidth = displayWidth.isFinite && displayWidth > 0
            ? (displayWidth * dpr).round()
            : null;
        return SizedBox(
          width: widget.width,
          height: widget.height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (widget.placeholderColor != null)
                ColoredBox(color: widget.placeholderColor!),
              _filtered(
                Image(
                  key: const ValueKey('word-image-thumb'),
                  image: widget.providerFactory(
                    widget.thumbUrl,
                    memCacheWidth: memCacheWidth,
                  ),
                  fit: widget.fit,
                  gaplessPlayback: true,
                ),
              ),
              if (_fullReady && !_fullFailed && _fullProvider != null)
                IgnorePointer(
                  child: TweenAnimationBuilder<double>(
                    key: const ValueKey('word-image-full'),
                    tween: Tween(begin: 0, end: 1),
                    duration: widget.fadeInDuration,
                    builder: (context, opacity, child) => Opacity(
                      opacity: opacity,
                      child: child,
                    ),
                    child: _filtered(
                      Image(
                        image: _fullProvider!,
                        fit: widget.fit,
                        gaplessPlayback: true,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
