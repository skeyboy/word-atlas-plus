import 'package:flutter/material.dart';

/// 设计令牌：夜空蓝 + 暖金强调色，PC / 移动端共享。
///
/// 五个主题共用同一套令牌名；`aurora` / `starlight` 通过 [AppTheme.resolve]
/// 换背景/卡片/描边/强调色，组件不需要感知主题名。
///
/// 每套配色里「底 / 面」与「面上文字」成对定义，任何前景都能通过
/// [AppContrast] 的 WCAG 断言（见 `test/theme_contrast_test.dart`）。
class AppColors {
  static const Color ink = Color(0xFF111827);
  static const Color paper = Color(0xFFF7F7F4);
  static const Color night = Color(0xFF0B1020);
  static const Color nightCard = Color(0xFF151D33);
  static const Color gold = Color(0xFFE8B44A);
  static const Color goldSoft = Color(0xFFF6DFAE);

  /// 浅色背景上的金色文字：比 [gold] 更深，保证正文可读性（对 paper 5.2:1）。
  static const Color goldDeep = Color(0xFF8F5E0E);
  static const Color success = Color(0xFF2E9E7B);
  static const Color danger = Color(0xFFB3261E);
  static const Color muted = Color(0xFF8A93A6);
  static const Color border = Color(0xFFE5E7EB);
}

