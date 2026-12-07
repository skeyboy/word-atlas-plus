/// 桌面外壳（菜单栏 / 系统托盘 / 主窗口）的端口定义。
///
/// 这一层是纯 Dart：不 import `tray_manager` / `window_manager`，也不碰
/// `dart:ffi`。真实实现在 `plugin_adapters.dart` 里包一层插件，测试用
/// `FakeTrayPort` / `FakeWindowPort` 直接驱动 [DesktopShellController]，
/// 不必让单测去「调不通的插件桩」。
library;

/// 托盘 / 菜单栏菜单项。
///
/// [id] 为 null 时是分隔线；其余是普通项，点击后把 [id] 交回
/// [TrayPort.onSelect]。
class TrayMenuEntry {
  const TrayMenuEntry.action(this.id, this.label) : assert(id != '');

  const TrayMenuEntry.separator() : id = null, label = '';

  final String? id;
  final String label;

  bool get isSeparator => id == null;

  @override
  String toString() =>
      isSeparator ? 'TrayMenuEntry.separator()' : 'TrayMenuEntry($id, $label)';
}

/// 菜单栏 / 系统托盘的抽象。
abstract interface class TrayPort {
  /// 设置图标。[assetName] 是 pubspec 里注册的资源名，
  /// [template] 为 true 时要求平台按模板图渲染（macOS 菜单栏）。
  Future<void> setIcon(String assetName, {required bool template});

  /// 重建菜单。重复调用即整体替换。
  Future<void> setMenu(List<TrayMenuEntry> entries);

  /// 点击普通菜单项；回调参数是 [TrayMenuEntry.id]。
  void onSelect(void Function(String id) callback);

  /// 点击托盘图标时恢复窗口（Windows 单击；双击回调保留兼容）。
  void onDoubleClick(void Function() callback);

  /// 移除图标与菜单，退出前调用。
  Future<void> destroy();
}

/// 主窗口的抽象。
abstract interface class WindowPort {
  Future<void> ensureInitialized();

  /// 强制主窗口最小尺寸（Windows 侧原生模板没有 minSize，不设会允许缩到
  /// 任意小导致 UI 溢出）。macOS 原生已有 900×600，重复设置是幂等的。
  ///
  /// 入参用 double 而非 `Size`：本文件保持纯 Dart，不依赖 `dart:ui`。
  Future<void> setMinimumSize(double width, double height);

  Future<void> hide();

  Future<void> show();

  Future<void> focus();

  /// 从最小化恢复；未最小化时调用应无副作用。
  Future<void> restore();

  /// 拦截「关闭窗口」：为 true 时窗口不会被销毁，平台改为发出 close 事件。
  Future<void> setPreventClose(bool value);

  Future<bool> isVisible();

  /// 真正结束进程前调用（macOS 关闭窗口、Windows 销毁 HWND）。
  Future<void> destroy();

  /// 用户点了关闭按钮（红叉 / X）。
  void onClose(void Function() callback);
}
