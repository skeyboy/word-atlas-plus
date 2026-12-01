// GAL-04 海报词字体纯逻辑单测：posterWordStyle 委托 AppFonts.wordStyle，
// 仅断言 TextStyle 属性，不做 widget / 图片渲染测试。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_feature_galaxy/src/constellation_poster.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

void main() {
  group('posterWordStyle：字体族与 familyFallback', () {
    test('sans/serif/classic 首选字体族各不相同', () {
      final families = AppFonts.options
          .map((f) => posterWordStyle(f, fontSize: 76).fontFamily)
          .toList();
      expect(families.toSet().length, 3);
    });

    test('字体族与 AppFonts.familyFallback 完全一致（首选 + 回落）', () {
      for (final font in AppFonts.options) {
        final style = posterWordStyle(font, fontSize: 76);
        final expected = AppFonts.familyFallback(font);
        expect(style.fontFamily, expected.first);
        expect(style.fontFamilyFallback, expected.sublist(1));
      }
    });
  });

  group('posterWordStyle：字号与颜色', () {
    test('fontSize 由调用方保留，不被 AppFonts 冲掉', () {
      expect(posterWordStyle('serif', fontSize: 76).fontSize, 76);
      expect(posterWordStyle('classic', fontSize: 28).fontSize, 28);
    });

    test('color 传入生效；缺省为 null', () {
      expect(
        posterWordStyle('sans', fontSize: 76, color: const Color(0xFFABCDEF))
            .color,
        const Color(0xFFABCDEF),
      );
      expect(posterWordStyle('sans', fontSize: 76).color, isNull);
    });
  });

  group('posterWordStyle：letterSpacing 由 AppFonts 决定', () {
    test('classic > 0，sans/serif < 0', () {
      final classic = posterWordStyle(AppFonts.classic, fontSize: 76);
      expect(classic.letterSpacing, greaterThan(0));
      expect(classic.letterSpacing, 0.6);
      for (final font in [AppFonts.sans, AppFonts.serif]) {
        final s = posterWordStyle(font, fontSize: 76);
        expect(s.letterSpacing, lessThan(0));
        expect(s.letterSpacing, -0.2);
      }
    });
  });

  group('海报内的 merge 顺序：AppFonts 样式在前、原有覆盖在后', () {
    test('主词行：fontSize/color/weight 保留，字体族与 letterSpacing 生效', () {
      const accent = Color(0xFFABCDEF);
      // 与 constellation_poster.dart 中 name 行的实际叠加一致。
      final style = posterWordStyle('classic', fontSize: 76, color: accent)
          .merge(const TextStyle(fontWeight: FontWeight.bold));
      expect(style.fontSize, 76);
      expect(style.color, accent);
      expect(style.fontWeight, FontWeight.bold);
      expect(style.fontFamily, AppFonts.familyFallback('classic').first);
      expect(style.letterSpacing, 0.6);
    });

    test('品牌词行：brandStyle → 词字体 → 海报固定样式，后者覆盖前者', () {
      const goldSoft = Color(0xFFE6C878);
      const brandStyle = TextStyle(color: Color(0xFFFF0000), fontSize: 20);
      // 与 _paint 中 brand 行的实际叠加一致。
      final style = brandStyle
          .merge(posterWordStyle('serif', fontSize: 30))
          .merge(const TextStyle(
            color: goldSoft,
            fontSize: 30,
            fontWeight: FontWeight.w600,
          ));
      expect(style.fontSize, 30); // 海报固定字号，非 brandStyle 的 20。
      expect(style.color, goldSoft);
      expect(style.fontWeight, FontWeight.w600);
      expect(style.fontFamily, AppFonts.familyFallback('serif').first);
      expect(style.letterSpacing, -0.2);
    });
  });
}
