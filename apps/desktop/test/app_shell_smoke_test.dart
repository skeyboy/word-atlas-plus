import 'dart:async';
import 'dart:convert';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_desktop/src/di.dart';
import 'package:word_atlas_desktop/src/router.dart';
import 'package:word_atlas_desktop/src/routes.dart';
import 'package:word_atlas_desktop/src/shell.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart';
import 'package:word_atlas_feature_learn/feature_learn.dart';
import 'package:word_atlas_feature_me/feature_me.dart';
import 'package:word_atlas_feature_practice/feature_practice.dart';
import 'package:word_atlas_feature_reading/feature_reading.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 桌面端 App 冒烟测试（widget 级，替代无法执行的 GUI 手工冒烟）：
/// 五个主 tab（今日/图鉴/书房/练习/我的）均可进入，书房可进入短文列表
/// 与文章页，/learn 顶层全屏路由可达。
///
/// 网络端口用本文件内的假数据源替换（在 configureDependencies 之前注册，
/// 其 isRegistered 防重复注册会让真实 Remote 实现不再覆盖），避免测试
/// 触发真实网络。业务包与 mobile 完全共享，页面逻辑即线上逻辑。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    // onboarded=true 跳过导览遮罩；splashDate 指向未来跳过星光开场。
    SharedPreferences.setMockInitialValues(<String, Object>{
      'word-atlas:settings':
          jsonEncode(<String, Object>{'onboarded': true, 'splashDate': '2099-12-31'}),
    });
    await appLocator.reset();
    // 先注册假数据源，configureDependencies 的 isRegistered 守卫会保留它们。
    appLocator.registerLazySingleton<AtlasSource>(() => _FakeAtlasSource());
    appLocator.registerLazySingleton<ReadingSource>(() => _FakeReadingSource());
    await configureDependencies();
    await appLocator<LocalProgressStore>().initialize();
  });

  Future<void> pumpApp(WidgetTester tester, {ThemeData? theme}) async {
    final router = AppRouter();
    await tester.pumpWidget(
      ProviderScope(
        child: TranslationProvider(
          child: MaterialApp.router(theme: theme, routerConfig: router.config()),
        ),
      ),
    );
    // 多帧推进路由/导航动画；不用 pumpAndSettle，避免加载动画导致不收敛。
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
    return;
  }

  void switchTab(WidgetTester tester, String label) {
    // desktop shell 用 _DesktopSidebar（mobile 才是 NavigationBar）；
    // FocusableActionDetector 位于 AutoTabsRouter 的 builder 内部，
    // 其 context 才能取到 tabs 控制器。
    final tabs = AutoTabsRouter.of(
      tester.element(find.byType(FocusableActionDetector)),
    );
    tabs.setActiveIndex(const {
      '今日': 0,
      '图鉴': 1,
      '书房': 2,
      '练习': 3,
      '我的': 4,
    }[label]!);
  }

  testWidgets('桌面 shell 渲染且五个主导航项存在', (tester) async {
    await pumpApp(tester);

    expect(find.byType(MainShell), findsOneWidget);
    for (final icon in [
      Icons.today,
      Icons.auto_stories,
      Icons.menu_book,
      Icons.keyboard,
      Icons.person,
    ]) {
      expect(find.byIcon(icon), findsWidgets,
          reason: '侧边栏导航应包含 $icon');
    }
    expect(find.text('今日'), findsWidgets);
  });

  testWidgets('书房 tab：短文列表与文章页可达', (tester) async {
    await pumpApp(tester);

    switchTab(tester, '书房');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(ReadingPage), findsOneWidget);
    // 短文 / 原版书 双 tab 壳
    expect(find.text('短文'), findsOneWidget);
    expect(find.text('原版书'), findsOneWidget);
    // 假数据源提供的一篇短文出现在列表中
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('A Day of Rain'), findsOneWidget);

    // 进入文章页
    await tester.tap(find.text('A Day of Rain'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(find.byType(ArticlePage), findsOneWidget);
    // 正文按词分 token 渲染（reading_parser），不做整句文本断言；
    // 标题应同时出现在列表与文章页。
    expect(find.text('A Day of Rain'), findsWidgets);
  });

  testWidgets('图鉴 / 我的 tab 可达', (tester) async {
    await pumpApp(tester);

    switchTab(tester, '图鉴');
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(find.byType(AtlasPage), findsOneWidget);

    switchTab(tester, '我的');
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(find.byType(MePage), findsOneWidget);

    // 偏好监听已移入 build 后，练习页也应能在 widget 级冒烟中挂载。
    switchTab(tester, '练习');
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(find.byType(PracticePage), findsOneWidget);
  });

  testWidgets('/learn 顶层全屏路由可达并可返回', (tester) async {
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

    unawaited(router.push(const LearnRoute()));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(find.byType(LearnPage), findsOneWidget);

    router.pop();
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(find.byType(MainShell), findsOneWidget);
  });

  Finder sidebarFinder() => find.byWidgetPredicate(
        (widget) =>
            widget is AnimatedContainer &&
            widget.duration == const Duration(milliseconds: 180),
      );

  testWidgets('桌面侧栏与选中态复用 mobile 主题令牌', (tester) async {
    await pumpApp(tester, theme: AppTheme.light());

    final theme = Theme.of(tester.element(find.byType(MainShell)));
    expect(sidebarFinder(), findsOneWidget);
    expect(
      find.descendant(
        of: sidebarFinder(),
        matching: find.byWidgetPredicate((widget) {
          final decoration = widget is DecoratedBox ? widget.decoration : null;
          return decoration is BoxDecoration &&
              decoration.color == theme.colorScheme.surfaceContainerHighest;
        }),
      ),
      findsOneWidget,
      reason: '侧栏背景应与 mobile NavigationBar 的 palette.card 取同一 ColorScheme 令牌',
    );

    final indicator = theme.navigationBarTheme.indicatorColor;
    expect(indicator, isNotNull, reason: 'AppTheme 应显式设置 indicatorColor');
    final selectedMaterial = tester.widget<Material>(
      find.descendant(
        of: sidebarFinder(),
        matching: find.byWidgetPredicate(
          (widget) => widget is Material && widget.color == indicator,
        ),
      ),
    );
    expect(
      selectedMaterial.color,
      indicator,
      reason: '选中态应与 mobile 指示器共用 palette.accentSoft 令牌',
    );

    final label = tester.widget<Text>(
      find.descendant(of: sidebarFinder(), matching: find.text('今日')),
    );
    expect(label.style?.fontSize, theme.textTheme.labelLarge?.fontSize);
  });

  testWidgets('Ctrl+数字 在无输入框焦点时可切 tab', (tester) async {
    await pumpApp(tester, theme: AppTheme.light());
    final tabs = AutoTabsRouter.of(
      tester.element(find.byType(FocusableActionDetector)),
    );
    expect(tabs.activeIndex, 0);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pump();

    expect(tabs.activeIndex, 2, reason: 'Ctrl+3 应切到第 3 个 tab（书房）');
  });

  testWidgets('输入框聚焦时 Ctrl+数字 不抢占 tab', (tester) async {
    await pumpApp(tester, theme: AppTheme.light());
    final tabs = AutoTabsRouter.of(
      tester.element(find.byType(FocusableActionDetector)),
    );

    // 切到图鉴 tab，其搜索框是真实 TextField。
    tabs.setActiveIndex(1);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(tabs.activeIndex, 1);

    final searchField = find.byType(TextField);
    expect(searchField, findsOneWidget);
    await tester.tap(searchField);
    await tester.pump();

    final focused = FocusManager.instance.primaryFocus?.context;
    expect(focused, isNotNull);
    expect(
      focused!.widget is EditableText ||
          focused.findAncestorWidgetOfExactType<EditableText>() != null,
      isTrue,
      reason: '搜索框应已获得输入焦点',
    );

    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pump();

    expect(tabs.activeIndex, 1, reason: '输入框聚焦时 Ctrl+3 不应切 tab');
  });

  test('Practice 变体表随共享包在 desktop 生效（395 条）', () {
    expect(kPracticeVariantPairs.length, greaterThanOrEqualTo(395));
  });
}

class _FakeAtlasSource implements AtlasSource {
  @override
  Future<AtlasInfo> loadIndex() async => const AtlasInfo(
        id: 'word-atlas-open',
        name: 'smoke',
        count: 2,
        examples: 2,
        illustrated: 2,
        topics: [],
        cefr: ['A1', 'B1'],
      );

  @override
  Future<List<WordRef>> loadWordRefs() async => const <WordRef>[];

  @override
  Future<List<WordEntry>> loadChunk(int chunkIndex) async => const <WordEntry>[];

  @override
  String imageUrl(String id, {bool thumb = false}) => 'https://smoke.local/$id';

  @override
  String? audioUrl(String id, String kind, int mediaFlags) => null;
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
