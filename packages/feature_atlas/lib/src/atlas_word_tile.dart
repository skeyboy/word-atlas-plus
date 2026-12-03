import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// feature_atlas 本地词卡：与 ui_kit WordTile 视觉一致，但有两点增强：
/// - 缩略图按显示尺寸 × devicePixelRatio 解码（memCacheWidth），
///   避免 7000+ 张原图按原始分辨率解码驻留内存；
/// - 整卡自带 `<word> · <zh>` 的按钮语义。
/// 缩略图风格跟随 AppSettings.illus（经 [illusImageUrl] 统一取 URL）。
class AtlasWordTile extends ConsumerWidget {
  const AtlasWordTile({
    super.key,
    required this.ref,
    required this.topicLabel,
    required this.levelLabel,
    this.onTap,
    this.isMastered = false,
  });

  final WordRef ref;
  final String topicLabel;
  final String levelLabel;
  final VoidCallback? onTap;
  final bool isMastered;

  static const double _thumbSize = 56;

  /// 网格单元最小高度：按主题行高 × 文字缩放计算，替换写死的 92。
  ///
  /// 与卡片内部结构一一对应：上下 padding 24 + 行距 3/5 共 8 + 词形
  /// （titleMedium）+ 两行 bodySmall（释义、级别·话题），外加 4px 余量。
  /// 系统字体放大（textScale > 1）时行高随之放大，写死的高度会溢出；
  /// 主题未定义行高的样式（如 titleMedium）按 1.5 兜底——CJK 字体行高
  /// 普遍不低于此，保证桌面端也不会贴边。
  static double gridMainAxisExtent(TextScaler scaler, TextTheme textTheme) {
    double lineHeight(TextStyle? style, double fallback) =>
        scaler.scale(style != null && style.height != null && style.fontSize != null
            ? style.fontSize! * style.height!
            : fallback);
    final title = lineHeight(textTheme.titleMedium, 17 * 1.5);
    final body = lineHeight(textTheme.bodySmall, 12 * 1.5);
    return (24 + 3 + 5 + title + body * 2 + 4).ceilToDouble();
  }

  @override
  Widget build(BuildContext context, WidgetRef widgetRef) {
    // 字段 [ref] 是 WordRef，Riverpod 的 WidgetRef 参数改名避开撞名。
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final style = widgetRef.watch(appSettingsProvider.select((s) => s.illus));
    final classicIds = widgetRef.watch(classicIllusIdsProvider).value;
    final thumbUrl = illusImageUrl(
      classicIds,
      ref.id,
      thumb: true,
      style: style,
    );
    return Semantics(
      button: true,
      label: '${ref.word} · ${ref.zh}',
      excludeSemantics: true,
      onTap: onTap,
      // 高度自适应：网格单元（mainAxisExtent 固定）给的是有限高度约束，
      // Card 默认 4px 外边距会吃掉 8px 高度预算，导致内容溢出（实测溢出
      // 恰好 4px）；列表视图高度无界，保留默认边距维持卡片间距。
      child: LayoutBuilder(
        builder: (context, constraints) => Card(
          clipBehavior: Clip.antiAlias,
          margin: constraints.maxHeight.isFinite ? EdgeInsets.zero : null,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: CachedNetworkImage(
                      imageUrl: thumbUrl,
                      width: _thumbSize,
                      height: _thumbSize,
                      fit: BoxFit.cover,
                      // 仅按实际显示尺寸解码：56 逻辑像素 × dpr。
                      memCacheWidth: (_thumbSize * dpr).round(),
                      placeholder: (_, __) =>
                          Container(color: AppPalette.of(context).border),
                      errorWidget: (_, __, ___) => Container(
                        color: AppPalette.of(context).accentSoft,
                        child: Icon(
                          Icons.auto_stories,
                          color: AppPalette.of(context).onAccentSoft,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ref.word,
                          // 网格单元高度固定，长词形不允许换行撑高卡片。
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          ref.zh,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '$levelLabel · $topicLabel',
                          // 话题名可能很长；换行会在固定高度的网格单元里溢出。
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (isMastered)
                    Icon(
                      Icons.auto_awesome,
                      color: AppPalette.of(context).accentText,
                      size: 18,
                    )
                  else
                    Icon(
                      Icons.chevron_right,
                      color: AppPalette.of(context).muted,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
