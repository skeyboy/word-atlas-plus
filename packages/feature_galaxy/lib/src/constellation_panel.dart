/// 话题星座面板（GAL-04）与 GalaxyState → 星座纯逻辑的适配层。
library;

import 'package:flutter/material.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'constellation.dart';
import 'constellation_poster_layout.dart';
import 'galaxy_controller.dart';

export 'constellation.dart' show Constellation, buildConstellations, litCountOf;
export 'constellation_poster_layout.dart' show PosterStarInput, posterLayout;

/// 从 [GalaxyState] 构建星座列表（话题名取 TopicStat.label）。
List<Constellation> constellationsFromState(GalaxyState state) =>
    buildConstellations(
      stars: state.stars
          .map(
            (s) => ConstellationStar(
              topic: s.topic,
              learned: s.status != StarStatus.dust,
            ),
          )
          .toList(),
      topicNames: state.topics.map((t) => t.label).toList(),
    );

/// 某话题参与海报绘制的星点输入（归一化坐标 + 是否已学）。
List<PosterStarInput> posterStarsForTopic(GalaxyState state, int topic) => state
    .stars
    .where((s) => s.topic == topic)
    .map(
      (s) =>
          PosterStarInput(x: s.x, y: s.y, learned: s.status != StarStatus.dust),
    )
    .toList();

/// 「话题星座」可折叠面板：标题 + 点亮进度 + 横向滚动星座卡片。
///
/// 星座数量多于屏幕宽度时，卡片条必须能左右滑动；滚动条与「左右滑动」
/// 提示同时给出可滚动的视觉线索，避免右侧卡片被误认为不存在。
class ConstellationPanel extends StatefulWidget {
  const ConstellationPanel({
    super.key,
    required this.constellations,
    required this.expanded,
    required this.highlighted,
    required this.onToggle,
    this.onShare,
  });

  final List<Constellation> constellations;

  /// 是否展开（状态由宿主页保存，不持久化）。
  final bool expanded;

  /// HUD 入口点击后的短暂高亮。
  final bool highlighted;
  final VoidCallback onToggle;

  /// 分享某座海报；null 时按钮禁用（分享进行中）。
  final ValueChanged<Constellation>? onShare;

  @override
  State<ConstellationPanel> createState() => _ConstellationPanelState();
}

class _ConstellationPanelState extends State<ConstellationPanel> {
  /// 横向卡片条共用控制器：供 Scrollbar 显示滑块、测试断言可滚动。
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final theme = Theme.of(context);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final constellations = widget.constellations;
    final lit = litCountOf(constellations);
    final progress = t.galaxy.constellationProgress
        .replaceAll('{x}', '$lit')
        .replaceAll('{n}', '${constellations.length}');

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: widget.highlighted
              ? theme.colorScheme.primary
              : theme.colorScheme.outlineVariant,
          width: widget.highlighted ? 1.6 : 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: widget.onToggle,
            child: Semantics(
              button: true,
              label: widget.expanded
                  ? t.galaxy.constellationCollapse
                  : t.galaxy.constellation,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                child: Row(
                  children: [
                    Icon(
                      Icons.auto_awesome,
                      size: 18,
                      color: AppPalette.of(context).accentText,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      t.galaxy.constellation,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        progress,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(
                      widget.expanded ? Icons.expand_less : Icons.expand_more,
                      size: 20,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
          // 减少动态效果时不做展开动画（时长归零）。
          AnimatedSize(
            duration: disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: widget.expanded
                ? _buildBody(context, t, theme)
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, Translations t, ThemeData theme) {
    final constellations = widget.constellations;
    if (constellations.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.galaxy.constellationHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (constellations.length > 1) ...[
            const SizedBox(height: 2),
            Row(
              children: [
                Icon(
                  Icons.compare_arrows_rounded,
                  size: 13,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    t.galaxy.constellationSwipeHint,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              // 窄屏略收卡片宽度，让更多星座同屏可见；其余仍可左右滑动。
              final cardWidth = constraints.maxWidth < 420 ? 190.0 : 224.0;
              return SizedBox(
                height: 158,
                child: Scrollbar(
                  controller: _scroll,
                  thumbVisibility: true,
                  child: ListView.separated(
                    key: const PageStorageKey('constellation-card-strip'),
                    controller: _scroll,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.only(bottom: 8),
                    itemCount: constellations.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, i) => SizedBox(
                      width: cardWidth,
                      child: _ConstellationCard(
                        constellation: constellations[i],
                        onShare: widget.onShare,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ConstellationCard extends StatelessWidget {
  const _ConstellationCard({
    required this.constellation,
    required this.onShare,
  });

  final Constellation constellation;
  final ValueChanged<Constellation>? onShare;

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final theme = Theme.of(context);
    final c = constellation;
    final shareLabel = t.galaxy.constellationShare.replaceAll('{name}', c.name);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  c.name,
                  style: theme.textTheme.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _litBadge(context, t, theme),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${c.learned} / ${c.total}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              onPressed: onShare == null ? null : () => onShare!(c),
              icon: const Icon(Icons.image_outlined, size: 16),
              label: Text(
                shareLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _litBadge(BuildContext context, Translations t, ThemeData theme) {
    final lit = constellation.lit;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: lit
            ? AppPalette.of(context).accentSoft
            : theme.colorScheme.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        lit ? t.galaxy.constellationLit : t.galaxy.constellationUnlit,
        style: theme.textTheme.labelSmall?.copyWith(
          color: lit
              ? AppPalette.of(context).onAccentSoft
              : theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
