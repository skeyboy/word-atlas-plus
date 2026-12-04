import 'dart:io';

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
  tray.TrayIcon? _icon;
  tray.Menu? _menu;
  // 与 tray_manager 自己的实现一致：Dart 侧持有 Image 包装，避免它先被
  // 回收而让原生 NSStatusItem 指向已释放的句柄。
  tray.Image? _image;
  final Map<int, String> _actionByItemId = <int, String>{};
  void Function(String id)? _onSelect;
  void Function()? _onDoubleClick;

  @override
  void onSelect(void Function(String id) callback) => _onSelect = callback;

  @override
  void onDoubleClick(void Function() callback) => _onDoubleClick = callback;

  @override
  Future<void> setIcon(String assetName, {required bool template}) async {
    final icon = tray.TrayIcon.create();
    if (icon == null) {
      throw StateError('无法创建托盘图标（nativeapi TrayIcon.create 返回 null）');
    }
    final image = tray.ImageAsset.fromAsset(assetName);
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
      // Windows：左键留给双击恢复窗口，右键弹菜单。
      ..setContextMenuTrigger(
        Platform.isMacOS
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
    final menu = tray.Menu.create();
    if (menu == null) {
      throw StateError('无法创建托盘菜单（nativeapi Menu.create 返回 null）');
    }

    _actionByItemId.clear();
    for (final entry in entries) {
      final item = tray.MenuItem.createWithLabelAndType(
        entry.label,
        entry.isSeparator
            ? tray.MenuItemType.separator
            : tray.MenuItemType.normal,
      );
      if (item == null) continue;
      final id = entry.id;
      if (id != null) _actionByItemId[item.id] = id;
      menu.addItem(item);
    }
    menu.addListener((event) {
      if (event is tray.MenuItemClickedEvent) {
        final action = _actionByItemId[event.itemId];
        if (action != null) _onSelect?.call(action);
      }
    });

    final previous = _menu;
    _menu = menu;
    icon.setContextMenu(menu);
    previous?.dispose();
  }

  @override
  Future<void> destroy() async {
    _icon?.setVisible(false);
    _icon?.dispose();
    _icon = null;
    _menu?.dispose();
    _menu = null;
    _image?.dispose();
    _image = null;
    _actionByItemId.clear();
  }

  void _handleTrayEvent(tray.TrayIconEvent event) {
    switch (event) {
      case tray.TrayIconDoubleClickedEvent():
        _onDoubleClick?.call();
      case tray.TrayIconRightClickedEvent():
        // 触发方式只配了一个；右键在 macOS 上手动补开菜单，
        // 与左键共用同一个菜单对象。
        if (Platform.isMacOS) _icon?.openContextMenu();
      case tray.TrayIconClickedEvent():
        // macOS 的菜单由 contextMenuTrigger 自动弹出；
        // Windows 左键单击不做动作（双击才恢复窗口）。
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
  Future<void> ensureInitialized() => windowManager.ensureInitialized();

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
