import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:nativeapi/nativeapi.dart' as nativeapi;
import 'package:tray_manager/tray_manager.dart' as tray;
import 'package:window_manager/window_manager.dart';

import 'ports.dart';

/// macOS 菜单栏图标：模板图按 16pt 渲染（源图 32px = 16pt@2x）。
/// Windows 只记录尺寸，通知区域自己决定像素大小。
const double _trayIconSize = 16;

/// [TrayPort] 的真实实现：包一层 `tray_manager`（其内部是 nativeapi 的
/// `TrayIcon` / `Menu`）。
///
/// macOS 用模板图（单色黑 + alpha）；Linux 不复用这套宿主，这里只覆盖
/// 产品发布的 macOS / Windows 两个平台。
class TrayManagerTrayPort implements TrayPort {
  TrayManagerTrayPort({
    tray.TrayIcon? Function()? iconFactory,
    tray.Menu? Function()? menuFactory,
    tray.MenuItem? Function(String label, tray.MenuItemType type)? itemFactory,
    tray.Image? Function(String assetName)? imageFactory,
    bool? isWindows,
    bool? isMacOS,
  }) : _iconFactory = iconFactory ?? tray.TrayIcon.create,
       _menuFactory = menuFactory ?? tray.Menu.create,
       _itemFactory =
           itemFactory ??
           ((label, type) => tray.MenuItem.createWithLabelAndType(label, type)),
       _imageFactory = imageFactory ?? tray.ImageAsset.fromAsset,
       _isWindows = isWindows ?? Platform.isWindows,
       _isMacOS = isMacOS ?? Platform.isMacOS;

  // 平台判断可注入：单测不依赖宿主平台。
  final bool _isWindows;
  final bool _isMacOS;
  final tray.TrayIcon? Function() _iconFactory;
  final tray.Menu? Function() _menuFactory;
  final tray.MenuItem? Function(String label, tray.MenuItemType type)
  _itemFactory;
  final tray.Image? Function(String assetName) _imageFactory;

  tray.TrayIcon? _icon;
  tray.Menu? _menu;
  // 与 tray_manager 自己的实现一致：Dart 侧持有 Image 包装，避免它先被
  // 回收而让原生 NSStatusItem 指向已释放的句柄。
  tray.Image? _image;
  List<tray.MenuItem> _menuItems = <tray.MenuItem>[];
  Map<tray.MenuItem, tray.ListenerId> _itemListeners =
      <tray.MenuItem, tray.ListenerId>{};
  void Function(String id)? _onSelect;
  void Function()? _onDoubleClick;

  @override
  void onSelect(void Function(String id) callback) => _onSelect = callback;

  @override
  void onDoubleClick(void Function() callback) => _onDoubleClick = callback;

  @override
  Future<void> setIcon(String assetName, {required bool template}) async {
    final icon = _iconFactory();
    if (icon == null) {
      throw StateError('无法创建托盘图标（nativeapi TrayIcon.create 返回 null）');
    }
    final image = _imageFactory(assetName);
    if (image == null) {
      icon.dispose();
      throw StateError('托盘图标资源未打包：$assetName');
    }

    _icon = icon;
    _image = image;
    icon
      ..isIconTemplate = template
      ..iconSize = const nativeapi.Size(
        width: _trayIconSize,
        height: _trayIconSize,
      )
      ..icon = image
      ..setTooltip('词光 · Word Atlas')
      // macOS：左键点菜单栏图标弹菜单（菜单栏应用惯例）。
      // Windows：左键单击恢复窗口，右键弹菜单。
      ..setContextMenuTrigger(
        _isMacOS
            ? tray.ContextMenuTrigger.clicked
            : tray.ContextMenuTrigger.rightClicked,
      )
      ..setVisible(true);
    icon.addListener(_handleTrayEvent);
  }

