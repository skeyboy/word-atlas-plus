import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_me/src/settings/appearance_section.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 可变的内存进度端口：保留生产链路（MeActions → saveSettings →
/// invalidate → AppLocaleScope → LocaleSettings），只把磁盘换成内存。
class _MemoryProgressStore implements ProgressStore {
  _MemoryProgressStore(this._settings);

  AppSettings _settings;

  @override
  AppSettings get settings => _settings;

  @override
  Progress get progress => const Progress();

  @override
  Future<void> saveProgress(Progress progress) async {}

  @override
  Future<void> saveSettings(AppSettings settings) async => _settings = settings;

  @override
  Future<void> clear() async {}

  @override
  String exportBackup() => jsonEncode(const Progress().toJson());

  @override
  String exportAllBackups() => jsonEncode(<String, dynamic>{});

  @override
  bool importBackup(String json) => false;

  @override
  int importedDatasetCount() => 0;
}

/// 与两个宿主一致的最小接线：AppLocaleScope → TranslationProvider →
/// MaterialApp（locale 三件套）。切语言走的是生产代码路径。
class _LocaleHarness extends ConsumerWidget {
  const _LocaleHarness();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    return AppLocaleScope(
      locale: settings.locale,
      child: TranslationProvider(
        child: MaterialApp(
          locale: materialLocaleOf(settings.locale),
          supportedLocales: supportedAppLocales,
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Scaffold(
            body: SingleChildScrollView(child: AppearanceSection()),
          ),
        ),
      ),
    );
  }
}

Future<void> _pumpApp(WidgetTester tester, _MemoryProgressStore store) async {
  final container = ProviderContainer(
    overrides: [progressStoreProvider.overrideWithValue(store)],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const _LocaleHarness(),
    ),
  );
}

/// 语言行的 ListTile：主题行也有「跟随系统」/「System」，断言必须限定在语言行内。
Finder _languageRow() =>
    find.ancestor(of: find.byIcon(Icons.language), matching: find.byType(ListTile));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('设置页选择 English 后文案立即切换为英文', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final store = _MemoryProgressStore(const AppSettings(locale: 'zh'));
    await _pumpApp(tester, store);
    await tester.pumpAndSettle();

    expect(find.text('界面语言'), findsOneWidget);
    expect(find.descendant(of: _languageRow(), matching: find.text('跟随系统')),
        findsOneWidget);
    expect(find.text('Language'), findsNothing);
    expect(LocaleSettings.currentLocale, AppLocale.zh);

    await tester.tap(find.widgetWithText(ChoiceChip, 'English'));
    await tester.pumpAndSettle();

    // 真实写入链路：设置值落库 + slang 单例切换 + MaterialApp.locale 切换。
    expect(store.settings.locale, 'en');
    expect(LocaleSettings.currentLocale, AppLocale.en);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).locale,
        const Locale('en'));
    expect(find.text('Language'), findsOneWidget);
    expect(find.descendant(of: _languageRow(), matching: find.text('System')),
        findsOneWidget);
    expect(find.text('界面语言'), findsNothing);

    // 再切回中文，验证双向切换不是单向副作用。
    await tester.tap(find.widgetWithText(ChoiceChip, '中文'));
    await tester.pumpAndSettle();
    expect(store.settings.locale, 'zh');
    expect(LocaleSettings.currentLocale, AppLocale.zh);
    expect(find.text('界面语言'), findsOneWidget);
  });

  testWidgets('启动即为英文时不闪中文', (tester) async {
    final store = _MemoryProgressStore(const AppSettings(locale: 'en'));
    await _pumpApp(tester, store);

    // 同步完成前的第一帧必须是空的：若 AppLocaleScope 不在
    // TranslationProvider 之上，这里会先渲染出中文文案。
    expect(find.text('界面语言'), findsNothing);
    expect(find.text('Language'), findsNothing);

    await tester.pumpAndSettle();
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('界面语言'), findsNothing);
    expect(LocaleSettings.currentLocale, AppLocale.en);
  });

  testWidgets('跟随系统：按设备语言解析，且设备语言变化时跟随', (tester) async {
    tester.platformDispatcher.localesTestValue = <Locale>[const Locale('en', 'US')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    final store = _MemoryProgressStore(const AppSettings()); // locale: system
    await _pumpApp(tester, store);
    await tester.pumpAndSettle();

    expect(find.text('Language'), findsOneWidget);
    expect(LocaleSettings.currentLocale, AppLocale.en);
    expect(LocaleSettings.instance.listenToDeviceLocale, isTrue);

    // 系统语言切到中文后，TranslationProvider 作为 WidgetsBindingObserver
    // 会收到 didChangeLocales 并跟随。
    tester.platformDispatcher.localesTestValue = <Locale>[const Locale('zh', 'CN')];
    await tester.pumpAndSettle();

    expect(find.text('界面语言'), findsOneWidget);
    expect(LocaleSettings.currentLocale, AppLocale.zh);
  });
}
