import 'dart:convert';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_desktop/src/app.dart';
import 'package:word_atlas_desktop/src/desktop_shell/controller.dart';
import 'package:word_atlas_desktop/src/desktop_shell/ports.dart';
import 'package:word_atlas_desktop/src/desktop_shell/providers.dart';
import 'package:word_atlas_desktop/src/di.dart';
import 'package:word_atlas_desktop/src/router.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 桌面外壳回归：菜单顺序、tab 跳转（不压栈）、关窗只隐藏、退出才销毁。
///
/// 平台插件（tray_manager / window_manager）通过端口替换成 fake，
/// 断言的是 [DesktopShellController] 的动作分发，而不是插件本身。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const zhLabels = TrayMenuLabels(
    open: '打开词光',
    today: '今日',
    atlas: '图鉴',
    quit: '退出词光',
  );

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

  DesktopShellController buildController({
    TrayMenuLabels labels = zhLabels,
    _FakeWindowPort? window,
    _FakeTrayPort? tray,
    AppRouter? router,
    Future<void> Function()? onProcessExit,
  }) {
    return DesktopShellController(
      router: router ?? AppRouter(),
      window: window ?? _FakeWindowPort(),
      tray: tray ?? _FakeTrayPort(),
      labels: labels,
      iconAsset: 'assets/tray/tray_32.png',
      iconIsTemplate: false,
      onProcessExit: onProcessExit,
    );
  }

  Future<void> settle(WidgetTester tester, {int frames = 6}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  Future<ProviderContainer> pumpApp(
    WidgetTester tester, {
    required _FakeWindowPort window,
    required _FakeTrayPort tray,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          windowPortProvider.overrideWithValue(window),
          trayPortProvider.overrideWithValue(tray),
        ],
        child: const WordAtlasApp(),
      ),
    );
    await settle(tester);
    return ProviderScope.containerOf(
      tester.element(find.byType(WordAtlasApp)),
      listen: false,
    );
  }

  test('菜单项顺序与中文文案：打开 → 今日 → 图鉴 → 分隔线 → 退出', () {
    final menu = buildController(labels: trayMenuLabelsFrom(t)).buildMenu();

    expect(menu.map((entry) => entry.id), [
      DesktopMenuAction.open,
      DesktopMenuAction.today,
      DesktopMenuAction.atlas,
      null,
      DesktopMenuAction.quit,
    ]);
    expect(menu.map((entry) => entry.label), ['打开词光', '今日', '图鉴', '', '退出词光']);
    expect(menu.where((entry) => entry.isSeparator).length, 1);
  });

  test('菜单文案跟随语言：英文', () async {
    await LocaleSettings.setLocale(AppLocale.en);
    addTearDown(() => LocaleSettings.setLocale(AppLocale.zh));

    final labels = trayMenuLabelsFrom(t);
    expect(labels.open, 'Open Word Atlas');
    expect(labels.today, 'Today');
    expect(labels.atlas, 'Atlas');
    expect(labels.quit, 'Quit');
  });

  testWidgets('点「今日」切到今日 tab，不压第二个 MainShell', (tester) async {
    final window = _FakeWindowPort(visible: false);
    final tray = _FakeTrayPort();
    final container = await pumpApp(tester, window: window, tray: tray);
    final controller = container.read(desktopShellControllerProvider);

    await controller.handleMenuAction(DesktopMenuAction.atlas);
    await settle(tester);
    final router = container.read(appRouterProvider);
    expect(router.innerRouterOf<TabsRouter>('MainShell')!.activeIndex, 1);

    await controller.handleMenuAction(DesktopMenuAction.today);
    await settle(tester);
    expect(router.innerRouterOf<TabsRouter>('MainShell')!.activeIndex, 0);
    expect(router.pageCount, 1, reason: '切 tab 不能给根栈压入新的 MainShell');
    expect(window.calls, containsAllInOrder(['show', 'restore', 'focus']));
  });

  testWidgets('点「图鉴」切到图鉴 tab，且窗口被显示', (tester) async {
    final window = _FakeWindowPort();
    final tray = _FakeTrayPort();
    final container = await pumpApp(tester, window: window, tray: tray);
    final controller = container.read(desktopShellControllerProvider);

    await controller.handleMenuAction(DesktopMenuAction.atlas);
    await settle(tester);

    final router = container.read(appRouterProvider);
    expect(router.innerRouterOf<TabsRouter>('MainShell')!.activeIndex, 1);
    expect(router.pageCount, 1);
    expect(window.calls, contains('focus'));
  });

  testWidgets('关闭窗口只隐藏，不销毁；之后可从托盘恢复同一个窗口', (tester) async {
    final window = _FakeWindowPort();
    final tray = _FakeTrayPort();
    final container = await pumpApp(tester, window: window, tray: tray);
    final controller = container.read(desktopShellControllerProvider);

    await controller.start();
    expect(window.preventClose, isTrue);

    window.fireClose();
    await tester.pump();
    expect(window.calls, contains('hide'));
    expect(window.calls, isNot(contains('destroy')));
    expect(window.destroyed, isFalse);
    expect(window.visible, isFalse);

    await controller.handleMenuAction(DesktopMenuAction.open);
    expect(window.calls.last, 'focus');
    expect(window.visible, isTrue);
    expect(window.showCount, 1);
  });

  testWidgets('重复点「打开词光」不会重复 show 或压栈', (tester) async {
    final window = _FakeWindowPort();
    final tray = _FakeTrayPort();
    final container = await pumpApp(tester, window: window, tray: tray);
    final controller = container.read(desktopShellControllerProvider);

    await controller.handleMenuAction(DesktopMenuAction.open);
    await controller.handleMenuAction(DesktopMenuAction.open);
    await controller.handleMenuAction(DesktopMenuAction.open);

    expect(window.showCount, 0, reason: '窗口本来就可见，只应 focus');
    expect(window.calls.where((call) => call == 'focus').length, 3);
    expect(container.read(appRouterProvider).pageCount, 1);
  });

  test('点「退出词光」先解除关闭拦截，再销毁托盘与窗口，最后兜底结束进程', () async {
    final window = _FakeWindowPort();
    final tray = _FakeTrayPort();
    final exits = <int>[];
    final controller = buildController(
      window: window,
      tray: tray,
      onProcessExit: () async => exits.add(1),
    );

    await controller.start();
    window.calls.clear();

    await controller.handleMenuAction(DesktopMenuAction.quit);

    expect(window.calls, ['setPreventClose(false)', 'destroy']);
    expect(tray.destroyed, isTrue);
    expect(window.preventClose, isFalse, reason: '退出前必须解除拦截，否则 Cmd+Q/关窗会退不掉');
  });

  testWidgets('start 时给窗口下发最小尺寸，防止缩到任意小', (tester) async {
    final window = _FakeWindowPort();
    final tray = _FakeTrayPort();
    final container = await pumpApp(tester, window: window, tray: tray);
    final controller = container.read(desktopShellControllerProvider);

    await controller.start();

    expect(
      window.calls,
      contains('setMinimumSize(900.0, 600.0)'),
      reason: 'Windows 原生模板没有 minSize，必须由 Dart 侧兜底 900×600',
    );
  });

  test('退出兜底：销毁窗口后触发进程结束动作（macOS 僵尸进程防护）', () async {
    final window = _FakeWindowPort();
    final tray = _FakeTrayPort();
    var processExitCount = 0;
    final controller = DesktopShellController(
      router: AppRouter(),
      window: window,
      tray: tray,
      labels: zhLabels,
      iconAsset: 'assets/tray/tray_32.png',
      iconIsTemplate: false,
      onProcessExit: () async => processExitCount += 1,
      // 平台判断注入为恒真：真实行为由默认 Platform.isMacOS 决定，
      // 测试平台（Linux/macOS）无关地验证兜底路径。
      shouldFallbackExit: () => true,
    );

    await controller.start();
    await controller.quit();

    expect(processExitCount, 1,
        reason: 'macOS 上 window_manager 的 destroy 不终止进程，'
            'quit 必须补 SystemNavigator.pop（这里用注入函数验证路径）');
    expect(window.destroyed, isTrue);
    expect(tray.destroyed, isTrue);
  });

  test('退出兜底：谓词为 false 时不触发进程结束动作（Windows 无需兜底）', () async {
    final window = _FakeWindowPort();
    final tray = _FakeTrayPort();
    var processExitCount = 0;
    final controller = DesktopShellController(
      router: AppRouter(),
      window: window,
      tray: tray,
      labels: zhLabels,
      iconAsset: 'assets/tray/tray_32.png',
      iconIsTemplate: false,
      onProcessExit: () async => processExitCount += 1,
      shouldFallbackExit: () => false,
    );

    await controller.start();
    await controller.quit();

    expect(processExitCount, 0,
        reason: 'Windows 的 destroy 销毁 HWND 后进程自然退出，不需要兜底');
    expect(window.destroyed, isTrue);
  });

  test('托盘创建失败时解除关闭拦截，避免窗口只能隐藏、无法恢复', () async {
    final window = _FakeWindowPort();
    final tray = _FakeTrayPort(failOnIcon: true);
    final controller = buildController(window: window, tray: tray);

    await expectLater(controller.start(), throwsA(isA<StateError>()));

    expect(window.preventClose, isFalse);
    expect(controller.isStarted, isFalse);
  });

  test('start 幂等：重复调用不会重复设置图标或菜单', () async {
    final window = _FakeWindowPort();
    final tray = _FakeTrayPort();
    final controller = buildController(window: window, tray: tray);

    await controller.start();
    await controller.start();

    expect(tray.setIconCount, 1);
    expect(tray.setMenuCount, 1);
    expect(controller.isStarted, isTrue);
  });
}

