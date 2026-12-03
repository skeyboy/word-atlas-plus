import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'word_image.dart';

/// 词卡插画：按容器比例填满（不拉伸、不露底色）+ 容器内右下角双风格切换。
///
/// 服务端两种风格插画实测全部为 512×512 正方形（atlas/classic 各抽样 6 张），
/// 因此容器取正方形、`BoxFit.cover` 填充：填满整个容器、零裁切、零变形；
/// 可用高度不足一个正方形（窄屏横屏）时高度钳到可用值、宽度随比例收窄，
/// 主体居中、裁切对称。背景底色仅在加载中/失败时可见。
///
/// 点击切换按钮写 `AppSettings.illus`（经 progressStoreProvider 持久化）
/// 并刷新 `appSettingsProvider`，与设置页「插画风格」共用同一字段；
/// feature_atlas 不依赖 feature_me，走等价的设置写入路径。
class WordIllusImage extends ConsumerWidget {
  const WordIllusImage({
    super.key,
    required this.id,
    this.mediaUrl,
    this.maxHeight,
    this.radius = 16,
    this.providerFactory = defaultWordImageProviderFactory,
  });

  /// 词条 id，用于拼插画 URL（atlas / classic 两套）。
  final String id;

  /// 词条自带媒体地址时直接使用（私有词库），没有 classic/缩略图概念。
  final String? mediaUrl;

  /// 可用高度上限：容器边长钳到 min(可用宽, [maxHeight])。
  final double? maxHeight;

  final double radius;
  final WordImageProviderFactory providerFactory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final palette = AppPalette.of(context);
    final style = ref.watch(appSettingsProvider.select((s) => s.illus));
    final classicIds = ref.watch(classicIllusIdsProvider).value;
    // 清单未就绪/不含该 id 时按 atlas 处理，不能 404；清单到货后本组件
    // 随 provider 自动重建，切到 classic URL。
    final useClassic =
        mediaUrl == null &&
        style == kIllusStyleClassic &&
        (classicIds?.contains(id) ?? false);
    // 与网格缩略图、查词弹窗、Today/Learn 共用同一 URL 入口，
    // 风格统一由 AppSettings.illus 决定。
    final fullUrl = mediaUrl ?? illusImageUrl(classicIds, id, style: style);
    final thumbUrl = mediaUrl == null
        ? illusImageUrl(classicIds, id, thumb: true, style: style)
        : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final maxH = maxHeight;
        // 窄屏横屏等高度不足时钳到可用高度，宽度随比例收窄并居中。
        final side =
            maxH != null && maxH.isFinite && maxH < width ? maxH : width;
        return Center(
          child: SizedBox(
            width: side,
            height: side,
            // 比例取 1：服务端两种风格插画实测全部 512×512 正方形
            // （atlas/classic 各抽样 6 张）；若未来出现非方形资源，
            // 改由解码后的固有尺寸驱动此值。
            child: AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(radius),
                    child: WordImage(
                      thumbUrl: thumbUrl ?? fullUrl,
                      fullUrl: thumbUrl == null ? null : fullUrl,
                      // cover + 同比例容器：填满整个容器、同比例下零裁切、
                      // 不拉伸变形。
                      fit: BoxFit.cover,
                      placeholderColor: palette.card,
                      providerFactory: providerFactory,
                    ),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: _StyleToggle(
                      isClassic: useClassic,
                      label: useClassic ? t.me.illusAtlas : t.me.illusClassic,
                      onTap: () => _toggle(ref, useClassic: useClassic),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// 切换插画风格并持久化：写 ProgressStore 后失效 appSettingsProvider，
  /// 本组件与设置页立即读到新值。
  Future<void> _toggle(
    WidgetRef ref, {
    required bool useClassic,
  }) async {
    final store = ref.read(progressStoreProvider);
    final next = useClassic ? kIllusStyleAtlas : kIllusStyleClassic;
    await store.saveSettings(store.settings.copyWith(illus: next));
    ref.invalidate(appSettingsProvider);
  }
}

/// 右下角切换按钮：小圆形半透明底，深浅插画上都可读。
class _StyleToggle extends StatelessWidget {
  const _StyleToggle({
    required this.isClassic,
    required this.label,
    required this.onTap,
  });

  final bool isClassic;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // tooltip / 语义标签展示「点按后将切换到的风格」。
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: Material(
          color: Colors.black.withValues(alpha: 0.45),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(
                isClassic ? Icons.auto_stories : Icons.style_outlined,
                size: 18,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
