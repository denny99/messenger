import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  /// Rechtsklick aufs Dock-Symbol (AppIconMenu in MainFlutterWindow.swift).
  override func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
    return AppIconMenu.shared.dockMenu()
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
