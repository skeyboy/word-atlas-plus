import 'package:flutter/material.dart';
import 'package:word_atlas_core/core.dart';

import '../theme/app_theme.dart';

/// 20×7 学习热力图（GitHub 风格，周一为首列）。
///
/// 颜色按当天作答量 `n + r` 分五档；空格与「今天」有不同描边，浅/深主题都可读。
class HeatmapGrid extends StatelessWidget {
  const HeatmapGrid({
    super.key,
    required this.days,
    this.weeks = 20,
    this.cell = 11,
    this.gap = 3,
    this.onDayTap,
    this.now,
  });

  /// key 为 `yyyy-MM-dd` 的每日统计。
  final Map<String, DayStat> days;
  final int weeks;
  final double cell;
  final double gap;
  final ValueChanged<String>? onDayTap;
  final DateTime? now;

  static String keyOf(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final today = _dateOnly(now ?? DateTime.now());
    final thisMonday = today.subtract(Duration(days: today.weekday - 1));
    final start = thisMonday.subtract(Duration(days: (weeks - 1) * 7));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final empty = dark ? const Color(0xFF232A3D) : const Color(0xFFEDE9DF);
    final palette = [
      empty,
      AppColors.gold.withValues(alpha: dark ? 0.30 : 0.25),
      AppColors.gold.withValues(alpha: dark ? 0.52 : 0.45),
      AppColors.gold.withValues(alpha: dark ? 0.74 : 0.68),
      AppColors.gold,
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var w = 0; w < weeks; w++)
            Padding(
              padding: EdgeInsets.only(right: gap),
              child: Column(
                children: [
                  for (var d = 0; d < 7; d++)
                    _cell(
                      context,
                      start.add(Duration(days: w * 7 + d)),
                      today,
                      palette,
                      dark,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _cell(
    BuildContext context,
    DateTime date,
    DateTime today,
    List<Color> palette,
    bool dark,
  ) {
    final key = keyOf(date);
    final stat = days[key];
    final count = stat == null ? 0 : stat.n + stat.r;
    final level = count >= 30
        ? 4
        : count >= 15
            ? 3
            : count >= 5
                ? 2
                : count >= 1
                    ? 1
                    : 0;
    final isToday = date == today;
    final isFuture = date.isAfter(today);
    return GestureDetector(
      onTap: onDayTap == null ? null : () => onDayTap!(key),
      child: Container(
        width: cell,
        height: cell,
        margin: EdgeInsets.only(bottom: gap),
        decoration: BoxDecoration(
          color: isFuture ? Colors.transparent : palette[level],
          borderRadius: BorderRadius.circular(2.5),
          border: isToday
              ? Border.all(
                  color: dark ? Colors.white70 : AppColors.ink,
                  width: 1.2,
                )
              : null,
        ),
      ),
    );
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
}

/// 环形进度：用于今日答题目标、章末完成度等。
class RingProgress extends StatelessWidget {
  const RingProgress({
    super.key,
    required this.value,
    this.size = 84,
    this.stroke = 8,
    this.color = AppColors.gold,
    this.trackColor,
    this.center,
  });

  /// 0..1。
  final double value;
  final double size;
  final double stroke;
  final Color color;
  final Color? trackColor;
  final Widget? center;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(
          value: value.clamp(0, 1),
          stroke: stroke,
          color: color,
          track: trackColor ??
              (dark ? const Color(0xFF2A3247) : const Color(0xFFEDE9DF)),
        ),
        child: Center(child: center),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.value,
    required this.stroke,
    required this.color,
    required this.track,
  });

  final double value;
  final double stroke;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - stroke) / 2;
    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);
    if (value <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -1.5708,
      6.2832 * value,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.value != value ||
      old.stroke != stroke ||
      old.color != color ||
      old.track != track;
}
