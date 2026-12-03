import 'package:flutter/material.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import '../topic_tiles.dart';

/// 话题磁贴卡：逐话题双进度（已学 / 掌握），尾部一张星图入口。
///
/// 点击磁贴跳图鉴对应话题，点击入口卡进星图视图。
class TopicTilesCard extends StatelessWidget {
  const TopicTilesCard({
    super.key,
    required this.tiles,
    required this.onTopicTap,
    required this.onGalaxyTap,
  });

  final List<TopicTileStat> tiles;

  /// 话题键（`AtlasInfo.topics[i][0]`）。
  final ValueChanged<String> onTopicTap;

  final VoidCallback? onGalaxyTap;

  @override
  Widget build(BuildContext context) {
    if (tiles.isEmpty) return const SizedBox.shrink();
    final t = Translations.of(context);
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(title: t.today.topicTiles),
          Text(t.today.topicTilesHint, style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tile in tiles)
                _Tile(stat: tile, onTap: () => onTopicTap(tile.key)),
            ],
          ),
          if (onGalaxyTap != null) ...[
            const SizedBox(height: 14),
            _GalaxyEntry(onTap: onGalaxyTap!),
          ],
        ],
      ),
    );
  }
}

/// 单个话题磁贴：标签 + 已学/总数 + 掌握小标。
class _Tile extends StatelessWidget {
  const _Tile({required this.stat, required this.onTap});

  final TopicTileStat stat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final ratio = stat.total == 0 ? 0.0 : stat.seen / stat.total;
    final empty = stat.total == 0;

    return Semantics(
      button: true,
      label: '${stat.label} ${t.today.routeSeen} ${stat.seen}/${stat.total}',
      excludeSemantics: true,
      child: Material(
        color: theme.colorScheme.surface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            width: 112,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: theme.colorScheme.outline.withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  stat.label,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: empty ? AppPalette.of(context).muted : null,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '${stat.seen}/${stat.total}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                  maxLines: 1,
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: ratio.clamp(0.0, 1.0),
                    minHeight: 3,
                    backgroundColor: theme.colorScheme.outline.withValues(
                      alpha: 0.22,
                    ),
                    color: accent,
                  ),
                ),
                if (stat.mastered > 0) ...[
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 11,
                        color: AppPalette.of(context).accentText,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '${stat.mastered}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 10,
                          color: AppPalette.of(context).accentText,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 星图入口：整行可点，金色强调。
class _GalaxyEntry extends StatelessWidget {
  const _GalaxyEntry({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final theme = Theme.of(context);

    return Semantics(
      button: true,
      label: '${t.atlas.viewGalaxy}，${t.galaxy.hint}',
      excludeSemantics: true,
      child: Material(
        color: AppPalette.of(context).accentSoft,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppPalette.of(context).accent.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 20,
                  color: AppPalette.of(context).accentText,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.atlas.viewGalaxy,
                        style: theme.textTheme.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        t.galaxy.hint,
                        style: theme.textTheme.bodySmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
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
