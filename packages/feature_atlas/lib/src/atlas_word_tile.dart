import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// feature_atlas 本地词卡：与 ui_kit WordTile 视觉一致，但有两点增强：
/// - 缩略图按显示尺寸 × devicePixelRatio 解码（memCacheWidth），
///   避免 7000+ 张原图按原始分辨率解码驻留内存；
/// - 整卡自带 `<word> · <zh>` 的按钮语义。
/// ui_kit 的 WordTile 供其他模块继续使用，本包不修改它。
class AtlasWordTile extends StatelessWidget {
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

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return Semantics(
      button: true,
      label: '${ref.word} · ${ref.zh}',
      excludeSemantics: true,
      onTap: onTap,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: CachedNetworkImage(
                    imageUrl: RemoteAtlasSource.imageUrlStatic(
                      ref.id,
                      thumb: true,
                    ),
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
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ref.word,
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
    );
  }
}
