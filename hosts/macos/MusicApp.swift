import AppKit
import SwiftUI

@MainActor
private final class MusicMacAppDelegate: NSObject, NSApplicationDelegate {
  private lazy var host: DengV3BridgeHost = makeNativeMusicHost()
  private var window: NSWindow?

  func applicationDidFinishLaunching(_ notification: Notification) {
    try? host.start()

    let hosting = NSHostingController(
      rootView: DengMusicRootView(host: host)
        .frame(minWidth: 360, minHeight: 540)
    )
    let window = NSWindow(
      contentRect: NSRect(x: 180, y: 140, width: 960, height: 740),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered,
      defer: false
    )
    window.title = "DengUI Music (V3 Native)"
    window.contentViewController = hosting
    window.makeKeyAndOrderFront(nil)
    self.window = window

    NSApp.setActivationPolicy(.regular)
    NSApp.activate(ignoringOtherApps: true)
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    true
  }
}

@main
enum MusicMacMain {
  @MainActor
  static func main() {
    let app = NSApplication.shared
    let delegate = MusicMacAppDelegate()
    app.delegate = delegate
    app.run()
  }
}
