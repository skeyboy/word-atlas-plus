import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';

void main() {
  group('AppSettings.locale', () {
    test('默认跟随系统', () {
      expect(const AppSettings().locale, 'system');
    });

    test('旧备份缺字段时回退 system，不抛异常', () {
      expect(AppSettings.fromJson(const <String, dynamic>{}).locale, 'system');
      expect(AppSettings.fromJson(const <String, dynamic>{'theme': 'dark'}).locale,
          'system');
    });

    test('保留已存语言', () {
      expect(AppSettings.fromJson(const <String, dynamic>{'locale': 'en'}).locale,
          'en');
      expect(AppSettings.fromJson(const <String, dynamic>{'locale': 'zh'}).locale,
          'zh');
    });

    test('toJson/fromJson 往返一致', () {
      const settings = AppSettings(locale: 'en', theme: 'dark');
      expect(AppSettings.fromJson(settings.toJson()).locale, 'en');
      expect(AppSettings.fromJson(settings.toJson()).toJson()['locale'], 'en');
    });

    test('copyWith 只改语言，其它设置保持', () {
      const settings = AppSettings(theme: 'aurora', illus: 'classic');
      final next = settings.copyWith(locale: 'en');
      expect(next.locale, 'en');
      expect(next.theme, 'aurora');
      expect(next.illus, 'classic');
    });
  });
}