/// 一套主题的配色令牌（明暗各一份）。
///
/// 同时作为 [ThemeExtension] 挂在 ThemeData 上，业务组件用
/// `AppPalette.of(context)` 取当前主题的真实令牌，不要再写死 [AppColors]。
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.foreground,
    required this.card,
    required this.border,
    required this.outlineVariant,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.onAccentSoft,
    required this.accentText,
    required this.secondary,
    required this.onSecondary,
    required this.secondarySoft,
    required this.onSecondarySoft,
    required this.muted,
    required this.danger,
    required this.onDanger,
    required this.success,
    required this.onSuccess,
  });

  /// 页面底色。
  final Color background;

  /// 页面底色上的正文色（= onSurface）。
  final Color foreground;

  /// 卡片 / 输入框 / 导航栏底色。
  final Color card;

  /// 描边 / 分割线。
  final Color border;

  /// 更弱的描边，用于卡片内的分隔。
  final Color outlineVariant;

  /// 强调色（用作填充底色，例如主按钮、选中指示块）。
  final Color accent;

  /// [accent] 底上的前景色。
  final Color onAccent;

  /// 弱强调底色（例如选中 Chip、导航指示器）。
  final Color accentSoft;

  /// [accentSoft] 底上的前景色。
  final Color onAccentSoft;

  /// 强调色用于「文字 / 图标」时在 [background] / [card] 上的可读色。
  ///
  /// [accent] 本身通常偏亮，只能当底；当文字时必须换用本令牌。
  final Color accentText;

  /// 次强调色，用作填充底。
  final Color secondary;
  final Color onSecondary;

  /// 次强调弱底。
  final Color secondarySoft;
  final Color onSecondarySoft;

  /// 次要文字 / 图标（= onSurfaceVariant）。
  final Color muted;

  /// 错误、危险操作的填充底色。
  final Color danger;
  final Color onDanger;

  /// 正确、完成态的填充/文字色。
  final Color success;
  final Color onSuccess;

  /// 当前主题的令牌；没有挂载时回落到经典浅色，保证组件不会拿到 null。
  static AppPalette of(BuildContext context) =>
      Theme.of(context).extension<AppPalette>() ?? AppPalette.classicLight;

  /// 经典（金）主题。
  static const AppPalette classicLight = AppPalette(
    background: AppColors.paper,
    foreground: AppColors.ink,
    card: Colors.white,
    border: AppColors.border,
    outlineVariant: Color(0xFFEEF0F3),
    accent: AppColors.gold,
    onAccent: AppColors.ink,
    accentSoft: AppColors.goldSoft,
    onAccentSoft: AppColors.ink,
    accentText: AppColors.goldDeep,
    secondary: Color(0xFF2C6BAE),
    onSecondary: Colors.white,
    secondarySoft: Color(0xFFDDE9F7),
    onSecondarySoft: Color(0xFF12365C),
    success: Color(0xFF1F7A5C),
    onSuccess: Colors.white,
    muted: Color(0xFF5A6373),
    danger: Color(0xFFB3261E),
    onDanger: Colors.white,
  );

  static const AppPalette classicDark = AppPalette(
    background: AppColors.night,
    foreground: Colors.white,
    card: AppColors.nightCard,
    border: Color(0xFF2A3350),
    outlineVariant: Color(0xFF222B45),
    accent: AppColors.gold,
    onAccent: AppColors.ink,
    // 深色主题的弱强调底必须是深色，浅奶油底会把白字顶掉。
    accentSoft: Color(0xFF3A2E12),
    onAccentSoft: AppColors.goldSoft,
    accentText: AppColors.gold,
    secondary: Color(0xFF9CC0EE),
    onSecondary: Color(0xFF0A1A2E),
    secondarySoft: Color(0xFF1B2B44),
    onSecondarySoft: Color(0xFFD6E5FA),
    success: Color(0xFF6FD3B0),
    onSuccess: Color(0xFF04201C),
    muted: Color(0xFFAAB4C8),
    danger: Color(0xFFF2A79C),
    onDanger: Color(0xFF3B0900),
  );

  /// 极光：青绿冷调，适合长时间阅读。
  static const AppPalette auroraLight = AppPalette(
    background: Color(0xFFF1F7F5),
    foreground: Color(0xFF0E211D),
    card: Colors.white,
    border: Color(0xFFDCE8E3),
    outlineVariant: Color(0xFFE8F1EE),
    accent: Color(0xFF1C7F6E),
    onAccent: Colors.white,
    accentSoft: Color(0xFFBCEDE2),
    onAccentSoft: Color(0xFF0E211D),
    accentText: Color(0xFF146B5E),
    secondary: Color(0xFF2C6BAE),
    onSecondary: Colors.white,
    secondarySoft: Color(0xFFDDEAF5),
    onSecondarySoft: Color(0xFF123047),
    success: Color(0xFF1F7A5C),
    onSuccess: Colors.white,
    muted: Color(0xFF4F6A63),
    danger: Color(0xFFB3261E),
    onDanger: Colors.white,
  );

  static const AppPalette auroraDark = AppPalette(
    background: Color(0xFF06171A),
    foreground: Color(0xFFE9F6F2),
    card: Color(0xFF0D262B),
    border: Color(0xFF1C3D43),
    outlineVariant: Color(0xFF163137),
    accent: Color(0xFF58D3BE),
    onAccent: Color(0xFF04201C),
    accentSoft: Color(0xFF16453F),
    onAccentSoft: Color(0xFFC9F4EA),
    accentText: Color(0xFF7FE3D0),
    secondary: Color(0xFF8EC9E8),
    onSecondary: Color(0xFF041B24),
    secondarySoft: Color(0xFF123A3F),
    onSecondarySoft: Color(0xFFC9EDEC),
    success: Color(0xFF6FD3B0),
    onSuccess: Color(0xFF04201C),
    muted: Color(0xFF9FBFB8),
    danger: Color(0xFFF2A79C),
    onDanger: Color(0xFF3B0900),
  );

  /// 星光：靛紫夜空。
  static const AppPalette starlightLight = AppPalette(
    background: Color(0xFFF6F4FC),
    foreground: Color(0xFF1B1533),
    card: Colors.white,
    border: Color(0xFFE3DDF5),
    outlineVariant: Color(0xFFEDE9F9),
    accent: Color(0xFF5B45D6),
    onAccent: Colors.white,
    accentSoft: Color(0xFFDED6FF),
    onAccentSoft: Color(0xFF1B1533),
    accentText: Color(0xFF4A34C4),
    secondary: Color(0xFF9B3F8F),
    onSecondary: Colors.white,
    secondarySoft: Color(0xFFF2DDF0),
    onSecondarySoft: Color(0xFF4C1447),
    success: Color(0xFF1F7A5C),
    onSuccess: Colors.white,
    muted: Color(0xFF5E5679),
    danger: Color(0xFFB3261E),
    onDanger: Colors.white,
  );

  static const AppPalette starlightDark = AppPalette(
    background: Color(0xFF0A0818),
    foreground: Color(0xFFF0EDFF),
    card: Color(0xFF171034),
    border: Color(0xFF2A2154),
    outlineVariant: Color(0xFF221A45),
    accent: Color(0xFFA896FF),
    onAccent: Color(0xFF120C2B),
    accentSoft: Color(0xFF2C2359),
    onAccentSoft: Color(0xFFE4DEFF),
    accentText: Color(0xFFB5A6FF),
    secondary: Color(0xFFE8A6E0),
    onSecondary: Color(0xFF2B0A2B),
    secondarySoft: Color(0xFF3A1C44),
    onSecondarySoft: Color(0xFFF3D6F2),
    success: Color(0xFF6FD3B0),
    onSuccess: Color(0xFF04201C),
    muted: Color(0xFFB4ABD0),
    danger: Color(0xFFF2A79C),
    onDanger: Color(0xFF3B0900),
  );

  /// 全部 6 套配色，测试与主题选择器共用。
  static const List<AppPalette> all = <AppPalette>[
    classicLight,
    classicDark,
    auroraLight,
    auroraDark,
    starlightLight,
    starlightDark,
  ];

  @override
  AppPalette copyWith({
    Color? background,
    Color? foreground,
    Color? card,
    Color? border,
    Color? outlineVariant,
    Color? accent,
    Color? onAccent,
    Color? accentSoft,
    Color? onAccentSoft,
    Color? accentText,
    Color? secondary,
    Color? onSecondary,
    Color? secondarySoft,
    Color? onSecondarySoft,
    Color? muted,
    Color? danger,
    Color? onDanger,
    Color? success,
    Color? onSuccess,
  }) {
    return AppPalette(
      background: background ?? this.background,
      foreground: foreground ?? this.foreground,
      card: card ?? this.card,
      border: border ?? this.border,
      outlineVariant: outlineVariant ?? this.outlineVariant,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      accentSoft: accentSoft ?? this.accentSoft,
      onAccentSoft: onAccentSoft ?? this.onAccentSoft,
      accentText: accentText ?? this.accentText,
      secondary: secondary ?? this.secondary,
      onSecondary: onSecondary ?? this.onSecondary,
      secondarySoft: secondarySoft ?? this.secondarySoft,
      onSecondarySoft: onSecondarySoft ?? this.onSecondarySoft,
      muted: muted ?? this.muted,
      danger: danger ?? this.danger,
      onDanger: onDanger ?? this.onDanger,
      success: success ?? this.success,
      onSuccess: onSuccess ?? this.onSuccess,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppPalette(
      background: c(background, other.background),
      foreground: c(foreground, other.foreground),
      card: c(card, other.card),
      border: c(border, other.border),
      outlineVariant: c(outlineVariant, other.outlineVariant),
      accent: c(accent, other.accent),
      onAccent: c(onAccent, other.onAccent),
      accentSoft: c(accentSoft, other.accentSoft),
      onAccentSoft: c(onAccentSoft, other.onAccentSoft),
      accentText: c(accentText, other.accentText),
      secondary: c(secondary, other.secondary),
      onSecondary: c(onSecondary, other.onSecondary),
      secondarySoft: c(secondarySoft, other.secondarySoft),
      onSecondarySoft: c(onSecondarySoft, other.onSecondarySoft),
      muted: c(muted, other.muted),
      danger: c(danger, other.danger),
      onDanger: c(onDanger, other.onDanger),
      success: c(success, other.success),
      onSuccess: c(onSuccess, other.onSuccess),
    );
  }
}

