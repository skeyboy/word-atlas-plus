import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'word_image.dart';

/// 「经典插画」呈现矩阵：同一张资源降饱和（s = 0.30）+ 提对比（c = 1.12）。
///
/// 服务端实测没有第二套插画资源（`atlas/classic|img-classic|illus|alt/*.webp`
/// 均 404，只有 `img/` 与 `thumb/`），因此 classic = atlas 原图的过滤呈现，
/// 不额外请求图片、不扩展 `AtlasSource.imageUrl` 端口。
///
/// 矩阵推导（行和为 1.12，offset 把对比锚定在中灰 0.5）：
/// 饱和度行（s=0.30，基准亮度系数 0.213/0.715/0.072）：
///   R: [0.4461, 0.5005, 0.0504]  G: [0.1491, 0.9511, 0.0504]
///   B: [0.1491, 0.5005, 0.3081]
/// 每行乘对比系数 c=1.12，offset = 0.5 - 0.5×1.12 = -0.06。
const ColorFilter classicIllusColorFilter = ColorFilter.matrix(<double>[
  0.499632, 0.56056, 0.056448, 0, -0.06, //
  0.166992, 1.065232, 0.056448, 0, -0.06, //
  0.166992, 0.56056, 0.345072, 0, -0.06, //
  0, 0, 0, 1, 0,
]);

/// 插画风格取值，对应 [AppSettings.illus]：atlas 新版（原图）/ classic 经典
/// （降饱和矩阵）。
const String kIllusAtlas = 'atlas';
const String kIllusClassic = 'classic';

/// 词卡插画：`contain` 修复裁切 + 容器内右下角的双风格切换。
///
/// 点击切换按钮会写 `AppSettings.illus`（经 progressStoreProvider 持久化）
/// 并刷新 `appSettingsProvider`，词卡立即生效，与设置页「插画风格」共用
/// 同一存储字段；feature_atlas 不依赖 feature_me，走等价的设置写入路径。
class WordIllusImage extends ConsumerWidget {
  const WordIllusImage({
    super.key,
    required this.fullUrl,
    this.thumbUrl,
    this.height = 200,
    this.radius = 16,
    this.providerFactory = defaultWordImageProviderFactory,
  });

  /// 大图 URL（`entry.media?.img` 或 `AtlasSource.imageUrl(id)`）。
  final String fullUrl;

  /// 缩略图 URL（与 [fullUrl] 同源时传 `imageUrl(id, thumb: true)`）。
  final String? thumbUrl;

  final double height;
  final double radius;
  final WordImageProviderFactory providerFactory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final palette = AppPalette.of(context);
    final style = ref.watch(appSettingsProvider.select((s) => s.illus));
    final isClassic = style == kIllusClassic;
    final filter = isClassic ? classicIllusColorFilter : null;

    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: WordImage(
              thumbUrl: thumbUrl ?? fullUrl,
              fullUrl: thumbUrl == null ? null : fullUrl,
              height: height,
              // 插画是完整构图，contain 才不裁切；留白用主题底色填充，
              // 不露刺眼白块。
              fit: BoxFit.contain,
              colorFilter: filter,
              placeholderColor: palette.card,
              providerFactory: providerFactory,
            ),
          ),
          Positioned(
            right: 10,
            bottom: 10,
            child: _StyleToggle(
              isClassic: isClassic,
              label: isClassic ? t.me.illusAtlas : t.me.illusClassic,
              onTap: () => _toggle(ref, isClassic: isClassic),
            ),
          ),
        ],
      ),
    );
  }

  /// 切换插画风格并持久化：写 ProgressStore 后失效 appSettingsProvider，
  /// 本组件与设置页立即读到新值。
  Future<void> _toggle(
    WidgetRef ref, {
    required bool isClassic,
  }) async {
    final store = ref.read(progressStoreProvider);
    final next = isClassic ? kIllusAtlas : kIllusClassic;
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
