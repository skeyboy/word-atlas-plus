import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// WCAG 2.1 相对亮度与对比度工具。
///
/// 主题令牌与组件都必须通过这里的计算来选前景色，避免「换主题后文字压底色」。
abstract final class AppContrast {
  /// 相对亮度（WCAG 2.1 定义，0 = 黑，1 = 白）。
  static double relativeLuminance(Color color) {
    double channel(double v) => v <= 0.04045
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * channel(color.r) +
        0.7152 * channel(color.g) +
        0.0722 * channel(color.b);
  }

  /// 两色对比度，范围 1.0–21.0。
  static double ratio(Color foreground, Color background) {
    final a = relativeLuminance(foreground);
    final b = relativeLuminance(background);
    final hi = a > b ? a : b;
    final lo = a > b ? b : a;
    return (hi + 0.05) / (lo + 0.05);
  }

  /// 在 [background] 上可读的前景色：深墨 [AppColors.ink] 或白色，取对比度更高者。
  ///
  /// 用于装饰性插画、品牌渐变等无法走主题令牌的底色，保证压在上面的文字仍可读。
  static Color onColor(Color background) =>
      ratio(AppColors.ink, background) >= ratio(Colors.white, background)
      ? AppColors.ink
      : Colors.white;

  /// 判断 [foreground] 是否达到 [minimum] 对比度。
  static bool passes(
    Color foreground,
    Color background, {
    double minimum = 4.5,
  }) => ratio(foreground, background) >= minimum;

  /// WCAG 正文最低对比度。
  static const double bodyMinimum = 4.5;

  /// WCAG 大字号（≥18pt / ≥14pt bold）与 UI 组件最低对比度。
  static const double largeMinimum = 3.0;
}
