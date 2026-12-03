import 'package:flutter/material.dart';

/// 设计令牌：夜空蓝 + 暖金强调色，PC / 移动端共享。
///
/// 五个主题共用同一套令牌名；`aurora` / `starlight` 通过 [AppTheme.resolve]
/// 换背景/卡片/描边/强调色，组件不需要感知主题名。
class AppColors {
  static const Color ink = Color(0xFF111827);
  static const Color paper = Color(0xFFF7F7F4);
  static const Color night = Color(0xFF0B1020);
  static const Color nightCard = Color(0xFF151D33);
  static const Color gold = Color(0xFFE8B44A);
  static const Color goldSoft = Color(0xFFF6DFAE);

  /// 浅色背景上的金色文字：比 [gold] 更深，保证正文可读性。
  static const Color goldDeep = Color(0xFFA06A12);
  static const Color success = Color(0xFF2E9E7B);
  static const Color danger = Color(0xFFD96A5B);
  static const Color muted = Color(0xFF8A93A6);
  static const Color border = Color(0xFFE5E7EB);
}

/// 一套主题的配色令牌（明暗各一份）。
class AppPalette {
  const AppPalette({
    required this.background,
    required this.foreground,
    required this.card,
    required this.border,
    required this.accent,
    required this.accentSoft,
    required this.accentForeground,
  });

  final Color background;
  final Color foreground;
  final Color card;
  final Color border;
  final Color accent;
  final Color accentSoft;

  /// 强调色底上的文字色。
  final Color accentForeground;

  /// 经典（金）主题。
  static const AppPalette classicLight = AppPalette(
    background: AppColors.paper,
    foreground: AppColors.ink,
    card: Colors.white,
    border: AppColors.border,
    accent: AppColors.gold,
    accentSoft: AppColors.goldSoft,
    accentForeground: AppColors.ink,
  );

  static const AppPalette classicDark = AppPalette(
    background: AppColors.night,
    foreground: Colors.white,
    card: AppColors.nightCard,
    border: Color(0xFF2A3350),
    accent: AppColors.gold,
    accentSoft: AppColors.goldSoft,
    accentForeground: AppColors.ink,
  );

  /// 极光：青绿冷调，适合长时间阅读。
  static const AppPalette auroraLight = AppPalette(
    background: Color(0xFFF1F7F5),
    foreground: Color(0xFF0E211D),
    card: Colors.white,
    border: Color(0xFFDCE8E3),
    accent: Color(0xFF2F9E8A),
    accentSoft: Color(0xFFBCEDE2),
    accentForeground: Colors.white,
  );

  static const AppPalette auroraDark = AppPalette(
    background: Color(0xFF06171A),
    foreground: Color(0xFFE9F6F2),
    card: Color(0xFF0D262B),
    border: Color(0xFF1C3D43),
    accent: Color(0xFF58D3BE),
    accentSoft: Color(0xFF16453F),
    accentForeground: Color(0xFF04201C),
  );

  /// 星光：靛紫夜空。
  static const AppPalette starlightLight = AppPalette(
    background: Color(0xFFF6F4FC),
    foreground: Color(0xFF1B1533),
    card: Colors.white,
    border: Color(0xFFE3DDF5),
    accent: Color(0xFF7B68EE),
    accentSoft: Color(0xFFDED6FF),
    accentForeground: Colors.white,
  );

  static const AppPalette starlightDark = AppPalette(
    background: Color(0xFF0A0818),
    foreground: Color(0xFFF0EDFF),
    card: Color(0xFF171034),
    border: Color(0xFF2A2154),
    accent: Color(0xFFA896FF),
    accentSoft: Color(0xFF2C2359),
    accentForeground: Color(0xFF120C2B),
  );
}

/// 词卡英文字体（ME-07）。系统字体族在各平台均可回退，不引入字体资源。
class AppFonts {
  static const String sans = 'sans';
  static const String serif = 'serif';
  static const String classic = 'classic';

  static const List<String> options = <String>[sans, serif, classic];

  /// 返回对应字体的 fontFamily 列表（首个为首选）。
  static List<String> familyFallback(String wordFont) => switch (wordFont) {
        serif => const <String>['Georgia', 'Times New Roman', 'Noto Serif', 'serif'],
        classic => const <String>['Baskerville', 'Palatino', 'Georgia', 'serif'],
        _ => const <String>['Inter', 'Roboto', 'Helvetica Neue', 'sans-serif'],
      };