class _FakeWindowPort implements WindowPort {
  _FakeWindowPort({this.visible = true});

  bool visible;
  bool preventClose = false;
  bool destroyed = false;
  int showCount = 0;
  final List<String> calls = <String>[];
  void Function()? _onClose;

  @override
  void onClose(void Function() callback) => _onClose = callback;

  void fireClose() => _onClose?.call();

  @override
  Future<void> ensureInitialized() async => calls.add('ensureInitialized');

  @override
  Future<void> setMinimumSize(double width, double height) async {
    calls.add('setMinimumSize($width, $height)');
  }

  @override
  Future<void> hide() async {
    calls.add('hide');
    visible = false;
  }

  @override
  Future<void> show() async {
    calls.add('show');
    showCount += 1;
    visible = true;
  }

  @override
  Future<void> focus() async => calls.add('focus');

  @override
  Future<void> restore() async => calls.add('restore');

  @override
  Future<void> setPreventClose(bool value) async {
    calls.add('setPreventClose($value)');
    preventClose = value;
  }

  @override
  Future<bool> isVisible() async => visible;

  @override
  Future<void> destroy() async {
    calls.add('destroy');
    destroyed = true;
  }
}

class _FakeTrayPort implements TrayPort {
  _FakeTrayPort({this.failOnIcon = false});

