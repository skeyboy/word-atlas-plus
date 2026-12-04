import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  // 关闭窗口只隐藏，应用继续在后台运行；退出走菜单栏「退出词光」或 Cmd+Q。
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  // 点 Dock 图标恢复主窗口：关闭窗口时 window_manager 只做 orderOut，
  // 窗口对象仍在 NSApp.windows 里，makeKeyAndOrderFront 即可重新显示。
  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag {
      for window in sender.windows where window.canBecomeMain {
        window.deminiaturize(nil)
        window.makeKeyAndOrderFront(nil)
        break
      }
      sender.activate(ignoringOtherApps: true)
    }
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
