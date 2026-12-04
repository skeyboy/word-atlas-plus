import 'dart:async';
import 'dart:convert';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_desktop/src/app.dart';
import 'package:word_atlas_desktop/src/di.dart';
import 'package:word_atlas_desktop/src/router.dart';
import 'package:word_atlas_desktop/src/routes.dart';
import 'package:word_atlas_desktop/src/shell.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart';
import 'package:word_atlas_feature_learn/feature_learn.dart';
import 'package:word_atlas_feature_me/feature_me.dart';
import 'package:word_atlas_feature_reading/feature_reading.dart';
import 'package:word_atlas_feature_today/feature_today.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 路由稳定性回归：`AppSettings` 任意变更（主题 / 词库 / 每日新词…）都只能
/// 重建 `WordAtlasApp`，不能重建 router 与它的 delegate。
///
/// 缺陷现场：`app.dart` 曾写成 `routerConfig: AppRouter().config()`，而
/// auto_route 11.2.0 的 `delegate()` 是按 router 实例缓存的
/// （`_lazyRootDelegate ??= ...`）。每次设置变更都会 new 一个 router →
/// new 一个空 delegate → `Router` 用空 stack 重建 Navigator，表现为整个应用
/// 重启：导航栈回到 initial route、当前 tab 归零、滚动位置丢失。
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
    appLocator.registerLazySingleton<AtlasSource>(() => _FakeAtlasSource());
    appLocator.registerLazySingleton<ReadingSource>(() => _FakeReadingSource());
    await configureDependencies();
    await appLocator<LocalProgressStore>().initialize();
  });

  Future<void> settle(WidgetTester tester, {int frames = 6}) async {
    // 不 pumpAndSettle：页面里有加载动画，等待会不收敛。
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  Future<ProviderContainer> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: WordAtlasApp()));
    await settle(tester);
    return ProviderScope.containerOf(
      tester.element(find.byType(WordAtlasApp)),
      listen: false,
    );
  }

  /// 模拟设置页的写入路径：ProgressStore.saveSettings + invalidate，
  /// 与 `MeController.updateSettings` / `LearningSection` 完全一致。
  Future<void> changeSettings(
    WidgetTester tester,
    ProviderContainer container,
    AppSettings Function(AppSettings current) patch,
  ) async {
    final store = appLocator<LocalProgressStore>();
    await store.saveSettings(patch(store.settings));
    container.invalidate(appSettingsProvider);
    await tester.pump();
    await settle(tester);
  }

  testWidgets('router 实例与 delegate 在设置变更前后保持同一个对象', (tester) async {
    final container = await pumpApp(tester);

    final router = container.read(appRouterProvider);
    final delegate = router.delegate();
    expect(
      identical(container.read(appRouterProvider), router),
      isTrue,
      reason: 'appRouterProvider 必须是应用级单例，重复读取应返回同一实例',
    );
    // 挂载中的 Router 必须真的在用这个单例的 delegate，而不只是 provider 里存了一份。
    expect(
      identical(_mountedDelegate(tester), delegate),
      isTrue,
      reason: 'app.dart 的 routerConfig 必须来自 appRouterProvider',
    );

    await changeSettings(
      tester,
      container,
      (s) => s.copyWith(theme: AppTheme.aurora, dailyNew: s.dailyNew + 3),
    );

    expect(
      identical(container.read(appRouterProvider), router),
      isTrue,
      reason: '设置变更不允许产生新的 AppRouter',
    );
    expect(
      identical(router.delegate(), delegate),
      isTrue,
      reason: '设置变更不允许产生新的 AutoRouterDelegate（否则 Navigator 会重建）',
    );
    expect(
      identical(_mountedDelegate(tester), delegate),
      isTrue,
      reason: '设置变更后挂载中的 Router 仍必须持有同一个 delegate',
    );
  });

  testWidgets('在 /me tab 里改主题与词库：停留原 tab，页面与滚动位置保持', (tester) async {
    final container = await pumpApp(tester);

    // 切到「我的」：tab 索引 4，不是 initial 的 0。
    final tabs = AutoTabsRouter.of(
      tester.element(find.byType(FocusableActionDetector)),
    );
    tabs.setActiveIndex(4);
    await settle(tester);
    expect(find.byType(MePage), findsOneWidget);
    expect(find.byType(TodayPage), findsNothing);

    // 滚动设置列表，记录偏移；设置变更后必须停留在原页面同一位置。
    final meList = find
        .descendant(of: find.byType(MePage), matching: find.byType(Scrollable))
        .first;
    await tester.drag(meList, const Offset(0, -240));
    await settle(tester, frames: 3);
    final scrolled = tester.state<ScrollableState>(meList).position.pixels;
    expect(scrolled, greaterThan(0), reason: '前提：我的页应可滚动');

    await changeSettings(
      tester,
      container,
      (s) => s.copyWith(theme: AppTheme.starlight, dataset: 'private'),
    );

    expect(tabs.activeIndex, 4, reason: '改设置后 activeIndex 不能回到 0');
    expect(find.byType(MePage), findsOneWidget, reason: '改设置后应仍在 /me');
    expect(find.byType(TodayPage), findsNothing);
    expect(
      tester.state<ScrollableState>(meList).position.pixels,
      scrolled,
      reason: '改设置不应重建页面，滚动位置必须保持',
    );
    // 主题确实生效（不能因为「防止重建」把 theme 冻结）。
    // starlight 的 modeOf 跟随系统亮度，测试环境为 light → 用 lightOf 取期望值。
    expect(
      Theme.of(tester.element(find.byType(MainShell))).colorScheme.primary,
      AppTheme.lightOf(AppTheme.starlight).colorScheme.primary,
      reason: '切到 starlight 主题后应立刻换肤',
    );

    // 还原 dataset，避免影响同进程后续逻辑。
    await changeSettings(
      tester,
      container,
      (s) => s.copyWith(dataset: 'open'),
    );
  });

  testWidgets('在非 tab 路由 /learn 里改设置：停留原页面，pop 后 tab 仍保留', (tester) async {
    final container = await pumpApp(tester);
    final router = container.read(appRouterProvider);

    final tabs = AutoTabsRouter.of(
      tester.element(find.byType(FocusableActionDetector)),
    );
    tabs.setActiveIndex(3); // 练习
    await settle(tester);

    unawaited(router.push(const LearnRoute()));
    await settle(tester, frames: 8);
    expect(find.byType(LearnPage), findsOneWidget);
    expect(router.currentPath, startsWith('/learn'));

    await changeSettings(
      tester,
      container,
      (s) => s.copyWith(dailyNew: s.dailyNew + 5),
    );

    expect(find.byType(LearnPage), findsOneWidget, reason: '改设置不能把 /learn 弹掉');
    expect(router.currentPath, startsWith('/learn'));

    router.pop();
    await settle(tester, frames: 8);
    expect(router.currentPath, isNot(startsWith('/learn')));
    expect(
      tabs.activeIndex,
      3,
      reason: '从 /learn 返回后应回到进入前的 tab，而不是回到初始 tab',
    );
  });

  testWidgets('今日 → 图鉴 tab 跳转：不压栈，返回一次回到今日', (tester) async {
    final container = await pumpApp(tester);
    final router = container.read(appRouterProvider);
    final tabs = AutoTabsRouter.of(tester.element(find.byType(FocusableActionDetector)));
    expect(
      tester
          .widget<AutoTabsRouter>(
            find.byWidgetPredicate((w) => w is AutoTabsRouter),
          )
          .homeIndex,
      0,
      reason: 'shell 必须设置 homeIndex=0，否则返回键回不到进入前的 tab',
    );
    expect(router.pageCount, 1);

    openAtlasTab(tester.element(find.byType(TodayPage)), view: 'grid');
    await settle(tester, frames: 8);

    expect(router.pageCount, 1, reason: '切 tab 不能给根栈压入第二个 MainShell');
    expect(tabs.activeIndex, 1);
    expect(find.byType(AtlasPage), findsOneWidget);

    // 系统返回：一次即回到今日，pageCount 不变。
    unawaited(router.maybePopTop());
    await settle(tester, frames: 8);
    expect(router.pageCount, 1);
    expect(tabs.activeIndex, 0, reason: '一次返回应回到进入前的 tab');
    expect(find.byType(TodayPage), findsOneWidget);
  });

  testWidgets('深链与重定向仍可解析：/atlas、/galaxy、/books/:id/chapter/1', (tester) async {
    final router = AppRouter();

    final atlas = router.matcher.match('/atlas');
    expect(atlas, isNotNull);
    expect((atlas!.last.children ?? const []).last.path, 'atlas');

    final galaxy = router.matcher.match('/galaxy');
    expect(galaxy, isNotNull);
    expect(
      galaxy!.any((m) => m.redirectedFrom == '/galaxy'),
      isTrue,
      reason: '/galaxy 应被 RedirectRoute 接住',
    );
    expect(
      (galaxy.last.children ?? const []).last.queryParams.getString('view'),
      'galaxy',
    );

    final chapter = router.matcher.match('/books/xx/chapter/1');
    expect(chapter, isNotNull);
    expect(chapter!.last.name, 'Chapter');
    expect(chapter.last.params.getString('id'), 'xx');
    expect(chapter.last.params.getInt('chapter'), 1);
  });

  testWidgets('文章深链 /article/:id 从 path 回填 id', (tester) async {
    final container = await pumpApp(tester);
    final router = container.read(appRouterProvider);
    // desktop 侧栏外壳用 FocusableActionDetector 承载全局快捷键与 tabs scope。
    final tabs = AutoTabsRouter.of(
      tester.element(find.byType(FocusableActionDetector)),
    );
    tabs.setActiveIndex(2);
    await settle(tester);
    expect(find.byType(ReadingPage), findsOneWidget);
    final before = router.pageCount;

    unawaited(router.pushPath('/article/r4-01'));
    await settle(tester, frames: 8);

    expect(find.byType(ArticlePage), findsOneWidget);
    expect(router.currentPath, startsWith('/article/r4-01'));
    expect(
      tester.widget<ArticlePage>(find.byType(ArticlePage)).id,
      'r4-01',
    );
    expect(router.pageCount, before + 1);
  });

  testWidgets('文章页 push/pop 后 tab 索引与页面栈不重置', (tester) async {
    final container = await pumpApp(tester);
    final router = container.read(appRouterProvider);
    final tabs = AutoTabsRouter.of(
      tester.element(find.byType(FocusableActionDetector)),
    );
    tabs.setActiveIndex(2);
    await settle(tester);
    final before = router.pageCount;
    expect(find.byType(ReadingPage), findsOneWidget);

    unawaited(router.pushPath('/article/r4-01'));
    await settle(tester, frames: 8);
    expect(find.byType(ArticlePage), findsOneWidget);
    expect(router.pageCount, before + 1);

    router.pop();
    await settle(tester, frames: 8);

    expect(router.pageCount, before, reason: 'pop 应只弹出文章页');
    expect(tabs.activeIndex, 2, reason: '必须回到进入前的书房 tab，而不是 0');
    expect(find.byType(ReadingPage), findsOneWidget);
    expect(router.currentPath, isNot(startsWith('/article')));
  });

  test('路由表与 mobile 共享同一张黄金表（含 tab 顺序与 path 约定）', () {
    final router = AppRouter();

    final pageRoutes = router.routes.where((r) => r is! RedirectRoute).toList();
    final top = <String, String>{
      for (final r in pageRoutes) r.name: r.path,
    };
    expect(top, {
      'MainShell': '',
      'Learn': '/learn',
      'Books': '/books',
      'BookDetail': '/books/:id',
      'Chapter': '/books/:id/chapter/:chapter',
      'Article': '/article/:id',
      'Listening': '/listen/:id/:chapter',
    });

    final shell = pageRoutes.first;
    expect(shell.name, 'MainShell');
    expect(shell.initial, isTrue);
    expect(
      [for (final c in shell.children ?? const <AutoRoute>[]) c.name],
      ['Today', 'Atlas', 'Read', 'Practice', 'Me'],
      reason: 'MainShell children 顺序必须与 shell 里 AutoTabsRouter 的 5 个 routes 一致',
    );
    expect(
      [for (final c in shell.children ?? const <AutoRoute>[]) c.path],
      ['', 'atlas', 'read', 'practice', 'me'],
      reason: '主 tab 子路由必须显式声明小写 path，且不能以 / 开头',
    );
    expect(
      [for (final c in shell.children ?? const <AutoRoute>[]) c.initial],
      [true, false, false, false, false],
    );

    final redirect = router.routes.whereType<RedirectRoute>().single;
    expect(redirect.path, '/galaxy');
    expect(redirect.redirectTo, '/atlas?view=galaxy');
  });
}

/// 取挂载中的 `Router` 真正持有的 delegate，用来判断 app.dart 是否复用了单例。
Object _mountedDelegate(WidgetTester tester) {
  final widget = tester
      .widgetList(find.byWidgetPredicate((w) => w is Router))
      .single as Router<dynamic>;
  return widget.routerDelegate;
}

class _FakeAtlasSource implements AtlasSource {
  @override
  Future<AtlasInfo> loadIndex() async => const AtlasInfo(
        id: 'word-atlas-open',
        name: 'router-stability',
        count: 2,
        examples: 2,
        illustrated: 2,
        topics: [],
        cefr: ['A1', 'B1'],
      );

  @override
  Future<List<WordRef>> loadWordRefs() async => const <WordRef>[];

  @override
  Future<List<WordEntry>> loadChunk(int chunkIndex) async =>
      const <WordEntry>[];

  @override
  String imageUrl(String id, {bool thumb = false}) => 'https://test.local/$id';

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
