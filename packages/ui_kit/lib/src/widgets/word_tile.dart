import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';

import '../state/app_providers.dart';
import '../state/illus_style.dart';
import '../theme/app_theme.dart';

/// 紧凑词条卡片：图鉴列表与搜索结果共用。
/// 缩略图风格跟随 AppSettings.illus（经 [illusImageUrl] 统一取 URL）。
class WordTile extends ConsumerWidget {
  const WordTile({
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

  @override
  Widget build(BuildContext context, WidgetRef widgetRef) {
    // 字段 [ref] 是 WordRef，Riverpod 的 WidgetRef 参数改名避开撞名。
    final style = widgetRef.watch(appSettingsProvider.select((s) => s.illus));
    final classicIds = widgetRef.watch(classicIllusIdsProvider).value;
    final source = illusImageUrl(classicIds, ref.id, thumb: true, style: style);
    return Card(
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
                  imageUrl: source,
                  width: 56,
                  height: 56,
                  fit: BoxFit.cover,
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
                Icon(Icons.chevron_right, color: AppPalette.of(context).muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// 通用区块标题。
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// 统计卡片。
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.value,
    required this.label,
    this.color,
  });

  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        child: Column(
          children: [
            Text(
              value,
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(color: color),
            ),
            const SizedBox(height: 4),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
