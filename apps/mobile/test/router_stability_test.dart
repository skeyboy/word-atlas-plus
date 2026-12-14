import 'dart:async';
import 'dart:convert';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart';
import 'package:word_atlas_feature_books/feature_books.dart';
import 'package:word_atlas_feature_learn/feature_learn.dart';
import 'package:word_atlas_feature_me/feature_me.dart';
import 'package:word_atlas_feature_reading/feature_reading.dart';
import 'package:word_atlas_feature_today/feature_today.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_mobile/src/app.dart';
import 'package:word_atlas_mobile/src/di.dart';
import 'package:word_atlas_mobile/src/router.dart';
import 'package:word_atlas_mobile/src/routes.dart';
import 'package:word_atlas_mobile/src/shell.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 路由稳定性回归（mobile 宿主，契约与 desktop 同源）：
/// `AppSettings` 任意变更（主题 / 词库 / 每日新词…）都只能重建 `WordAtlasApp`，
/// 不能重建 router 与它的 delegate。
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
    appLocator.registerLazySingleton<BooksSource>(() => _FakeBooksSource());
    await configureDependencies();
    await appLocator<LocalProgressStore>().initialize();
    // 书架离线角标会触发 path_provider（widget 测试无插件）；移除管理器后
    // BooksView 自动隐藏离线入口，与本组路由断言无关。
    if (appLocator.isRegistered<BookOfflineManager>()) {
      await appLocator.unregister<BookOfflineManager>();
    }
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
      tester.element(find.byType(NavigationBar)),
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
      tester.element(find.byType(NavigationBar)),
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
    final tabs = AutoTabsRouter.of(tester.element(find.byType(NavigationBar)));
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
    final tabs = AutoTabsRouter.of(
      tester.element(find.byType(NavigationBar)),
    );
    tabs.setActiveIndex(2);
    await settle(tester);
    expect(find.byType(ReadingPage), findsOneWidget);
    final before = router.pageCount;

    // 深链没有 args，id 只能由 PageInfo.builder 的 orElse 从 path 回填。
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
      tester.element(find.byType(NavigationBar)),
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

  testWidgets('章节页「返回书架」回到书房的原版书子页，不落回今日', (tester) async {
    final container = await pumpApp(tester);
    final router = container.read(appRouterProvider);
    final tabs = AutoTabsRouter.of(tester.element(find.byType(NavigationBar)));
    expect(tabs.activeIndex, 0, reason: '前提：深链进入前停在今日 tab');

    // 深链形态：MainShell(今日) → Chapter。旧实现 popUntil(isFirst) 会把
    // 用户丢回今日，而不是书架。
    unawaited(router.pushPath('/books/gulliver/chapter/1'));
    await settle(tester, frames: 8);
    expect(find.byType(ChapterPage), findsOneWidget);
    expect(router.currentPath, startsWith('/books/gulliver/chapter/1'));

    final chapterScroll = find
        .descendant(
          of: find.byType(ChapterPage),
          matching: find.byType(Scrollable),
        )
        .first;
    final back = find.descendant(
      of: find.byType(ChapterPage),
      matching: find.byType(OutlinedButton),
    );
    await tester.scrollUntilVisible(back, 320, scrollable: chapterScroll);
    await tester.tap(back);
    await settle(tester, frames: 8);

    expect(router.pageCount, 1, reason: '书架是 shell 的 tab，不能再压一层 /books');
    expect(tabs.activeIndex, 2, reason: '必须落在书房 tab，而不是根栈底的今日');
    expect(find.byType(ReadingPage), findsOneWidget);
    expect(find.byType(BooksView), findsOneWidget, reason: '树里只能有一份书架');
    expect(find.byType(ChapterPage), findsNothing);
    expect(find.byType(BookChaptersPage), findsNothing);
    expect(
      tester.widget<TabBar>(find.byType(TabBar)).controller!.index,
      1,
      reason: '书房内层必须切到「原版书」子 tab',
    );
  });

  testWidgets('书架「继续上次朗读」恢复到上次的章节与句子', (tester) async {
    final store = appLocator<LocalProgressStore>();
    await store.saveProgress(
      const Progress(
        books: BooksProgress(
          audio: <String, BookAudioPos>{
            'gulliver': BookAudioPos(
              book: 'gulliver',
              ch: 1,
              pid: 'p1',
              sentence: 1,
              index: 1,
              total: 3,
              lang: 'en',
              offsetMs: 400,
              at: 1767225600000,
            ),
          },
        ),
      ),
    );

    final container = await pumpApp(tester);
    final router = container.read(appRouterProvider);
    final tabs = AutoTabsRouter.of(tester.element(find.byType(NavigationBar)));
    tabs.setActiveIndex(2);
    await settle(tester);
    // 切到「原版书」子 tab（不依赖界面语言）。
    await tester.tap(
      find
          .descendant(of: find.byType(TabBar), matching: find.byType(Tab))
          .at(1),
    );
    await settle(tester);

    final entry = find.byIcon(Icons.headphones);
    expect(entry, findsOneWidget, reason: '书架顶部应出现「继续上次朗读」入口');

    await tester.tap(entry);
    await settle(tester, frames: 8);

    expect(router.currentPath, startsWith('/books/gulliver/chapter/1'));
    expect(find.byType(ChapterPage), findsOneWidget);
    expect(
      find.text('2 / 3'),
      findsOneWidget,
      reason: '恢复后播放器应定位到第 2 句（共 3 句），而不是句首',
    );

    // 退出章节时 dispose 补写一次，位置（含句内偏移）必须落回真实 store。
    router.pop();
    await settle(tester);
    final saved =
        appLocator<LocalProgressStore>().progress.books.audio['gulliver']!;
    expect(saved.ch, 1);
    expect(saved.pid, 'p1');
    expect(saved.sentence, 1);
    expect(saved.offsetMs, 400);
    expect(
      saved.at,
      greaterThan(1767225600000),
      reason: '退出章节必须真的写回一次，而不是保留旧时间戳',
    );
  });

  testWidgets('冷启动先显示启动页，倒计时中不进 tabbar', (tester) async {
    // deepLinkBuilder 是 FutureOr：首帧后需多 pump 几帧让 navigateAll 落定。
    // 时长给足 30s，保证整段断言期间倒计时不会结束。
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          startupDurationProvider.overrideWithValue(const Duration(seconds: 30)),
        ],
        child: const WordAtlasApp(),
      ),
    );
    await settle(tester);
    expect(find.byType(StartupSplashPage), findsOneWidget);
    expect(find.byType(MainShell), findsNothing);
  });

  testWidgets('倒计时结束进入 tabbar，启动页被 replaceAll 移出栈', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          startupDurationProvider.overrideWithValue(const Duration(milliseconds: 120)),
        ],
        child: const WordAtlasApp(),
      ),
    );
    await settle(tester, frames: 2);
    expect(find.byType(StartupSplashPage), findsOneWidget);

    // 推进超过倒计时：replaceAll 进入 MainShell，启动页消失。
    await settle(tester, frames: 8);
    expect(find.byType(MainShell), findsOneWidget);
    expect(find.byType(StartupSplashPage), findsNothing);

    final router = ProviderScope.containerOf(
      tester.element(find.byType(WordAtlasApp)),
      listen: false,
    ).read(appRouterProvider);
    // 关键契约：导航栈里没有 Startup（replaceAll 而非 push）。
    expect(
      router.stack.any((p) => p.routeData.name == 'Startup'),
      isFalse,
      reason: '启动页必须被 replaceAll 移出栈，否则返回键会回到启动页',
    );
    expect(router.pageCount, 1);
    expect(router.currentPath, '/');

    // 在 tabbar 里按系统返回也不会回到启动页。
    unawaited(router.maybePopTop());
    await settle(tester);
    expect(find.byType(StartupSplashPage), findsNothing);
  });

  testWidgets('启动页 override 为零时长时首帧即放行到 tabbar', (tester) async {
    final container = await pumpApp(tester);
    // 导航栈在首帧就已替换为 MainShell；页面转场动画会短暂残留旧页 widget，
    // 故这里断言栈与最终页面，而非 widget 的瞬时数量。
    final router = container.read(appRouterProvider);
    expect(router.stack.map((p) => p.routeData.name), ['MainShell']);
    expect(router.currentPath, '/');
    await settle(tester, frames: 4);
    expect(find.byType(StartupSplashPage), findsNothing);
    expect(find.byType(MainShell), findsOneWidget);
  });

  test('深链 /startup 可独立解析到启动页路由', () {
    final router = AppRouter();
    final match = router.matcher.match('/startup');
    expect(match, isNotNull);
    expect(match!.last.name, 'Startup');
  });

  test('路由表与 desktop 共享同一张黄金表（含 tab 顺序与 path 约定）', () {
    final router = AppRouter();

    final pageRoutes = router.routes.where((r) => r is! RedirectRoute).toList();
    final top = <String, String>{
      for (final r in pageRoutes) r.name: r.path,
    };
    expect(top, {
      'Startup': '/startup',
      'MainShell': '/',
      'Learn': '/learn',
      'Settings': '/settings',
      'Books': '/books',
      'BookDetail': '/books/:id',
      'Chapter': '/books/:id/chapter/:chapter',
      'Article': '/article/:id',
      'Listening': '/listen/:id/:chapter',
    });

    // 启动页是唯一 initial 根路由；MainShell 退为普通根路由，冷启动先显示启动页。
    final startup = pageRoutes.first;
    expect(startup.name, 'Startup');
    expect(startup.initial, isTrue);
    expect(startup.path, '/startup');
    final shell = pageRoutes[1];
    expect(shell.name, 'MainShell');
    expect(shell.initial, isFalse);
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

class _FakeBooksSource implements BooksSource {
  static const Book _book = Book(
    id: 'gulliver',
    title: 'Gulliver\'s Travels',
    titleZh: '格列佛游记',
    author: 'Jonathan Swift',
    authorZh: '乔纳森·斯威夫特',
    year: 1726,
    accent: 'uk',
    level: 'B2',
    chapterCount: 1,
    cover: 'cover/gulliver.jpg',
    coverSmall: 'cover/gulliver-480.jpg',
    chapters: <ChapterMeta>[
      ChapterMeta(
        n: 1,
        label: 'Chapter 1',
        labelZh: '第一章',
        words: 60,
        minutes: 2,
        audio: true,
      ),
    ],
    firstLine: 'My father had a small estate.',
    firstLineZh: '我父亲有一小笔产业。',
    blurbZh: '格列佛出海遇险，来到小人国。',
    tone: 'voyage',
  );

  @override
  Future<BooksIndex> loadIndex() async =>
      const BooksIndex(books: <Book>[_book]);

  @override
  Future<Chapter> loadChapter(String bookId, int chapter) async =>
      const Chapter(
        book: 'gulliver',
        n: 1,
        label: 'Chapter 1',
        labelZh: '第一章',
        paras: <Paragraph>[
          Paragraph(
            id: 'p1',
            kind: ParagraphKind.p,
            en: 'Hello world again',
            zh: '你好，世界又见面了。',
            sents: <SentenceSpan>[
              SentenceSpan(a: 0, b: 5, t0: 0, t1: 1),
              SentenceSpan(a: 5, b: 11, t0: 1, t1: 2),
              SentenceSpan(a: 11, b: 16, t0: 2, t1: 3),
            ],
            audio: 'audio/p1.mp3',
            words: <WordToken>[],
          ),
        ],
      );

  @override
  String coverUrl(String bookId, {bool thumb = false}) =>
      'https://test.local/$bookId-cover.png';

  @override
  String? audioUrl(String bookId, int chapter, String pid, {bool zh = false}) =>
      'https://test.local/$bookId/$chapter/$pid${zh ? '-zh' : ''}.mp3';

  @override
  Future<void> prefetch(String bookId, int chapter) async {}

  @override
  Future<BooksCacheInfo> cacheInfo() async => BooksCacheInfo.empty;

  @override
  Future<void> clearCache() async {}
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
