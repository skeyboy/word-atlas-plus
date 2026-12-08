import 'dart:async';
import 'dart:io' show Platform;

import 'package:auto_route/auto_route.dart';
import 'package:flutter/services.dart' show SystemNavigator;

import '../router.dart';
import 'ports.dart';

/// 主窗口最小尺寸。Windows 原生模板没有 minSize，不设会允许缩到任意小
/// 导致 UI 溢出；macOS 原生已有同值，重复下发幂等。
const double _windowMinWidth = 900;
const double _windowMinHeight = 600;

/// 菜单项 id。端口只传字符串，具体动作由 [DesktopShellController] 分发。
abstract final class DesktopMenuAction {
  static const String open = 'open';
  static const String today = 'today';
  static const String atlas = 'atlas';
  static const String quit = 'quit';
}

/// 主 shell 里两个被菜单用到的 tab 下标（Today, Atlas, Read, Practice, Me）。
///
/// 必须与 `shell.dart` 的 `AutoTabsRouter.routes` 顺序一致。
const int _todayTabIndex = 0;
const int _atlasTabIndex = 1;

/// 主 shell 路由名，与 `shell.dart` 生成物 `MainShell.name` 同值。
///
/// 与 `feature_books` 的 `shelf_navigation.dart` 用的是同一条不变量：
/// 跨 tab 跳转只能取回 shell 的 `TabsRouter` 后 `setActiveIndex`，
/// 不能按 path push（会多压一层 MainShell，pageCount 1→2，见 docs/routing.md §3.5）。
const String _mainShellRouteName = 'MainShell';

/// 托盘菜单文案（走 i18n，由宿主从 slang 注入）。
class TrayMenuLabels {
  const TrayMenuLabels({
    required this.open,
    required this.today,
    required this.atlas,
    required this.quit,
  });

  final String open;
  final String today;
  final String atlas;
  final String quit;

  @override
  bool operator ==(Object other) =>
      other is TrayMenuLabels &&
      other.open == open &&
      other.today == today &&
      other.atlas == atlas &&
      other.quit == quit;

  @override
  int get hashCode => Object.hash(open, today, atlas, quit);
}

/// 是否需要退出兜底的默认实现：仅 macOS（destroy 只关窗不终止进程）。
///
/// 抽成顶层函数是为了给构造参数提供默认值，同时便于测试注入。
bool _defaultFallbackExit() => Platform.isMacOS;

/// 桌面外壳的动作分发：菜单、关闭窗口、托盘点击恢复、退出。
///
/// 平台细节全在端口后面；这里只做「一件事」：把用户动作翻译成
/// 窗口操作 + 路由操作，并保证关窗只隐藏、退出才销毁。
class DesktopShellController {
  DesktopShellController({
    required AppRouter router,
    required WindowPort window,
    required TrayPort tray,
    required TrayMenuLabels labels,
    required String iconAsset,
    required bool iconIsTemplate,
    Future<void> Function()? onProcessExit,
    bool Function()? shouldFallbackExit,
  }) : _router = router,
       _window = window,
       _tray = tray,
       _labels = labels,
       _iconAsset = iconAsset,
       _iconIsTemplate = iconIsTemplate,
       _onProcessExit = onProcessExit,
       _shouldFallbackExit = shouldFallbackExit ?? _defaultFallbackExit;

  final AppRouter _router;
  final WindowPort _window;
  final TrayPort _tray;
  final String _iconAsset;
  final bool _iconIsTemplate;

  /// 退出兜底的进程结束动作，默认 macOS 用 [SystemNavigator.pop]。
  /// 可注入以便单测断言；生产代码不传。
  final Future<void> Function()? _onProcessExit;

  /// 是否需要退出兜底：默认仅 macOS（destroy 只关窗不终止进程）。
  /// 抽成谓词注入以便测试平台无关。
  final bool Function() _shouldFallbackExit;

  TrayMenuLabels _labels;
  bool _started = false;

  bool get isStarted => _started;

  TrayMenuLabels get labels => _labels;

