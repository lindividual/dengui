import AppKit
import SwiftUI

// macOS semantic shell. It owns the platform event loop and mirrors op
// batches as native SwiftUI controls; MoonBit owns the application model.
// Unlike wei's product shell, this host uses dengui's pull model directly:
// no MoonBit event loop is borrowed or hidden behind shell entry points.

func sendUIEvent(_ handler: Int32, _ payload: String) {
  guard let text = makeMoonbitString(payload) else { return }
  deng_ui_event(handler, text)
  moonbit_decref(text)
  // Same immediate reconcile as the web shell's post-event audio.sync():
  // without it a pause tap would only reach the service on its next 80ms
  // tick, and the host clock would keep advancing meanwhile.
  semanticDelegate.audioService?.sync()
}

func sendKey(_ name: String) {
  guard let text = makeMoonbitString(name) else { return }
  deng_semantic_key(text)
  moonbit_decref(text)
  semanticDelegate.audioService?.sync()
}

func sendInputFocused() {
  deng_semantic_input_focused()
}

/// Enqueue an application-defined asynchronous platform fact. The macOS
/// semantic shell owns MoonBit FFI on the main thread, so callbacks from
/// URLSession/authorization services are marshalled there before crossing.
func sendHostEvent(_ payload: String) {
  let execute = {
    guard let text = makeMoonbitString(payload) else { return }
    deng_host_event(text)
    moonbit_decref(text)
    semanticDelegate.audioService?.sync()
  }
  if Thread.isMainThread {
    execute()
  } else {
    DispatchQueue.main.async(execute: execute)
  }
}

func callDebugCommand(_ line: String) -> String {
  guard let input = makeMoonbitString(line) else {
    return "{\"ok\":false,\"error\":\"string allocation failed\"}"
  }
  let output = deng_debug_command(input)
  moonbit_decref(input)
  return takeMoonbitString(output)
}

func debugCommandOnMain(_ line: String) -> String {
  let execute = { () -> String in
    let response: String
    if let nativeLine = nativeLayoutCommandLine(line, store: semanticDelegate.store) {
      response = callDebugCommand(nativeLine)
    } else if let captureLine = hostCaptureCommandLine(line, view: firstCaptureView()) {
      response = callDebugCommand(captureLine)
    } else {
      response = callDebugCommand(line)
    }
    // Debug-driven ui_tap/ui_input bypass the mirror's sendUIEvent path, so
    // they reconcile the audio service here instead — same post-event shape.
    semanticDelegate.audioService?.sync()
    return response
  }
  if Thread.isMainThread { return execute() }
  var response = ""
  DispatchQueue.main.sync {
    response = execute()
  }
  return response
}

func sendPlatformInfo(_ json: String) {
  guard let text = makeMoonbitString(json) else { return }
  deng_platform_info(text)
  moonbit_decref(text)
}

func configuredWindowSize(defaultWidth: Double = 520, defaultHeight: Double = 720) -> (Double, Double) {
  let env = ProcessInfo.processInfo.environment
  let width = env["DENGUI_WIDTH"].flatMap(Double.init) ?? defaultWidth
  let height = env["DENGUI_HEIGHT"].flatMap(Double.init) ?? defaultHeight
  return (max(320, width), max(320, height))
}

func semanticPlatformInfoJSON(window: NSWindow) -> String {
  let frame = window.contentView?.bounds ?? .zero
  let object: [String: Any] = [
    "os": "macos",
    "backend": "semantic",
    "host": "swiftui-appkit",
    "viewport_width": Double(frame.width),
    "viewport_height": Double(frame.height),
    "scale": Double(window.backingScaleFactor),
    "reduce_motion": NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
    "lifecycle": "active",
  ]
  guard let data = try? JSONSerialization.data(withJSONObject: object),
        let json = String(data: data, encoding: .utf8) else { return "{}" }
  return json
}

