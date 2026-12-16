#if os(macOS) && DENGUI_SEMANTIC_PROBE
import AppKit
import SwiftUI

// Built only for local captures. A production application has neither
// control markers nor a command channel. Only our content views are read.
@main
@MainActor
struct DenguiCapture {
  struct Options: Decodable {
    let width: Int
    let height: Int
    let dark: Bool
    let taps: [String]
    let locale: String
    let rtl: Bool
    let reduce_motion: Bool
  }

  struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ text: String) { description = text }
  }

  private final class Window: NSWindow {
    override var canBecomeKey: Bool { true }
  }

  static func main() {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    Task { @MainActor in
      do {
        guard CommandLine.arguments.count == 2 else { throw Failure("missing capture options") }
        let options = try JSONDecoder().decode(Options.self, from: Data(CommandLine.arguments[1].utf8))
        let report = try await capture(options)
        let bytes = try JSONSerialization.data(withJSONObject: report, options: .sortedKeys)
        print(String(decoding: bytes, as: UTF8.self))
        exit(0)
      } catch {
        FileHandle.standardError.write(Data("Cannot capture window: \(error)\n".utf8))
        exit(1)
      }
    }
    app.run()
  }

  private static func markers(_ view: NSView) -> [(id: String, rect: CGRect, enabled: Bool, takesTap: Bool)] {
    var result = [(String, CGRect, Bool, Bool)]()
    func visit(_ node: NSView) {
      guard !node.isHidden else { return }
      if let marker = node as? DengControlFrame.Marker {
        let hit = marker.bounds.intersection(marker.visibleRect)
        if !hit.isEmpty {
          result.append((marker.controlID, marker.convert(hit, to: nil), marker.enabled, marker.takesTap))
        }
      }
      for child in node.subviews { visit(child) }
    }
    visit(view)
    return result
  }

  private struct Surface {
    let window: NSWindow
    let view: NSView
    let sheet: String?
  }

  private static func foreground(_ root: NSWindow) throws -> Surface {
    guard NSApp.modalWindow == nil || NSApp.modalWindow === root.attachedSheet,
          let content = root.contentView else {
      throw Failure("cannot target controls behind a dialog")
    }
    guard let sheet = root.attachedSheet else {
      return Surface(window: root, view: content, sheet: nil)
    }
    func sheetID(_ node: NSView) -> String? {
      guard !node.isHidden else { return nil }
      if let marker = node as? DengSheetFrame.Marker { return marker.sheetID }
      for child in node.subviews {
        if let id = sheetID(child) { return id }
      }
      return nil
    }
    guard sheet.sheetParent === root, sheet.attachedSheet == nil,
          sheet.isVisible, let view = sheet.contentView,
          let id = sheetID(view), !id.isEmpty else {
      throw Failure("cannot target controls behind an unmarked dialog")
    }
    return Surface(window: sheet, view: view, sheet: id)
  }

  private static func capture(_ options: Options) async throws -> [String: Any] {
    let frame = NSRect(x: 0, y: 0, width: options.width, height: options.height)
    let window = Window(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let app = DenguiApplication(slice: Bundle.main.object(forInfoDictionaryKey: "DenguiSlice") as? String ?? "main")
    let view = NSHostingView(rootView: DenguiView(app).dengCapturePreferences(
      options.locale, rtl: options.rtl, reduceMotion: options.reduce_motion
    ))
    view.sizingOptions = []
    window.appearance = NSAppearance(named: options.dark ? .darkAqua : .aqua)
    window.contentView = view
    window.center()
    window.makeKeyAndOrderFront(nil)
    try await Task.sleep(for: .milliseconds(450))
    guard !app.screenBox.currentScreen.id.isEmpty else { throw Failure("missing semantic screen") }
    for id in options.taps {
      let front = try foreground(window)
      let matches = markers(front.view).filter { $0.id == id }
      guard matches.count == 1, let match = matches.first, match.enabled, match.takesTap else {
        throw Failure("Expected one visible, enabled control with ID \(id)")
      }
      let rect = match.rect
      let point = NSPoint(x: rect.midX, y: rect.midY)
      let before = DengSemanticProbe.actionRequests
      for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        guard let event = NSEvent.mouseEvent(with: kind, location: point, modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: front.window.windowNumber,
          context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { throw Failure("mouse event") }
        NSApp.postEvent(event, atStart: false)
      }
      try await Task.sleep(for: .milliseconds(450))
      guard DengSemanticProbe.actionRequests == before + 1 else {
        throw Failure("expected one activation of \(id)")
      }
    }
    guard view.bounds.size == frame.size else { throw Failure("unexpected window size \(view.bounds.size)") }
    let front = try foreground(window)
    let request = #"{"cmd":"screenshot","path":"view.png"}"#
    guard let json = hostCaptureResponse(request, view: view, sheet: front.sheet == nil ? nil : front.view),
          var report = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
          report["ok"] as? Bool == true else { throw Failure("missing window capture") }
    let presentation = dengCapturePresentation.value
    guard front.sheet == (presentation.split ? nil : presentation.sheet) else {
      throw Failure("presentation and foreground window disagree")
    }
    report["sheet"] = presentation.sheet as Any? ?? NSNull()
    report["split"] = presentation.split
    report["locale"] = presentation.locale
    report["rtl"] = presentation.rtl
    report["font_scale"] = presentation.fontScale
    report["reduce_motion"] = presentation.reduceMotion
    report["controls"] = markers(front.view).compactMap { id, marker, enabled, _ -> [String: Any]? in
      let rect = window.convertFromScreen(front.window.convertToScreen(marker)).intersection(frame)
      guard !rect.isEmpty else { return nil }
      return ["id": id, "enabled": enabled, "x": rect.minX, "y": view.bounds.height - rect.maxY,
              "width": rect.width, "height": rect.height]
    }
    report["page_reads"] = DengSemanticProbe.pageReads
    report["activations"] = DengSemanticProbe.actionRequests
    report["dark"] = front.window.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    report["screen"] = app.screenBox.currentScreen.id
    return report
  }
}
#endif