  @override
  Future<void> setMenu(List<TrayMenuEntry> entries) async {
    final icon = _icon;
    if (icon == null) {
      throw StateError('setMenu 必须在 setIcon 之后调用');
    }
    final menu = _menuFactory();
    if (menu == null) {
      throw StateError('无法创建托盘菜单（nativeapi Menu.create 返回 null）');
    }

    final nextActions = <int, String>{};
    final nextItems = <tray.MenuItem>[];
    final nextListeners = <tray.MenuItem, tray.ListenerId>{};
    for (final entry in entries) {
      final item = _itemFactory(
        entry.label,
        entry.isSeparator
            ? tray.MenuItemType.separator
            : tray.MenuItemType.normal,
      );
      if (item == null) continue;
      nextItems.add(item);
      final id = entry.id;
      if (id != null) {
        nextActions[item.id] = id;
        // nativeapi 的 MenuItemClickedEvent 由 MenuItem 自己发出，而不是
        // 由 Menu 转发。监听挂在 Menu 上会导致菜单能弹出、点击项无反应。
        nextListeners[item] = item.addListener((event) {
          if (event is tray.MenuItemClickedEvent) {
            final action = nextActions[event.itemId];
            if (action != null) _onSelect?.call(action);
          }
        });
      }
      menu.addItem(item);
    }

    final previousMenu = _menu;
    final previousItems = _menuItems;
    final previousListeners = _itemListeners;
    _menu = menu;
    _menuItems = nextItems;
    _itemListeners = nextListeners;
    icon.setContextMenu(menu);
    _disposeMenu(previousMenu, previousItems, previousListeners);
  }

  @override
  Future<void> destroy() async {
    _icon?.setVisible(false);
    _icon?.dispose();
    _icon = null;
    _disposeMenu(_menu, _menuItems, _itemListeners);
    _menu = null;
    _menuItems = <tray.MenuItem>[];
    _itemListeners = <tray.MenuItem, tray.ListenerId>{};
    _image?.dispose();
    _image = null;
  }

  void _disposeMenu(
    tray.Menu? menu,
    List<tray.MenuItem> items,
    Map<tray.MenuItem, tray.ListenerId> listeners,
  ) {
    if (menu == null) return;
    for (final item in items) {
      final listener = listeners[item];
      if (listener != null) item.removeListener(listener);
      item.dispose();
    }
    menu.dispose();
  }

  void _handleTrayEvent(tray.TrayIconEvent event) {
    switch (event) {
      case tray.TrayIconDoubleClickedEvent():
        _onDoubleClick?.call();
      case tray.TrayIconRightClickedEvent():
        // 触发方式只配了一个；右键在 macOS 上手动补开菜单，
        // 与左键共用同一个菜单对象。
        if (_isMacOS) _icon?.openContextMenu();
      case tray.TrayIconClickedEvent():
        // macOS 的菜单由 contextMenuTrigger 自动弹出；
        // Windows 单击恢复窗口，双击回调保留兼容。
        if (_isWindows) _onDoubleClick?.call();
        break;
    }
  }
}

/// [WindowPort] 的真实实现：包一层 `window_manager`。
class WindowManagerWindowPort implements WindowPort {
  WindowManagerWindowPort() {
    windowManager.addListener(_listener);
  }

  final _WindowCloseListener _listener = _WindowCloseListener();

  @override
  void onClose(void Function() callback) {
    _listener.onClose = callback;
  }

  @override
  Future<void> ensureInitialized() async {
    await windowManager.ensureInitialized();
    // 等窗口就绪再下发最小尺寸：Windows 原生模板（runner/main.cpp）没有
    // minSize，窗口可缩到任意小导致 UI 溢出；macOS 原生已有 900×600，
    // 这里重复下发是幂等的。只设 minimumSize，不设 size 以免覆盖平台
    // 各自的初始尺寸逻辑。
    await windowManager.waitUntilReadyToShow(
      const WindowOptions(minimumSize: Size(900, 600)),
    );
  }

  @override
  Future<void> setMinimumSize(double width, double height) =>
      windowManager.setMinimumSize(Size(width, height));

  @override
  Future<void> hide() => windowManager.hide();

  @override
  Future<void> show() => windowManager.show();

  @override
  Future<void> focus() => windowManager.focus();

  @override
  Future<void> restore() => windowManager.restore();

  @override
  Future<void> setPreventClose(bool value) =>
      windowManager.setPreventClose(value);

  @override
  Future<bool> isVisible() => windowManager.isVisible();

  @override
  Future<void> destroy() => windowManager.destroy();
}

class _WindowCloseListener with WindowListener {
  void Function()? onClose;

  @override
  void onWindowClose() {
    debugPrint('desktop shell: window close requested');
    onClose?.call();
  }
}