// Native text editing expects the responder-chain Edit menu commands to
// exist. Without them a manually created NSApplication still types, but
// paste/select-all and friends never reach the field editor.
func installEditMenu() {
  let mainMenu = NSMenu()
  let editMenuItem = NSMenuItem()
  mainMenu.addItem(editMenuItem)
  let editMenu = NSMenu(title: "Edit")
  editMenu.addItem(withTitle: "Undo", action: #selector(UndoManager.undo), keyEquivalent: "z")
  let redo = NSMenuItem(title: "Redo", action: #selector(UndoManager.redo), keyEquivalent: "z")
  redo.keyEquivalentModifierMask = [.command, .shift]
  editMenu.addItem(redo)
  editMenu.addItem(.separator())
  editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
  editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
  editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
  editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
  editMenuItem.submenu = editMenu
  NSApplication.shared.mainMenu = mainMenu
}

// MARK: - Shell state and event loop

final class SemanticMacDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  let store = MirrorStore()
  var window: NSWindow?
  var hosting: NSHostingView<SemanticRootView>?
  var dirtyTimer: Timer?
  var audioService: DengAudioService?

  func applicationDidFinishLaunching(_ notification: Notification) {
    moonbit_init()
    deng_setup()
    installEditMenu()

    let window = NSWindow(
      contentRect: NSRect(x: 200, y: 200, width: configuredWindowSize().0, height: configuredWindowSize().1),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered,
      defer: false
    )
    window.title = ProcessInfo.processInfo.environment["DENGUI_TITLE"] ?? "dengui semantic"
    let hosting = NSHostingView(rootView: SemanticRootView(store: store))
    hosting.sizingOptions = []
    hosting.autoresizingMask = [.width, .height]
    hosting.frame = window.contentView!.bounds
    window.contentView = hosting
    window.delegate = self
    window.makeKeyAndOrderFront(nil)
    self.window = window
    self.hosting = hosting

    NSApplication.shared.setActivationPolicy(.regular)
    NSApplication.shared.activate(ignoringOtherApps: true)

    store.onGeometryFlush = { outputSeq, revision in
      DispatchQueue.main.async {
        deng_geometry_flush(outputSeq, revision)
      }
    }
    // Declare tracking capability before the first output pull: output_seq 0
    // means "this host tracks native geometry but nothing has flushed yet",
    // which closes the settle gate until the first real flush arrives.
    deng_geometry_flush(0, 0)

    sendPlatformInfo(semanticPlatformInfoJSON(window: window))
    DebugServer.startIfRequested { line in
      debugCommandOnMain(line)
    }

    // The first registration is dirty by contract. Pull once synchronously so
    // the first presented window already contains the complete mirror tree.
    pullSemanticOps()

    // Host-owned audio: when the entry exports a valid audio intent the
    // service owns playback positions, and the tick fallback must not run —
    // both driving position would double-advance playback. Non-audio demos
    // export an empty intent and keep whatever tick they had.
    let audioActive = DengAudioService.contractPresent {
      takeMoonbitString(deng_audio_intent())
    }
    if audioActive {
      let service = DengAudioService(
        readIntent: { takeMoonbitString(deng_audio_intent()) },
        pushPosition: { position in deng_audio_position(position) }
      )
      service.start()
      audioService = service
    }

    // Tick is app policy: the entry exports its interval, the host provides
    // only the mechanism. Todo/chat currently export zero; snake remains canvas.
    let tickMs = deng_tick_interval_ms()
    if tickMs > 0 && !audioActive {
      Timer.scheduledTimer(withTimeInterval: Double(tickMs) / 1000.0, repeats: true) { _ in
        deng_tick()
      }
    }

    // Async invalidations have no shell-visible cause. Polling the cheap dirty
    // flag at display cadence is the same contract as the canvas host.
    dirtyTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
      self?.pullSemanticOps()
    }
  }

  func pullSemanticOps() {
    guard deng_dirty() != 0 else { return }
    let json = takeMoonbitString(deng_ops())
    let seq = store.apply(json)
    if let hosting {
      hosting.needsLayout = true
      hosting.layoutSubtreeIfNeeded()
    }
    if seq > 0 { deng_output_ack(seq, 1) }
  }

  func windowDidResize(_ notification: Notification) {
    guard let window else { return }
    sendPlatformInfo(semanticPlatformInfoJSON(window: window))
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    true
  }

  func windowWillClose(_ notification: Notification) {
    dirtyTimer?.invalidate()
  }
}

private let semanticDelegate = SemanticMacDelegate()

@main
enum SemanticMacMain {
  static func main() {
    let app = NSApplication.shared
    app.delegate = semanticDelegate
    app.run()
  }
}
