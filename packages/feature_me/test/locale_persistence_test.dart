import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_storage/storage.dart';

/// 真实 SharedPreferences（内存 mock 后端）+ 真实 [LocalProgressStore]，
/// 验证语言设置确实落在生产用的存储键上，而不是只改了内存对象。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('写入语言后重新 load 仍为所选语言（重启保持）', () async {
    final store = LocalProgressStore();
    await store.initialize();
    expect(store.settings.locale, 'system', reason: '首次安装默认跟随系统');

    await store.saveSettings(store.settings.copyWith(locale: 'en'));

    // 直接读生产键，确认不是只改了内存里的 AppSettings。
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('word-atlas:settings');
    expect(raw, isNotNull);
    expect((jsonDecode(raw!) as Map<String, dynamic>)['locale'], 'en');

    final reopened = LocalProgressStore();
    await reopened.initialize();
    expect(reopened.settings.locale, 'en');
  });

  test('旧设置 JSON 缺 locale 键时按 system 载入，其它设置不受影响', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'word-atlas:settings': jsonEncode(<String, dynamic>{'theme': 'dark'}),
    });

    final store = LocalProgressStore();
    await store.initialize();
    expect(store.settings.locale, 'system');
    expect(store.settings.theme, 'dark');
  });
}
