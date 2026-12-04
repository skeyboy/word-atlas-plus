import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nativeapi/nativeapi.dart' as nativeapi;
import 'package:tray_manager/tray_manager.dart' as tray;
import 'package:word_atlas_desktop/src/desktop_shell/plugin_adapters.dart';
import 'package:word_atlas_desktop/src/desktop_shell/ports.dart';

void main() {
  test('菜单点击监听挂在 MenuItem 上，菜单项能把动作派发回控制器', () async {
    final icon = _FakeTrayIcon();
    final port = TrayManagerTrayPort(
      iconFactory: () => icon,
      imageFactory: (_) => _FakeImage(),
      menuFactory: _FakeMenu.new,
      itemFactory: (label, type) => _FakeMenuItem(_nextItemId++),
    );
    final selected = <String>[];
    port.onSelect(selected.add);

    await port.setIcon('assets/tray/tray_template.png', template: true);
    await port.setMenu(const <TrayMenuEntry>[
      TrayMenuEntry.action('open', '打开词光'),
      TrayMenuEntry.separator(),
      TrayMenuEntry.action('quit', '退出词光'),
    ]);

    final items = (icon.contextMenu! as _FakeMenu).items;
    expect(items, hasLength(3));
    expect((items[0] as _FakeMenuItem).listeners, hasLength(1));
    expect((items[1] as _FakeMenuItem).listeners, isEmpty);
    expect((items[2] as _FakeMenuItem).listeners, hasLength(1));

    (items[0] as _FakeMenuItem).click();
    (items[2] as _FakeMenuItem).click();
    expect(selected, <String>['open', 'quit']);
  });

  test('重建菜单会移除旧 MenuItem 监听并释放旧菜单对象', () async {
    final icon = _FakeTrayIcon();
    final port = TrayManagerTrayPort(
      iconFactory: () => icon,
      imageFactory: (_) => _FakeImage(),
      menuFactory: _FakeMenu.new,
      itemFactory: (label, type) => _FakeMenuItem(_nextItemId++),
    );

    await port.setIcon('assets/tray/tray_template.png', template: true);
    await port.setMenu(const <TrayMenuEntry>[
      TrayMenuEntry.action('open', '打开词光'),
    ]);
    final oldMenu = icon.contextMenu! as _FakeMenu;
    final oldItem = oldMenu.items.single as _FakeMenuItem;

    await port.setMenu(const <TrayMenuEntry>[
      TrayMenuEntry.action('today', '今日'),
    ]);

    expect(oldItem.removedListeners, hasLength(1));
    expect(oldItem.disposed, isTrue);
    expect(oldMenu.disposed, isTrue);
    expect(icon.contextMenu, isNot(same(oldMenu)));
  });

  test('Windows 单击托盘图标恰好触发一次恢复窗口', () async {
    final icon = _FakeTrayIcon();
    final port = TrayManagerTrayPort(
      isWindows: true,
      isMacOS: false,
      iconFactory: () => icon,
      imageFactory: (_) => _FakeImage(),
    );
    final activations = <int>[];
    port.onDoubleClick(() => activations.add(1));

    await port.setIcon('assets/tray/tray_color.png', template: false);
    icon.emit(const tray.TrayIconClickedEvent(trayIconId: 1));

    expect(activations, hasLength(1));
  });

  test('Windows 双击托盘图标仍走窗口恢复回调', () async {
    final icon = _FakeTrayIcon();
    final port = TrayManagerTrayPort(
      isWindows: true,
      isMacOS: false,
      iconFactory: () => icon,
      imageFactory: (_) => _FakeImage(),
    );
    final activations = <int>[];
    port.onDoubleClick(() => activations.add(1));

    await port.setIcon('assets/tray/tray_color.png', template: false);
    icon.emit(const tray.TrayIconDoubleClickedEvent(trayIconId: 1));

    expect(activations, hasLength(1));
  });

  test('macOS 单击托盘图标不触发窗口恢复（菜单由 trigger 处理）', () async {
    final icon = _FakeTrayIcon();
    final port = TrayManagerTrayPort(
      isWindows: false,
      isMacOS: true,
      iconFactory: () => icon,
      imageFactory: (_) => _FakeImage(),
    );
    final activations = <int>[];
    port.onDoubleClick(() => activations.add(1));

    await port.setIcon('assets/tray/tray_template.png', template: true);
    icon.emit(const tray.TrayIconClickedEvent(trayIconId: 1));

    expect(activations, isEmpty);
  });
}

int _nextItemId = 1024;

class _FakeImage extends Fake implements tray.Image {
  @override
  void dispose() {}
}

class _FakeTrayIcon extends Fake implements tray.TrayIcon {
  _FakeTrayIcon();

  tray.Menu? contextMenu;
  bool visible = false;
  bool disposed = false;
  final List<FutureOr<void> Function(tray.TrayIconEvent)> _listeners =
      <FutureOr<void> Function(tray.TrayIconEvent)>[];

  @override
  bool isIconTemplate = false;

  @override
  set iconSize(nativeapi.Size value) {}

  @override
  set icon(tray.Image? value) {}

  @override
  void setTooltip(String? tooltip) {}

  @override
  void setContextMenuTrigger(tray.ContextMenuTrigger trigger) {}

  @override
  bool setVisible(bool value) {
    visible = value;
    return true;
  }

  @override
  tray.ListenerId addListener(
    FutureOr<void> Function(tray.TrayIconEvent) callback,
  ) {
    _listeners.add(callback);
    return _listeners.length;
  }

  @override
  bool removeListener(tray.ListenerId listenerId) => true;

  @override
  void setContextMenu(tray.Menu? menu) => contextMenu = menu;

  @override
  bool openContextMenu() => true;

  void emit(tray.TrayIconEvent event) {
    for (final listener in _listeners) {
      listener(event);
    }
  }

  @override
  void dispose() => disposed = true;
}

class _FakeMenu extends Fake implements tray.Menu {
  final List<tray.MenuItem> items = <tray.MenuItem>[];
  final List<FutureOr<void> Function(tray.MenuEvent)> listeners =
      <FutureOr<void> Function(tray.MenuEvent)>[];
  bool disposed = false;

  @override
  void addItem(tray.MenuItem? item) {
    if (item != null) items.add(item);
  }

  @override
  tray.ListenerId addListener(
    FutureOr<void> Function(tray.MenuEvent) callback,
  ) {
    listeners.add(callback);
    return listeners.length;
  }

  @override
  bool removeListener(tray.ListenerId listenerId) => true;

  @override
  void dispose() => disposed = true;
}

class _FakeMenuItem extends Fake implements tray.MenuItem {
  _FakeMenuItem(this.id);

  @override
  final int id;

  final List<FutureOr<void> Function(tray.MenuEvent)> listeners =
      <FutureOr<void> Function(tray.MenuEvent)>[];
  final List<tray.ListenerId> removedListeners = <tray.ListenerId>[];
  bool disposed = false;

  @override
  tray.ListenerId addListener(
    FutureOr<void> Function(tray.MenuEvent) callback,
  ) {
    listeners.add(callback);
    return listeners.length;
  }

  @override
  bool removeListener(tray.ListenerId listenerId) {
    removedListeners.add(listenerId);
    return true;
  }

  void click() {
    final event = tray.MenuItemClickedEvent(itemId: id);
    for (final listener in listeners) {
      listener(event);
    }
  }

  @override
  void dispose() => disposed = true;
}
