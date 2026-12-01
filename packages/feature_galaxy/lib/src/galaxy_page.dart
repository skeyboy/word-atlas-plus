import 'dart:math';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart';
import 'package:word_atlas_feature_learn/feature_learn.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'galaxy_controller.dart';

@RoutePage()
class GalaxyPage extends ConsumerWidget {
  const GalaxyPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final async = ref.watch(galaxyControllerProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t.galaxy.title)),
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (s) => Column(
            children: [
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ContentWidth(
                  child: Row(
                    children: [
                      Expanded(
                        child: StatCard(
                          value: '${s.learned}',
                          label: t.me.learned,
                          color: AppColors.gold,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: StatCard(
                          value: '${s.mastered}',
                          label: t.me.mastered,
                          color: AppColors.success,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: StatCard(
                          value: '${(s.masteryRate * 100).round()}%',
                          label: t.me.accuracy,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: _GalaxyCanvas(
                  state: s,
                  onTopicTap: (topic) => _showTopic(context, ref, topic, s, t),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: ContentWidth(
                  child: Column(
                    children: [
                      Text(t.galaxy.hint, style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 6),
                      Text(
                        '${t.galaxy.learned.replaceAll('{n}', '${s.learned}')}'
                        '  ·  '
                        '${t.galaxy.mastered.replaceAll('{n}', '${s.mastered}')}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 点击星座：展示该话题统计，并可把该话题未学词送入学习会话。
  void _showTopic(
    BuildContext context,
    WidgetRef ref,
    TopicStat topic,
    GalaxyState state,
    Translations t,
  ) {
    final router = context.router;
    final words = state.stars.where((s) => s.topic == topic.index).toList();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: _topicColor(topic.index),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(topic.label, style: Theme.of(context).textTheme.titleMedium),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: StatCard(
                      value: '${topic.learned}/${topic.total}',
                      label: t.me.learned,
                      color: AppColors.gold,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: StatCard(
                      value: '${topic.mastered}',
                      label: t.me.mastered,
                      color: AppColors.success,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: topic.learnedRate, minHeight: 8),
              const SizedBox(height: 6),
              Text(
                '${(topic.masteredRate * 100).round()}%',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 18),
              if (words.isNotEmpty) ...[
                SectionHeader(title: topic.label),
                ...words.take(6).map(
                      (star) => ListTile(
                        dense: true,
                        leading: Icon(
                          switch (star.status) {
                            StarStatus.mastered => Icons.auto_awesome,
                            StarStatus.learning => Icons.star_half,
                            StarStatus.dust => Icons.star_border,
                          },
                          size: 18,
                          color: star.status == StarStatus.mastered
                              ? AppColors.gold
                              : _topicColor(topic.index),
                        ),
                        title: Text(star.word, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(star.zh, maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: const Icon(Icons.chevron_right, size: 16),
                        onTap: () => showWordDetail(sheetContext, star.id),
                      ),
                    ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: topic.pendingIds.isEmpty
                      ? null
                      : () {
                          ref
                              .read(pendingLearnIdsProvider.notifier)
                              .set(topic.pendingIds.join(','));
                          Navigator.of(sheetContext).pop();
                          router.pushPath('/learn');
                        },
                  icon: const Icon(Icons.play_arrow),
                  label: Text(topic.pendingIds.isEmpty ? t.today.empty : t.today.start),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 独立的有状态画布：用一个慢速循环动画驱动星光呼吸。
class _GalaxyCanvas extends StatefulWidget {
  const _GalaxyCanvas({required this.state, required this.onTopicTap});

  final GalaxyState state;
  final ValueChanged<TopicStat> onTopicTap;

  @override
  State<_GalaxyCanvas> createState() => _GalaxyCanvasState();
}

class _GalaxyCanvasState extends State<_GalaxyCanvas>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    return LayoutBuilder(
      builder: (context, constraints) => GestureDetector(
        onTapUp: (details) {
          final size = constraints.biggest;
          if (size.width <= 0 || size.height <= 0) return;
          final x = details.localPosition.dx / size.width;
          final y = details.localPosition.dy / size.height;

          TopicStat? hit;
          var best = 0.018;
          for (final topic in s.topics) {
            final d = pow(topic.cx - x, 2) + pow(topic.cy - y, 2);
            if (d < best) {
              best = d.toDouble();
              hit = topic;
            }
          }
          // 簇中心未命中时，退而找最近的星点并高亮其所属话题。
          if (hit == null) {
            Star? nearest;
            var near = 0.0009;
            for (final star in s.stars) {
              final d = pow(star.x - x, 2) + pow(star.y - y, 2);
              if (d < near) {
                near = d.toDouble();
                nearest = star;
              }
            }
            if (nearest != null && nearest.topic < s.topics.length) {
              hit = s.topics[nearest.topic];
            }
          }
          if (hit != null) widget.onTopicTap(hit);
        },
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => CustomPaint(
            painter: _GalaxyPainter(s, _controller.value),
            size: constraints.biggest,
          ),
        ),
      ),
    );
  }
}

class _GalaxyPainter extends CustomPainter {
  const _GalaxyPainter(this.state, this.phase);

  final GalaxyState state;

  /// 0..1 循环动画进度。
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          center: Alignment.center,
          radius: 0.9,
          colors: [const Color(0xFF1A2140), AppColors.night],
        ).createShader(Offset.zero & size),
    );

    // 远景星尘，位置固定不随动画漂移。
    final dust = Paint()..color = Colors.white.withValues(alpha: 0.22);
    for (var i = 0; i < 90; i++) {
      final x = (i * 97 % 1000) / 1000 * size.width;
      final y = (i * 331 % 1000) / 1000 * size.height;
      canvas.drawCircle(Offset(x, y), i % 7 == 0 ? 1.2 : 0.6, dust);
    }

    // 每个话题一团微弱光晕，暗示一个星座簇。
    for (final topic in state.topics) {
      final center = Offset(topic.cx * size.width, topic.cy * size.height);
      final glow = 0.05 + 0.03 * sin(phase * 2 * pi + topic.index);
      canvas.drawCircle(
        center,
        32,
        Paint()
          ..color = _topicColor(topic.index).withValues(alpha: glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24),
      );
    }

    // 星点：大小与亮度直接映射记忆状态。
    for (final star in state.stars) {
      final offset = Offset(star.x * size.width, star.y * size.height);
      final base = _topicColor(star.topic);
      final twinkle = 0.85 + 0.15 * sin(phase * 4 * pi + star.x * 37 + star.y * 53);
      switch (star.status) {
        case StarStatus.dust:
          canvas.drawCircle(
            offset,
            1.3 * twinkle,
            Paint()..color = base.withValues(alpha: 0.35 * twinkle),
          );
        case StarStatus.learning:
          canvas.drawCircle(
            offset,
            2.6 * twinkle,
            Paint()
              ..color = base.withValues(alpha: 0.92)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
          );
        case StarStatus.mastered:
          canvas.drawCircle(
            offset,
            5.4 * twinkle,
            Paint()
              ..color = AppColors.gold.withValues(alpha: 0.28 * twinkle)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
          );
          canvas.drawCircle(
            offset,
            3.0 * twinkle,
            Paint()..color = AppColors.goldSoft.withValues(alpha: 0.98),
          );
          canvas.drawCircle(offset, 1.1, Paint()..color = Colors.white);
      }
    }

    // 话题名标在簇中心下方。
    for (final topic in state.topics) {
      final center = Offset(topic.cx * size.width, topic.cy * size.height);
      final painter = TextPainter(
        text: TextSpan(
          text: topic.label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.78),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width * 0.3);
      painter.paint(canvas, Offset(center.dx - painter.width / 2, center.dy + 26));
    }
  }

  @override
  bool shouldRepaint(covariant _GalaxyPainter old) =>
      old.state != state || old.phase != phase;
}

Color _topicColor(int index) => Colors.primaries[index % Colors.primaries.length];
