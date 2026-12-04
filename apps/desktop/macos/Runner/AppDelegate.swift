import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  // 关闭窗口只隐藏，应用继续在后台运行；退出走菜单栏「退出词光」或 Cmd+Q。
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  // 点 Dock 图标恢复主窗口。window_manager.hide() 只做 orderOut，窗口
  // 仍在 NSApp.windows 里；必须显式 setIsVisible(true)，不能按 canBecomeMain
  // 过滤（隐藏窗口在某些 macOS 版本上会被判定为不可成为主窗口）。
  // 这里与 window_manager 官方示例保持一致。
  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag {
      for window in NSApp.windows {
        if !window.isVisible {
          window.setIsVisible(true)
        }
        window.deminiaturize(nil)
        window.makeKeyAndOrderFront(sender)
      }
      NSApp.activate(ignoringOtherApps: true)
    }
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