  /// 词卡英文标题样式（字号由调用方决定）。
  static TextStyle wordStyle(String wordFont, {required double fontSize, Color? color}) {
    final families = familyFallback(wordFont);
    return TextStyle(
      fontFamily: families.first,
      fontFamilyFallback: families.sublist(1),
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      letterSpacing: wordFont == classic ? 0.6 : -0.2,
      color: color,
    );
  }
}

class AppTheme {
  /// 主题取值（与 `AppSettings.theme` 一致）。
  static const String system = 'system';
  static const String lightTheme = 'light';
  static const String darkTheme = 'dark';
  static const String aurora = 'aurora';
  static const String starlight = 'starlight';

  static const List<String> options = <String>[system, lightTheme, darkTheme, aurora, starlight];

  /// 把 `theme` + 系统亮度解析成 ThemeData（`system` 跟随平台亮度）。
  static ThemeData resolve(String theme, Brightness platformBrightness) {
    final isDark = switch (theme) {
      darkTheme => true,
      lightTheme => false,
      aurora => platformBrightness == Brightness.dark,
      starlight => platformBrightness == Brightness.dark,
      _ => platformBrightness == Brightness.dark,
    };
    final palette = switch (theme) {
      aurora => isDark ? AppPalette.auroraDark : AppPalette.auroraLight,
      starlight => isDark ? AppPalette.starlightDark : AppPalette.starlightLight,
      darkTheme => AppPalette.classicDark,
      lightTheme => AppPalette.classicLight,
      _ => isDark ? AppPalette.classicDark : AppPalette.classicLight,
    };
    return _base(isDark ? Brightness.dark : Brightness.light, palette);
  }

  /// 当前主题下实际生效的配色。
  static AppPalette paletteOf(String theme, Brightness platformBrightness) {
    final isDark = resolve(theme, platformBrightness).brightness == Brightness.dark;
    return switch (theme) {
      aurora => isDark ? AppPalette.auroraDark : AppPalette.auroraLight,
      starlight => isDark ? AppPalette.starlightDark : AppPalette.starlightLight,
      darkTheme => AppPalette.classicDark,
      lightTheme => AppPalette.classicLight,
      _ => isDark ? AppPalette.classicDark : AppPalette.classicLight,
    };
  }

  static ThemeData light() => _base(Brightness.light, AppPalette.classicLight);

  static ThemeData dark() => _base(Brightness.dark, AppPalette.classicDark);

  /// 主题对应的 ThemeMode：显式 light/dark 时锁定，其余跟随系统。
  static ThemeMode modeOf(String theme) => switch (theme) {
        lightTheme => ThemeMode.light,
        darkTheme => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  /// MaterialApp.theme / darkTheme：同一主题名给出明暗两套配色。
  static ThemeData lightOf(String theme) =>
      resolve(theme == darkTheme ? lightTheme : theme, Brightness.light);

  static ThemeData darkOf(String theme) =>
      resolve(theme == lightTheme ? darkTheme : theme, Brightness.dark);

  static ThemeData _base(Brightness brightness, AppPalette palette) {
    final scheme = ColorScheme.fromSeed(
      seedColor: palette.accent,
      brightness: brightness,
      surface: palette.background,
      primary: palette.accent,
      onPrimary: palette.accentForeground,
      surfaceContainerHighest: palette.card,
      outline: palette.border,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: palette.background,
      brightness: brightness,
      canvasColor: palette.background,
      cardColor: palette.card,
      dividerColor: palette.border,
      textTheme: _textTheme(palette.foreground),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.accent,
          foregroundColor: palette.accentForeground,
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.foreground,
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.card,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.card,
        indicatorColor: palette.accentSoft,
        elevation: 0,
      ),
      appBarTheme: AppBarTheme(backgroundColor: palette.background, foregroundColor: palette.foreground),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? palette.accentForeground
                : palette.foreground,
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected) ? palette.accent : null,
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? palette.accent : null,
        ),
      ),
      chipTheme: ChipThemeData(
        selectedColor: palette.accentSoft,
        backgroundColor: palette.card,
        side: BorderSide(color: palette.border),
        labelStyle: TextStyle(color: palette.foreground),
      ),
      listTileTheme: ListTileThemeData(iconColor: palette.foreground.withValues(alpha: 0.75)),
      sliderTheme: SliderThemeData(
        activeTrackColor: palette.accent,
        thumbColor: palette.accent,
        inactiveTrackColor: palette.border,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: palette.accent),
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
