import 'dart:math';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart';
import 'package:word_atlas_localization/localization.dart';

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
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (s) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(t.galaxy.hint, style: Theme.of(context).textTheme.bodySmall),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => GestureDetector(
                  onTapUp: (details) {
                    final size = constraints.biggest;
                    final x = details.localPosition.dx / size.width;
                    final y = details.localPosition.dy / size.height;
                    Star? best;
                    var bestDist = 0.012;
                    for (final star in s.stars) {
                      final d = pow(star.x - x, 2) + pow(star.y - y, 2);
                      if (d < bestDist) {
                        bestDist = d.toDouble();
                        best = star;
                      }
                    }
                    if (best != null) showWordDetail(context, best.id);
                  },
                  child: CustomPaint(
                    painter: _GalaxyPainter(s),
                    size: constraints.biggest,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Text(t.galaxy.learned.replaceAll('{n}', '${s.learned}')),
                  Text(t.galaxy.mastered.replaceAll('{n}', '${s.masteredCount}')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GalaxyPainter extends CustomPainter {
  const _GalaxyPainter(this.state);

  final GalaxyState state;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF070B18),
    );
    final bg = Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.35);
    for (var i = 0; i < 90; i++) {
      final x = (i * 97 % 1000) / 1000 * size.width;
      final y = (i * 331 % 1000) / 1000 * size.height;
      canvas.drawCircle(Offset(x, y), i % 7 == 0 ? 1.4 : 0.7, bg);
    }
    final palette = Colors.primaries;
    for (final star in state.stars) {
      final color = palette[star.topic % palette.length];
      final paint = Paint()
        ..color = color.withValues(alpha: star.mastered ? 0.95 : 0.38)
        ..maskFilter = star.mastered ? MaskFilter.blur(BlurStyle.normal, 4) : null;
      canvas.drawCircle(
        Offset(star.x * size.width, star.y * size.height),
        star.mastered ? 3.2 : 1.8,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_GalaxyPainter old) => old.state != state;
}
