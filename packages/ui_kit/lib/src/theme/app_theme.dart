import 'package:flutter/material.dart';

/// 设计令牌：夜空蓝 + 暖金强调色，PC / 移动端共享。
class AppColors {
  static const Color ink = Color(0xFF111827);
  static const Color paper = Color(0xFFF7F7F4);
  static const Color night = Color(0xFF0B1020);
  static const Color nightCard = Color(0xFF151D33);
  static const Color gold = Color(0xFFE8B44A);
  static const Color goldSoft = Color(0xFFF6DFAE);
  static const Color success = Color(0xFF2E9E7B);
  static const Color danger = Color(0xFFD96A5B);
  static const Color muted = Color(0xFF8A93A6);
  static const Color border = Color(0xFFE5E7EB);
}

class AppTheme {
  static ThemeData light() => _base(Brightness.light, AppColors.paper, AppColors.ink);

  static ThemeData dark() => _base(Brightness.dark, AppColors.night, Colors.white);

  static ThemeData _base(Brightness brightness, Color background, Color foreground) {
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.gold,
      brightness: brightness,
      surface: background,
      primary: AppColors.gold,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      brightness: brightness,
      canvasColor: background,
      cardColor: isDark ? AppColors.nightCard : Colors.white,
      dividerColor: isDark ? const Color(0xFF2A3350) : AppColors.border,
      textTheme: _textTheme(foreground),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.gold,
          foregroundColor: AppColors.ink,
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: foreground,
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppColors.nightCard : Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isDark ? AppColors.nightCard : Colors.white,
        indicatorColor: AppColors.goldSoft,
        elevation: 0,
      ),
    );
  }

  static TextTheme _textTheme(Color color) => TextTheme(
        displayLarge: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: color, letterSpacing: -0.5),
        headlineMedium: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: color),
        titleMedium: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: color),
        bodyMedium: TextStyle(fontSize: 14, height: 1.55, color: color),
        bodySmall: TextStyle(fontSize: 12, color: color.withValues(alpha: 0.7)),
      ).apply(fontFamily: 'Fraunces');
}
