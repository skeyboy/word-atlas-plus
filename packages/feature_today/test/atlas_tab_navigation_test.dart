import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart';
import 'package:word_atlas_feature_galaxy/feature_galaxy.dart';
import 'package:word_atlas_feature_today/feature_today.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 回归：从「今日」跳「图鉴」tab 带筛选时，不能给根栈压入第二个 shell。
///
/// 缺陷现场：三处调用点用 `context.router.pushPath('/atlas?...')`。图鉴是
/// shell 的 tab 子路由，按 path push 匹配到 `[MainShell(children: Atlas)]`，
/// 于是根栈 pageCount 1→2：返回键要多按一次、同一 tab 两份实例。
///
/// 现方案：`TabsRouter.setActiveIndex(1)` 切页 + `atlasNavRequestProvider`
/// 把 topic/level/view 交给常驻的 `AtlasPage`。断言三项：pageCount 恒为 1、
/// 反复跳转筛选逐次生效且不叠加、返回键一次回到进入前的页面（今日）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _TestRouter router;
  late _FakeStore store;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  Future<void> pumpHarness(WidgetTester tester) async {
    // 图鉴星图视图在 800x600 下会溢出（与本缺陷无关），用桌面尺寸避免噪音。
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    router = _TestRouter();
    store = _FakeStore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          progressStoreProvider.overrideWithValue(store),
          atlasSourceProvider.overrideWithValue(_FakeAtlasSource()),
        ],
        child: TranslationProvider(
          child: MaterialApp.router(routerConfig: router.config()),
        ),
      ),
    );
    await settle(tester);
  }

  /// shell 自身在 tab 切换后仍然存活，用它取 tabs 控制器与容器。
  /// （非当前 tab 的页面会被卸载，不能拿 TodayPage 的 element 当锚点。）
  Finder shellScaffold() => find.byType(Scaffold).first;

  TabsRouter tabsOf(WidgetTester tester) =>
      AutoTabsRouter.of(tester.element(shellScaffold()));

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(shellScaffold()), listen: false);

  AtlasState atlasState(WidgetTester tester) =>
      containerOf(tester).read(atlasControllerProvider).requireValue;

  /// 从「今日」发起一次跳转（真实调用点就是 TodayPage 内的这两个回调）。
  void jump(WidgetTester tester, {String? topic, String? level, String? view}) {
    openAtlasTab(
      tester.element(find.byType(TodayPage)),
      topic: topic,
      level: level,
      view: view,
    );
  }

  Future<void> back(WidgetTester tester) async {
    // 系统返回走 AutoRouterDelegate.popRoute() → maybePopTop()。
    await router.maybePopTop();
    await settle(tester);
  }

  testWidgets('跳转到图鉴 tab 不压栈，topic 生效', (tester) async {
    await pumpHarness(tester);
    expect(router.pageCount, 1);
    expect(tabsOf(tester).activeIndex, 0);
    expect(find.byType(TodayPage), findsOneWidget);

    jump(tester, topic: 'weather', view: 'grid');
    await settle(tester);

    expect(router.pageCount, 1, reason: '不能在根栈压入第二个 shell');
    expect(tabsOf(tester).activeIndex, 1, reason: '应切到图鉴 tab');
    expect(atlasState(tester).topic, 'weather', reason: '?topic= 必须传到筛选');
  });

  testWidgets('多次跳转不叠加，每次筛选都生效', (tester) async {
    await pumpHarness(tester);

    jump(tester, topic: 'weather', view: 'grid');
    await settle(tester);
    expect(atlasState(tester).topic, 'weather');
    await back(tester);
    expect(tabsOf(tester).activeIndex, 0);

    // 第二次从今日点另一个话题：不能因为上一次跳转而静默失效。
    jump(tester, topic: 'education', view: 'grid');
    await settle(tester);
    expect(router.pageCount, 1, reason: '多次跳转仍只能有一个 shell');
    expect(
      atlasState(tester).topic,
      'education',
      reason: '第二次点击的话题必须生效，而不是被丢弃',
    );
    await back(tester);

    jump(tester, view: 'galaxy');
    await settle(tester);
    expect(router.pageCount, 1);
    expect(find.byType(GalaxyView), findsOneWidget, reason: '?view=galaxy 应生效');
    await back(tester);

    jump(tester, level: 'B1');
    await settle(tester);
    expect(router.pageCount, 1);
    expect(atlasState(tester).level, 'B1', reason: '?level= 应生效');
  });

  testWidgets('返回键一次回到进入前的页面（今日）', (tester) async {
    await pumpHarness(tester);

    jump(tester, topic: 'weather', view: 'grid');
    await settle(tester);
    expect(tabsOf(tester).activeIndex, 1);

    await back(tester);

    expect(router.pageCount, 1, reason: '返回不应把 shell 弹掉或留下副本');
    expect(
      tabsOf(tester).activeIndex,
      0,
      reason: '一次返回应回到进入前的「今日」tab',
    );
    expect(find.byType(TodayPage), findsOneWidget);
  });
}

/// 最小 shell：与宿主一致的两个 tab 顺序（Today=0, Atlas=1）与 homeIndex。
class _TestShell extends StatelessWidget {
  const _TestShell();

  @override
  Widget build(BuildContext context) {
    return AutoTabsRouter(
      homeIndex: 0,
      routes: const [_TodayTab(), _AtlasTab()],
      builder: (context, child) => Scaffold(body: child),
    );
  }
}

class _ShellRoute extends PageRouteInfo<void> {
  const _ShellRoute() : super(name);
  static const String name = 'TestShell';
  static PageInfo page = PageInfo(name, builder: (_) => const _TestShell());
}

class _TodayTab extends PageRouteInfo<void> {
  const _TodayTab() : super(name);
  static const String name = 'Today';
  static PageInfo page = PageInfo(name, builder: (_) => const TodayPage());
}

class _AtlasTab extends PageRouteInfo<void> {
  const _AtlasTab() : super(name);
  static const String name = 'Atlas';
  static PageInfo page = PageInfo(name, builder: (_) => const AtlasPage());
}

class _TestRouter extends RootStackRouter {
  @override
  List<AutoRoute> get routes => [
    AutoRoute(
      page: _ShellRoute.page,
      initial: true,
      children: [
        AutoRoute(page: _TodayTab.page, initial: true),
        AutoRoute(page: _AtlasTab.page, path: 'atlas'),
      ],
    ),
  ];
}

class _FakeStore implements ProgressStore {
  AppSettings _settings = const AppSettings(onboarded: true);
  Progress _progress = const Progress();

  @override
  Progress get progress => _progress;

  @override
  AppSettings get settings => _settings;

  @override
  Future<void> saveProgress(Progress progress) async => _progress = progress;

  @override
  Future<void> saveSettings(AppSettings settings) async => _settings = settings;

  @override
  Future<void> clear() async {}

  @override
  String exportBackup() => '{}';

  @override
  String exportAllBackups() => '{}';

  @override
  bool importBackup(String json) => false;

  @override
  int importedDatasetCount() => 0;
}

class _FakeAtlasSource implements AtlasSource {
  @override
  Future<AtlasInfo> loadIndex() async => const AtlasInfo(
        id: 'word-atlas-open',
        name: 'tab-nav',
        count: 2,
        examples: 2,
        illustrated: 2,
        topics: [
          ['weather', 'Weather'],
          ['education', 'Education'],
        ],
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