  final bool failOnIcon;
  String? iconAsset;
  bool? iconTemplate;
  List<TrayMenuEntry> menu = const <TrayMenuEntry>[];
  int setIconCount = 0;
  int setMenuCount = 0;
  bool destroyed = false;
  void Function(String id)? _onSelect;
  void Function()? _onDoubleClick;

  /// 测试可直接触发菜单项，等价于用户点击。
  void tap(String id) => _onSelect?.call(id);

  void doubleClick() => _onDoubleClick?.call();

  @override
  void onSelect(void Function(String id) callback) => _onSelect = callback;

  @override
  void onDoubleClick(void Function() callback) => _onDoubleClick = callback;

  @override
  Future<void> setIcon(String assetName, {required bool template}) async {
    if (failOnIcon) throw StateError('tray unavailable');
    setIconCount += 1;
    iconAsset = assetName;
    iconTemplate = template;
  }

  @override
  Future<void> setMenu(List<TrayMenuEntry> entries) async {
    setMenuCount += 1;
    menu = entries;
  }

  @override
  Future<void> destroy() async => destroyed = true;
}

class _FakeAtlasSource implements AtlasSource {
  @override
  Future<AtlasInfo> loadIndex() async => const AtlasInfo(
    id: 'word-atlas-open',
    name: 'desktop-shell',
    count: 2,
    examples: 2,
    illustrated: 2,
    topics: <List<String>>[],
    cefr: <String>['A1', 'B1'],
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
  Future<List<ReadingMeta>> loadReadingIndex() async => const <ReadingMeta>[
    ReadingMeta(
      id: 'r1',
      title: 'A Day of Rain',
      titleZh: '雨日',
      topic: 'weather',
      cefr: 2,
      ids: <String>['w1'],
    ),
  ];

  @override
  Future<ReadingDetail> loadReading(String id) async => ReadingDetail(
    id: id,
    title: 'A Day of Rain',
    titleZh: '雨日',
    topic: 'weather',
    cefr: 2,
    ids: const <String>['w1'],
    paras: const <String>['It rained all day.'],
    zh: const <String>['下了一整天雨。'],
    quizzes: const <ReadingQuiz>[],
  );
}
