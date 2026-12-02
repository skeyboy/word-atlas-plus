import 'dart:convert';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_desktop/src/di.dart';
import 'package:word_atlas_desktop/src/router.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 回归测试：离线角标查询（共享盘磁盘扫描）不得进入 ReadingController.build
/// 的等待链，否则短文列表首屏会一直停在 CircularProgressIndicator。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'word-atlas:settings': jsonEncode(<String, Object>{
        'onboarded': true,
        'splashDate': '2099-12-31',
      }),
    });
    await appLocator.reset();
    appLocator.registerLazySingleton<ReadingSource>(() => _FakeReadingSource());
    await configureDependencies();
    await appLocator<LocalProgressStore>().initialize();
  });

  testWidgets('书房列表首屏不因离线缓存扫描而卡在加载态', (tester) async {
    final router = AppRouter();
    await tester.pumpWidget(
      ProviderScope(
        child: TranslationProvider(
          child: MaterialApp.router(routerConfig: router.config()),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
    final tabs = AutoTabsRouter.of(
      tester.element(find.byType(FocusableActionDetector)),
    );
    tabs.setActiveIndex(2);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('A Day of Rain'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}

class _FakeReadingSource implements ReadingSource {
  @override
  Future<List<ReadingMeta>> loadReadingIndex() async => const [
        ReadingMeta(
          id: 'r4-01',
          title: 'A Day of Rain',
          titleZh: '雨日',
          topic: 'weather',
          cefr: 2,
          ids: ['w1'],
        ),
      ];

  @override
  Future<ReadingDetail> loadReading(String id) async => ReadingDetail(
        id: id,
        title: 'A Day of Rain',
        titleZh: '雨日',
        topic: 'weather',
        cefr: 2,
        ids: const ['w1'],
        paras: const ['It rained all day.'],
        zh: const ['下了一整天雨。'],
        quizzes: const [],
      );
}
