/// 会话结尾卡片（GAL-05）：今日点亮的星 + 跳转星图入口。
library;

import 'package:flutter/material.dart';
import 'package:word_atlas_localization/localization.dart';

import 'mini_galaxy.dart';

/// 完成页 / 今日页的「今日点亮」卡片。
///
/// - [ids] 非空：标题 + 计数 + 提示 + [MiniGalaxy] + 「在图鉴中查看星图」；
/// - [ids] 为空：只显示一句「今天还没有新点亮的星」，不画画布。
class SessionGlowCard extends StatelessWidget {
  const SessionGlowCard({
    super.key,
    required this.ids,
    this.onOpenGalaxy,
    this.animate = true,
  });

  /// 按点亮顺序排列的星点 id（见 sessionStarIds）。
  final List<String> ids;

  /// 「在图鉴中查看星图」回调。
  final VoidCallback? onOpenGalaxy;

  /// 是否播放逐一点亮动画。
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final theme = Theme.of(context);
    if (ids.isEmpty) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.auto_awesome_outlined),
          title: Text(t.galaxy.sessionEmpty),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t.galaxy.sessionTitle, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              t.galaxy.sessionCount.replaceAll('{n}', '${ids.length}'),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            MiniGalaxy(ids: ids, animate: animate),
            const SizedBox(height: 8),
            Text(
              t.galaxy.sessionHint,
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: onOpenGalaxy,
                child: Text(t.galaxy.openAtlas),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
