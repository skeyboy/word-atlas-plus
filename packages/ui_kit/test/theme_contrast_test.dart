import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 主题对比度门禁：6 套配色 × 实际组件使用的（前景, 背景）组合逐一验证。
///
/// 任何人把令牌改到不可读（例如深色主题的 accentSoft 换回浅奶油色、
/// 或把 accent 直接当文字色）都会让这里的断言变红。
void main() {
  const palettes = <String, AppPalette>{
    'classicLight': AppPalette.classicLight,
    'classicDark': AppPalette.classicDark,
    'auroraLight': AppPalette.auroraLight,
    'auroraDark': AppPalette.auroraDark,
    'starlightLight': AppPalette.starlightLight,
    'starlightDark': AppPalette.starlightDark,
  };

  final themeCases = <String, (ThemeData, AppPalette)>{
    'classicLight': (AppTheme.light(), AppPalette.classicLight),
    'classicDark': (AppTheme.dark(), AppPalette.classicDark),
    'auroraLight': (
      AppTheme.resolve('aurora', Brightness.light),
      AppPalette.auroraLight,
    ),
    'auroraDark': (
      AppTheme.resolve('aurora', Brightness.dark),
      AppPalette.auroraDark,
    ),
    'starlightLight': (
      AppTheme.resolve('starlight', Brightness.light),
      AppPalette.starlightLight,
    ),
    'starlightDark': (
      AppTheme.resolve('starlight', Brightness.dark),
      AppPalette.starlightDark,
    ),
  };

  /// 名称 → 每条断言（前景, 背景, 最低比例）。
  final pairs = <String, List<(Color, Color, double)>>{
    '页面正文 / 背景': [
      for (final p in palettes.values)
        (p.foreground, p.background, AppContrast.bodyMinimum),
    ],
    '页面正文 / 卡片': [
      for (final p in palettes.values)
        (p.foreground, p.card, AppContrast.bodyMinimum),
    ],
    '次要文字 / 背景': [
      for (final p in palettes.values)
        (p.muted, p.background, AppContrast.bodyMinimum),
    ],
    '次要文字 / 卡片': [
      for (final p in palettes.values)
        (p.muted, p.card, AppContrast.bodyMinimum),
    ],
    '强调文字 / 背景': [
      for (final p in palettes.values)
        (p.accentText, p.background, AppContrast.bodyMinimum),
    ],
    '强调文字 / 卡片': [
      for (final p in palettes.values)
        (p.accentText, p.card, AppContrast.bodyMinimum),
    ],
    '强调填充 / 其上文字': [
      for (final p in palettes.values)
        (p.onAccent, p.accent, AppContrast.bodyMinimum),
    ],
    '弱强调填充 / 其上文字': [
      for (final p in palettes.values)
        (p.onAccentSoft, p.accentSoft, AppContrast.bodyMinimum),
    ],
    '次强调填充 / 其上文字': [
      for (final p in palettes.values)
        (p.onSecondary, p.secondary, AppContrast.bodyMinimum),
    ],
    '次弱强调填充 / 其上文字': [
      for (final p in palettes.values)
        (p.onSecondarySoft, p.secondarySoft, AppContrast.bodyMinimum),
    ],
    '错误填充 / 其上文字': [
      for (final p in palettes.values)
        (p.onDanger, p.danger, AppContrast.bodyMinimum),
    ],
    '成功填充 / 其上文字': [
      for (final p in palettes.values)
        (p.onSuccess, p.success, AppContrast.bodyMinimum),
    ],
    '成功文字 / 背景': [
      for (final p in palettes.values)
        (p.success, p.background, AppContrast.bodyMinimum),
    ],
    '成功文字 / 卡片': [
      for (final p in palettes.values)
        (p.success, p.card, AppContrast.bodyMinimum),
    ],
    '图标 / 强调填充': [
      for (final p in palettes.values)
        (p.onAccent, p.accent, AppContrast.largeMinimum),
    ],
    // 导航指示器：选中图标压在 accentSoft 上，未选中图标在卡片上。
    '导航选中图标 / 指示器': [
      for (final p in palettes.values)
        (p.onAccentSoft, p.accentSoft, AppContrast.largeMinimum),
    ],
    '导航未选中图标 / 卡片': [
      for (final p in palettes.values)
        (p.muted, p.card, AppContrast.largeMinimum),
    ],
  };

  final checkedCombinations = pairs.values.fold<int>(
    0,
    (sum, entries) => sum + entries.length,
  );

  group('AppContrast 工具', () {
    test('黑白极值', () {
      expect(AppContrast.ratio(Colors.black, Colors.white), closeTo(21, 0.01));
      expect(AppContrast.ratio(Colors.white, Colors.white), closeTo(1, 0.001));
    });

    test('相对亮度与 Flutter computeLuminance 一致', () {
      for (final color in <Color>[
        Colors.black,
        Colors.white,
        AppColors.gold,
        AppColors.goldSoft,
        AppColors.night,
        const Color(0xFF2F9E8A),
      ]) {
        expect(
          AppContrast.relativeLuminance(color),
          closeTo(color.computeLuminance(), 1e-6),
          reason: '$color 亮度计算与框架不一致',
        );
      }
    });

    test('onColor 总是选择对比度更高的前景', () {
      expect(AppContrast.onColor(const Color(0xFFF6DFAE)), AppColors.ink);
      expect(AppContrast.onColor(AppColors.night), Colors.white);
      for (final background in <Color>[
        AppColors.gold,
        AppColors.goldSoft,
        AppColors.paper,
        AppColors.night,
        const Color(0xFF1A2140),
      ]) {
        final chosen = AppContrast.onColor(background);
        final worst = chosen == AppColors.ink ? Colors.white : AppColors.ink;
        expect(
          AppContrast.ratio(chosen, background),
          greaterThanOrEqualTo(AppContrast.ratio(worst, background)),
          reason: 'onColor($background) 选错前景',
        );
      }
    });
  });

  group('6 套配色的令牌组合（$checkedCombinations 条）', () {
    for (final entry in pairs.entries) {
      test(entry.key, () {
        final names = palettes.keys.toList();
        for (var i = 0; i < entry.value.length; i++) {
          final (fg, bg, minimum) = entry.value[i];
          final ratio = AppContrast.ratio(fg, bg);
          expect(
            ratio,
            greaterThanOrEqualTo(minimum),
            reason:
                '${entry.key} · ${names[i]}：$fg on $bg = ${ratio.toStringAsFixed(2)} < $minimum',
          );
        }
      });
    }

    test('覆盖组合数不少于 80', () {
      expect(checkedCombinations, greaterThanOrEqualTo(80));
    });
  });

  group('语义色叠在卡片上的浅底', () {
    test('成功 / 错误文字在 10% 同色浅底上仍达正文对比度', () {
      for (final entry in palettes.entries) {
        final p = entry.value;
        for (final (name, fg) in <(String, Color)>[
          ('success', p.success),
          ('danger', p.danger),
        ]) {
          final tint = Color.alphaBlend(fg.withValues(alpha: 0.1), p.card);
          expect(
            AppContrast.ratio(fg, tint),
            greaterThanOrEqualTo(AppContrast.bodyMinimum),
            reason: '${entry.key} $name 在 10% 浅底上不可读',
          );
        }
      }
    });

    test('错误容器与其上前景可读', () {
      for (final entry in themeCases.entries) {
        final scheme = entry.value.$1.colorScheme;
        expect(
          AppContrast.ratio(scheme.onErrorContainer, scheme.errorContainer),
          greaterThanOrEqualTo(AppContrast.bodyMinimum),
          reason: '${entry.key} onErrorContainer 不可读',
        );
      }
    });

    test('强调文字叠在 50% 弱强调底（今日旅程卡）上仍达正文对比度', () {
      for (final entry in palettes.entries) {
        final p = entry.value;
        final bg = Color.alphaBlend(
          p.accentSoft.withValues(alpha: 0.5),
          p.card,
        );
        expect(
          AppContrast.ratio(p.accentText, bg),
          greaterThanOrEqualTo(AppContrast.bodyMinimum),
          reason: '${entry.key} accentText 在弱强调渐变上不可读',
        );
      }
    });
  });

  group('沉浸式深色页（固定夜空底，不跟主题切换）', () {
    // listening_page 等页面的背景恒为 AppColors.night，文字用白色透明度分层。
    Color onNight(double alpha) => Color.alphaBlend(
      Colors.white.withValues(alpha: alpha),
      AppColors.night,
    );

    test('正文与过去句在夜空底上仍可读', () {
      expect(
        AppContrast.ratio(Colors.white, AppColors.night),
        greaterThanOrEqualTo(4.5),
      );
      // 过去句 22px（大字号），要求 3:1。
      expect(
        AppContrast.ratio(onNight(0.5), AppColors.night),
        greaterThanOrEqualTo(3.0),
      );
      // 译文 16px，要求 4.5:1。
      expect(
        AppContrast.ratio(onNight(0.62), AppColors.night),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        AppContrast.ratio(AppColors.gold, AppColors.night),
        greaterThanOrEqualTo(3.0),
      );
    });
  });

  group('ThemeData 集成', () {
    test('6 套 ThemeData 都挂载 palette 扩展且角色显式对齐', () {
      for (final entry in themeCases.entries) {
        final theme = entry.value.$1;
        final palette = entry.value.$2;
        final scheme = theme.colorScheme;
        expect(
          theme.extension<AppPalette>(),
          palette,
          reason: '${entry.key} 未挂载 palette',
        );
        expect(
          scheme.surface,
          palette.background,
          reason: '${entry.key} surface 漂移',
        );
        expect(
          scheme.onSurface,
          palette.foreground,
          reason: '${entry.key} onSurface 漂移',
        );
        expect(
          scheme.onSurfaceVariant,
          palette.muted,
          reason: '${entry.key} onSurfaceVariant 漂移',
        );
        expect(
          scheme.secondary,
          palette.secondary,
          reason: '${entry.key} secondary 漂移',
        );
        expect(scheme.onSecondary, palette.onSecondary);
        expect(scheme.secondaryContainer, palette.secondarySoft);
        expect(scheme.onSecondaryContainer, palette.onSecondarySoft);
        expect(scheme.outline, palette.border);
        expect(scheme.outlineVariant, palette.outlineVariant);
        expect(scheme.error, palette.danger);
        expect(scheme.onError, palette.onDanger);
        expect(scheme.primary, palette.accentText);
        expect(scheme.onPrimary, palette.background);
        expect(scheme.primaryContainer, palette.accent);
        expect(scheme.onPrimaryContainer, palette.onAccent);
        expect(scheme.surfaceContainerHighest, palette.card);
        expect(scheme.surfaceContainer, palette.card);
      }
    });

    test('TextTheme 全部槽位都有显式颜色且可读', () {
      for (final entry in themeCases.entries) {
        final theme = entry.value.$1;
        final palette = entry.value.$2;
        final text = theme.textTheme;
        final slots = <String, TextStyle?>{
          'displayLarge': text.displayLarge,
          'displayMedium': text.displayMedium,
          'displaySmall': text.displaySmall,
          'headlineLarge': text.headlineLarge,
          'headlineMedium': text.headlineMedium,
          'headlineSmall': text.headlineSmall,
          'titleLarge': text.titleLarge,
          'titleMedium': text.titleMedium,
          'titleSmall': text.titleSmall,
          'bodyLarge': text.bodyLarge,
          'bodyMedium': text.bodyMedium,
          'bodySmall': text.bodySmall,
          'labelLarge': text.labelLarge,
          'labelMedium': text.labelMedium,
          'labelSmall': text.labelSmall,
        };
        for (final slot in slots.entries) {
          final style = slot.value;
          expect(
            style?.color,
            isNotNull,
            reason: '${entry.key} ${slot.key} 颜色为空',
          );
          expect(
            style?.fontSize,
            isNotNull,
            reason: '${entry.key} ${slot.key} 字号为空',
          );
          final isLarge =
              (style!.fontSize ?? 14) >= 18 ||
              ((style.fontWeight?.value ?? 400) >= 600 &&
                  (style.fontSize ?? 14) >= 14);
          final minimum = isLarge
              ? AppContrast.largeMinimum
              : AppContrast.bodyMinimum;
          for (final background in <Color>[palette.background, palette.card]) {
            expect(
              AppContrast.ratio(style.color!, background),
              greaterThanOrEqualTo(minimum),
              reason: '${entry.key} ${slot.key} 在 $background 上不可读',
            );
          }
          // 不能是 Material 默认的纯黑 / 纯白之外的固定值：必须是当前 palette 的前景色。
          expect(
            style.color,
            anyOf(palette.foreground, palette.muted),
            reason: '${entry.key} ${slot.key} 未使用主题令牌色',
          );
        }
      }
    });

    test('Chip 主题按状态成对给出前景/背景', () {
      for (final entry in themeCases.entries) {
        final palette = entry.value.$2;
        final chip = entry.value.$1.chipTheme;
        expect(chip.color!.resolve(const <WidgetState>{}), palette.card);
        expect(
          chip.color!.resolve(const <WidgetState>{WidgetState.selected}),
          palette.accentSoft,
        );
        expect(chip.labelStyle?.color, palette.foreground);
        expect(chip.secondaryLabelStyle?.color, palette.onAccentSoft);
        expect(
          AppContrast.ratio(
            chip.secondaryLabelStyle!.color!,
            palette.accentSoft,
          ),
          greaterThanOrEqualTo(AppContrast.bodyMinimum),
          reason: '${entry.key} 选中 Chip 标签不可读',
        );
        expect(
          AppContrast.ratio(chip.labelStyle!.color!, palette.card),
          greaterThanOrEqualTo(AppContrast.bodyMinimum),
          reason: '${entry.key} 未选中 Chip 标签不可读',
        );
      }
    });

    test('深色主题的弱强调底必须是深色，配浅色前景', () {
      for (final palette in <AppPalette>[
        AppPalette.classicDark,
        AppPalette.auroraDark,
        AppPalette.starlightDark,
      ]) {
        expect(
          palette.accentSoft.computeLuminance(),
          lessThan(palette.onAccentSoft.computeLuminance()),
          reason: '深色主题 accentSoft 应为深底浅字',
        );
      }
    });
  });
}