  /// 菜单项顺序：打开 → 今日 → 图鉴 → 分隔线 → 退出。
  List<TrayMenuEntry> buildMenu() => <TrayMenuEntry>[
    TrayMenuEntry.action(DesktopMenuAction.open, _labels.open),
    TrayMenuEntry.action(DesktopMenuAction.today, _labels.today),
    TrayMenuEntry.action(DesktopMenuAction.atlas, _labels.atlas),
    const TrayMenuEntry.separator(),
    TrayMenuEntry.action(DesktopMenuAction.quit, _labels.quit),
  ];

  /// 装配窗口拦截与托盘。幂等：重复调用不会创建第二个托盘图标。
  Future<void> start() async {
    if (_started) return;
    _started = true;
    await _window.ensureInitialized();
    // 窗口最小尺寸兜底：Windows 原生模板没有 minSize。
    await _window.setMinimumSize(_windowMinWidth, _windowMinHeight);
    try {
      // 先拦关闭，再创建托盘：任何时刻点红叉都只隐藏窗口。
      await _window.setPreventClose(true);
      _window.onClose(_handleCloseRequested);
      _tray.onSelect((id) => unawaited(handleMenuAction(id)));
      _tray.onDoubleClick(() => unawaited(showMainWindow()));
      await _tray.setIcon(_iconAsset, template: _iconIsTemplate);
      await _tray.setMenu(buildMenu());
    } catch (_) {
      // 托盘不可用时不能留下「关窗只隐藏、却没有任何入口恢复」的状态：
      // 解除拦截，退回普通关窗即退出（Windows 没有 Dock 可点）。
      await _window.setPreventClose(false);
      _started = false;
      rethrow;
    }
  }

  /// 显示并聚焦主窗口（已在最前时是幂等的，不会新建窗口/压栈）。
  Future<void> showMainWindow() async {
    if (!await _window.isVisible()) {
      await _window.show();
    }
    await _window.restore();
    await _window.focus();
  }

  Future<void> handleMenuAction(String id) async {
    switch (id) {
      case DesktopMenuAction.open:
        await showMainWindow();
      case DesktopMenuAction.today:
        await _openShellTab(_todayTabIndex, '/');
      case DesktopMenuAction.atlas:
        await _openShellTab(_atlasTabIndex, '/atlas');
      case DesktopMenuAction.quit:
        await quit();
    }
  }

  /// 退出：先解除关闭拦截，再销毁托盘与窗口，最后兜底结束进程。
  ///
  /// macOS 上 window_manager 的 destroy 只关窗口、不终止进程，会留下
  /// 「无窗口无托盘」的僵尸状态，所以补一次 `SystemNavigator.pop`
  /// （macOS 等价 terminate）。Windows 的 destroy 销毁 HWND 后消息循环
  /// 结束、进程自然退出，不需要额外处理。
  Future<void> quit() async {
    await _window.setPreventClose(false);
    await _tray.destroy();
    await _window.destroy();
    if (_shouldFallbackExit()) {
      await (_onProcessExit ?? SystemNavigator.pop)();
    }
  }

  /// 语言切换后重建菜单（文案由调用方从 slang 取）。
  Future<void> updateLabels(TrayMenuLabels next) async {
    if (next == _labels) return;
    _labels = next;
    if (!_started) return;
    await _tray.setMenu(buildMenu());
  }

  void _handleCloseRequested() {
    // 关闭按钮 = 隐藏窗口，进程继续驻留（Dock / 托盘可恢复）。
    unawaited(_window.hide());
  }

  /// 显示窗口后切到 shell 的指定 tab。
  ///
  /// `/learn`、`/books/*` 等顶层页会覆盖 shell，先 `popUntilRoot()` 把它们
  /// 弹掉，再 `setActiveIndex`；整个过程不 push，因此 pageCount 不增加。
  /// 独立挂载（没有 shell）时退回按路径导航。
  Future<void> _openShellTab(int index, String fallbackPath) async {
    await showMainWindow();
    final tabs = _router.innerRouterOf<TabsRouter>(_mainShellRouteName);
    _router.popUntilRoot();
    if (tabs == null) {
      await _router.navigatePath(fallbackPath);
      return;
    }
    tabs.setActiveIndex(index);
  }
}