/// 词卡英文字体（ME-07）。系统字体族在各平台均可回退，不引入字体资源。
class AppFonts {
  static const String sans = 'sans';
  static const String serif = 'serif';
  static const String classic = 'classic';

  static const List<String> options = <String>[sans, serif, classic];

  /// 返回对应字体的 fontFamily 列表（首个为首选）。
  static List<String> familyFallback(String wordFont) => switch (wordFont) {
    serif => const <String>[
      'Georgia',
      'Times New Roman',
      'Noto Serif',
      'serif',
    ],
    classic => const <String>['Baskerville', 'Palatino', 'Georgia', 'serif'],
    _ => const <String>['Inter', 'Roboto', 'Helvetica Neue', 'sans-serif'],
  };

  /// 词卡英文标题样式（字号由调用方决定）。
  static TextStyle wordStyle(
    String wordFont, {
    required double fontSize,
    Color? color,
  }) {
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

  static const List<String> options = <String>[
    system,
    lightTheme,
    darkTheme,
    aurora,
    starlight,
  ];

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
      starlight =>
        isDark ? AppPalette.starlightDark : AppPalette.starlightLight,
      darkTheme => AppPalette.classicDark,
      lightTheme => AppPalette.classicLight,
      _ => isDark ? AppPalette.classicDark : AppPalette.classicLight,
    };
    return _base(isDark ? Brightness.dark : Brightness.light, palette);
  }

  /// 当前主题下实际生效的配色。
  static AppPalette paletteOf(String theme, Brightness platformBrightness) {
    final isDark =
        resolve(theme, platformBrightness).brightness == Brightness.dark;
    return switch (theme) {
      aurora => isDark ? AppPalette.auroraDark : AppPalette.auroraLight,
      starlight =>
        isDark ? AppPalette.starlightDark : AppPalette.starlightLight,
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
    // 关键：ColorScheme 的每个角色都显式给出，避免 fromSeed 用强调色推导出
    // 与自定义 palette 不自洽的 onSurface / secondary / outline 等颜色。
    final scheme =
        ColorScheme.fromSeed(
          seedColor: palette.accent,
          brightness: brightness,
        ).copyWith(
          // primary 用于「文字 / 图标」时要在页面底色上可读；accent 只当填充底。
          primary: palette.accentText,
          onPrimary: palette.background,
          primaryContainer: palette.accent,
          onPrimaryContainer: palette.onAccent,
          secondary: palette.secondary,
          onSecondary: palette.onSecondary,
          secondaryContainer: palette.secondarySoft,
          onSecondaryContainer: palette.onSecondarySoft,
          tertiary: palette.accentText,
          onTertiary: palette.onAccent,
          tertiaryContainer: palette.accentSoft,
          onTertiaryContainer: palette.onAccentSoft,
          error: palette.danger,
          onError: palette.onDanger,
          // 固化成不透明浅底，避免组件再叠 alpha 后前景失配。
          errorContainer: Color.alphaBlend(
            palette.danger.withValues(alpha: 0.12),
            palette.card,
          ),
          onErrorContainer: palette.danger,
          surface: palette.background,
          surfaceDim: palette.background,
          surfaceBright: palette.card,
          onSurface: palette.foreground,
          surfaceContainerLowest: palette.card,
          surfaceContainerLow: palette.card,
          surfaceContainer: palette.card,
          surfaceContainerHigh: palette.card,
          surfaceContainerHighest: palette.card,
          onSurfaceVariant: palette.muted,
          outline: palette.border,
          outlineVariant: palette.outlineVariant,
          surfaceTint: palette.accentText,
          inverseSurface: palette.foreground,
          onInverseSurface: palette.background,
          // inversePrimary 压在 inverseSurface 上：浅色主题的 inverseSurface 是深墨，
          // 深色主题的是白色，只有 accentSoft 在两者上都够对比度。
          inversePrimary: palette.accentSoft,
        );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: palette.background,
      brightness: brightness,
      canvasColor: palette.background,
      cardColor: palette.card,
      dividerColor: palette.border,
      extensions: <ThemeExtension<dynamic>>[palette],
      textTheme: _textTheme(palette),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.accent,
          foregroundColor: palette.onAccent,
          disabledBackgroundColor: palette.muted.withValues(alpha: 0.32),
          disabledForegroundColor: palette.background,
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.foreground,
          disabledForegroundColor: palette.muted,
          side: BorderSide(color: palette.border),
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: palette.accentText),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.card,
        hintStyle: TextStyle(color: palette.muted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.card,
        indicatorColor: palette.accentSoft,
        elevation: 0,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? palette.onAccentSoft
                : palette.muted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: states.contains(WidgetState.selected)
                ? palette.onAccentSoft
                : palette.muted,
          ),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: palette.background,
        foregroundColor: palette.foreground,
        surfaceTintColor: Colors.transparent,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? palette.onAccent
                : palette.foreground,
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) ? palette.accent : null,
          ),
          side: WidgetStatePropertyAll(BorderSide(color: palette.border)),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? palette.accent
              : palette.muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? palette.accentSoft
              : palette.border,
        ),
      ),
      // Chip 的状态色必须成对给出：未选中（card/foreground）、选中（accentSoft/onAccentSoft）、
      // 禁用（card/muted）。labelStyle 与 secondaryLabelStyle 是 Chip 主题里
      // 唯一能区分选中/未选中文字色的入口，背景走 WidgetStateProperty。
      chipTheme: ChipThemeData(
        color: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return palette.card.withValues(alpha: 0.6);
          }
          return states.contains(WidgetState.selected)
              ? palette.accentSoft
              : palette.card;
        }),
        selectedColor: palette.accentSoft,
        backgroundColor: palette.card,
        disabledColor: palette.card.withValues(alpha: 0.6),
        side: BorderSide(color: palette.border),
        labelStyle: TextStyle(color: palette.foreground, fontSize: 13),
        secondaryLabelStyle: TextStyle(
          color: palette.onAccentSoft,
          fontSize: 13,
        ),
        iconTheme: IconThemeData(color: palette.muted, size: 18),
        checkmarkColor: palette.onAccentSoft,
      ),
      listTileTheme: ListTileThemeData(iconColor: palette.muted),
      sliderTheme: SliderThemeData(
        activeTrackColor: palette.accent,
        thumbColor: palette.accent,
        inactiveTrackColor: palette.border,
        valueIndicatorColor: palette.accent,
        valueIndicatorTextStyle: TextStyle(
          color: palette.onAccent,
          fontSize: 12,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: palette.accentText,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: palette.foreground,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: TextStyle(color: palette.background, fontSize: 12),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.foreground,
        contentTextStyle: TextStyle(color: palette.background),
        actionTextColor: palette.accentText,
      ),
    );
  }

  /// 全量 TextTheme：每个槽位都显式定色，禁止回落到 Material 默认黑 / 白。
  static TextTheme _textTheme(AppPalette palette) {
    final color = palette.foreground;
    final muted = palette.muted;
    return TextTheme(
      displayLarge: TextStyle(
        fontSize: 34,
        fontWeight: FontWeight.w700,
        color: color,
        letterSpacing: -0.5,
      ),
      displayMedium: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        color: color,
        letterSpacing: -0.4,
      ),
      displaySmall: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: color,
      ),
      headlineLarge: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        color: color,
      ),
      headlineMedium: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: color,
      ),
      headlineSmall: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: color,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: color,
      ),
      titleMedium: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: color,
      ),
      titleSmall: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: color,
      ),
      bodyLarge: TextStyle(fontSize: 16, height: 1.6, color: color),
      bodyMedium: TextStyle(fontSize: 14, height: 1.55, color: color),
      bodySmall: TextStyle(fontSize: 12, height: 1.5, color: muted),
      labelLarge: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: color,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: color,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: muted,
      ),
    ).apply(fontFamily: 'Fraunces');
  }
}
