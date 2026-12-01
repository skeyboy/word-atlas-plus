/// 星座海报绘制（GAL-04，1080×1350）。
///
/// 用 `ui.PictureRecorder` + `Canvas` 直接自绘，不走 widget 截图，
/// 保证固定尺寸与清晰度；布局几何由纯函数 posterLayout 提供。
library;

import 'dart:math' show pi;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'constellation_poster_layout.dart';

/// 海报内「英文词」样式（星座名等大字文案）：委托 [AppFonts.wordStyle]，
/// 字体族与 letterSpacing（classic 0.6 / 其余 -0.2）由 AppFonts 统一决定。
/// 海报经 `ui.PictureRecorder` 自绘（等价 RepaintBoundary 截图），
/// TextStyle 属性传入即可正常渲染，无需额外处理。
TextStyle posterWordStyle(
  String wordFont, {
  required double fontSize,
  Color? color,
}) =>
    AppFonts.wordStyle(wordFont, fontSize: fontSize, color: color);

/// 渲染星座海报为 PNG 字节。
///
/// 文案（[title]/[subtitle]/[name]/[progressLabel]/[footer]/[brand]）
/// 在调用侧经 i18n 解析后传入，本模块不依赖 localization。
/// [wordFont] 为「英文字体」设置（sans/serif/classic）：星座名与副标题行
/// 应用对应字体族，其余说明文字保持默认；null 时维持原样式。
Future<Uint8List> renderConstellationPoster({
  required PosterLayout layout,
  required String title,
  required String subtitle,
  required String name,
  required String progressLabel,
  required String footer,
  required String brand,
  required Color accent,
  TextStyle? brandStyle,
  String? wordFont,
  double pixelRatio = 1.0,
}) async {
  final ratio = pixelRatio <= 0 ? 1.0 : pixelRatio;
  final w = layout.width;
  final h = layout.height;

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Offset.zero & Size(w, h));
  _paint(canvas, layout, title, subtitle, name, progressLabel, footer, brand,
      accent, brandStyle, wordFont);
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(
      (w * ratio).round(),
      (h * ratio).round(),
    );
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('poster png encode failed');
      return data.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

void _paint(
  Canvas canvas,
  PosterLayout layout,
  String title,
  String subtitle,
  String name,
  String progressLabel,
  String footer,
  String brand,
  Color accent,
  TextStyle? brandStyle,
  String? wordFont,
) {
  final rect = Offset.zero & Size(layout.width, layout.height);

  // 背景：夜空径向渐变（星图同源的深色调）。
  canvas.drawRect(
    rect,
    Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, -0.4),
        radius: 1.3,
        colors: [const Color(0xFF1A2140), AppColors.night, AppColors.night],
      ).createShader(rect),
  );

  // 细星尘：确定性伪随机分布。
  final dust = Paint()..color = Colors.white.withValues(alpha: 0.20);
  for (var i = 0; i < 140; i++) {
    final x = (i * 97 % 1080).toDouble();
    final y = (i * 331 % 1350).toDouble();
    canvas.drawCircle(Offset(x, y), i % 9 == 0 ? 1.6 : 0.8, dust);
  }

  // 顶部：标题 / 副标题 / 星座名。
  _drawText(canvas, title,
      style: const TextStyle(
        color: Colors.white70,
        fontSize: 34,
        fontWeight: FontWeight.w600,
        letterSpacing: 4,
      ),
      centerDx: layout.width / 2,
      topDy: 92);
  _drawText(canvas, subtitle,
      style: wordFont == null
          ? const TextStyle(color: Colors.white54, fontSize: 28)
          // AppFonts 在前、原样式在后：fontSize/color 以原样式为准，
          // 字体族与 letterSpacing 由 AppFonts 提供。
          : posterWordStyle(wordFont, fontSize: 28)
              .merge(const TextStyle(color: Colors.white54, fontSize: 28)),
      centerDx: layout.width / 2,
      topDy: 168);
  _drawText(canvas, name,
      style: wordFont == null
          ? TextStyle(
              color: accent,
              fontSize: 76,
              fontWeight: FontWeight.bold,
            )
          : posterWordStyle(wordFont, fontSize: 76, color: accent)
              .merge(const TextStyle(fontWeight: FontWeight.bold)),
      centerDx: layout.width / 2,
      topDy: 236);

  // 进度环：底环 + 进度弧 + 圆心文案。
  final center = Offset(layout.ringCenterDx, layout.ringCenterDy);
  final ringRect = Rect.fromCircle(
    center: center,
    radius: layout.ringRadius,
  );
  canvas.drawCircle(
    center,
    layout.ringRadius,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22
      ..color = Colors.white.withValues(alpha: 0.12),
  );
  if (layout.progressValue > 0) {
    canvas.drawArc(
      ringRect,
      -pi / 2,
      2 * pi * layout.progressValue,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
        ..strokeCap = StrokeCap.round
        ..color = accent,
    );
  }
  _drawText(canvas, '${layout.progressPercent}%',
      style: const TextStyle(
        color: Colors.white,
        fontSize: 64,
        fontWeight: FontWeight.bold,
      ),
      centerDx: center.dx,
      centerDy: center.dy - 18);
  _drawText(canvas, progressLabel,
      style: const TextStyle(color: Colors.white60, fontSize: 28),
      centerDx: center.dx,
      centerDy: center.dy + 52);

  // 星点：已学金色实心 + 光晕，未学半透明白。
  for (final star in layout.stars) {
    final o = Offset(star.dx, star.dy);
    if (star.learned) {
      canvas.drawCircle(
        o,
        9,
        Paint()
          ..color = AppColors.gold.withValues(alpha: 0.30)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.drawCircle(o, 4.5, Paint()..color = AppColors.goldSoft);
      canvas.drawCircle(o, 1.6, Paint()..color = Colors.white);
    } else {
      canvas.drawCircle(
        o,
        2.4,
        Paint()..color = Colors.white.withValues(alpha: 0.42),
      );
    }
  }

  // 底部：品牌名 + 提示短句（单行截断）。
  // brandStyle（主题样式）→ 词字体（wordFont）→ 海报固定色号/字号，后者覆盖前者。
  _drawText(canvas, brand,
      style: (brandStyle ?? const TextStyle())
          .merge(wordFont == null
              ? const TextStyle()
              : posterWordStyle(wordFont, fontSize: 30))
          .merge(const TextStyle(
        color: AppColors.goldSoft,
        fontSize: 30,
        fontWeight: FontWeight.w600,
      )),
      centerDx: layout.width / 2,
      topDy: layout.height - 104);
  _drawText(canvas, footer,
      style: const TextStyle(color: Colors.white38, fontSize: 24),
      centerDx: layout.width / 2,
      topDy: layout.height - 56,
      maxSingleLineWidth: layout.width - 160);
}

/// 居中绘制单行文字；[centerDy] 给定时垂直也居中，否则按 [topDy] 顶部对齐。
void _drawText(
  Canvas canvas,
  String text, {
  required TextStyle style,
  required double centerDx,
  double? topDy,
  double? centerDy,
  double? maxSingleLineWidth,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textAlign: TextAlign.center,
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout(maxWidth: maxSingleLineWidth ?? 1000);
  final dy = centerDy != null ? centerDy - painter.height / 2 : topDy!;
  painter.paint(canvas, Offset(centerDx - painter.width / 2, dy));
}
