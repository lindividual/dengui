import AppKit
import Foundation
import SwiftUI

@MainActor
enum ReadingWindowTests {
  // Use the same MoonBit page that runs in the generated mobile apps.
  private struct FormProbe: View {
    @State var screen: DengUiScreen
    let data: Data
    let record: (String) -> Void

    var body: some View {
      DengSemanticScreenView(screen: screen, resolveText: { key, _ in key }) { wire in
        guard let event = try? JSONDecoder().decode(JSONValue.self, from: Data(wire.utf8)),
              let edit = event["$dengui_text_area"], edit["id"] == .string("note"),
              case .string(let value) = edit["value"],
              let root = try? JSONSerialization.jsonObject(with: data, options: .mutableContainers) as? NSDictionary,
              let sections = root["sections"] as? [NSDictionary],
              let fields = sections.last?["items"] as? [NSMutableDictionary],
              let field = fields.first(where: { $0["id"] as? String == "note" }) else { return }
        field["value"] = value
        guard let raw = try? JSONSerialization.data(withJSONObject: root),
              let next = try? JSONDecoder().decode(DengUiScreen.self, from: raw) else { return }
        screen = next
        record(value)
      }
    }
  }

  static func checkMultiline(_ window: NSWindow) async throws {
    guard let fields = Bundle.main.url(forResource: "fields", withExtension: "json") else {
      throw Failure("Missing fields.json")
    }
    let data = try Data(contentsOf: fields)
    let page = try JSONDecoder().decode(DengUiScreen.self, from: data)
    var last = ""
    window.contentView = NSHostingView(rootView: FormProbe(screen: page, data: data) { last = $0 })
    try await Task.sleep(for: .milliseconds(350))
    try await click(window, "note")
    guard let editor = window.firstResponder as? NSTextView else { throw Failure("Missing multiline editor") }
    guard let initial = frames(window)["note"]?.height else { throw Failure("Missing note frame before input") }
    editor.insertText("月", replacementRange: editor.selectedRange())
    try await Task.sleep(for: .milliseconds(120))
    for type in [NSEvent.EventType.keyDown, .keyUp] {
      guard let key = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)
      else { throw Failure("Missing Return key") }
      window.sendEvent(key)
    }
    try await Task.sleep(for: .milliseconds(150))
    guard last == "月\n", window.firstResponder === editor else {
      throw Failure("Return did not insert a new line: \(last.debugDescription)")
    }
    editor.insertText("光🌙\n3\n4\n5\n6\n7", replacementRange: editor.selectedRange())
    try await Task.sleep(for: .milliseconds(300))
    guard let height = frames(window)["note"]?.height else { throw Failure("Missing note frame after paste") }
    guard height > initial, last == "月\n光🌙\n3\n4\n5\n6\n7" else {
      throw Failure("Multiline input did not grow or preserve pasted lines: \(initial), \(height), \(last.debugDescription)")
    }
    editor.insertText("\n8", replacementRange: editor.selectedRange())
    try await Task.sleep(for: .milliseconds(150))
    guard frames(window)["note"]?.height == height, last.hasSuffix("7\n8") else {
      throw Failure("Editor grew past the visible line limit")
    }
    window.makeFirstResponder(nil)
    try await click(window, "note")
    guard (window.firstResponder as? NSTextView)?.string == last else { throw Failure("Multiline draft lost") }
    print("Checked native Return, multiline paste, growth, scroll limit and refocus")
  }

  static func checkTextField() async throws {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 390, height: 500),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    window.contentView = NSHostingView(rootView: InventoryTestView())
    window.center()
    window.makeKeyAndOrderFront(nil)
    try await Task.sleep(for: .milliseconds(400))
    try await click(window, "query")
    guard let editor = window.firstResponder as? NSTextView else { throw Failure("No field editor") }
    editor.insertText("月光🌙", replacementRange: editor.selectedRange())
    try await Task.sleep(for: .milliseconds(150))
    editor.setSelectedRange(NSRange(location: 1, length: 0))
    editor.insertText("色", replacementRange: editor.selectedRange())
    try await Task.sleep(for: .milliseconds(150))
    guard editor.string == "月色光🌙", editor.selectedRange().location == 2 else {
      throw Failure("Selection lost after form update")
    }
    window.makeFirstResponder(nil)
    try await click(window, "query")
    guard (window.firstResponder as? NSTextView)?.string == "月色光🌙" else {
      throw Failure("Edited value lost after refocusing")
    }
    print("Checked text editing, selection and refocus in a native window")
    try await checkMultiline(window)
  }

  static func checkTransitions(_ core: DengCore<JSONValue>) async throws {
    DengSemanticProbe.transitions.removeAll()
    let enabled = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    for count in 3...5 {
      if count == 5 { try await Task.sleep(for: .milliseconds(300)) }
      core.dispatchJSON(#"{"event":"Log"}"#)
      let id = "row_entry-\(count)"
      for _ in 0..<80 {
        if DengSemanticProbe.transitions[id] != nil { break }
        try await Task.sleep(for: .milliseconds(10))
      }
      guard DengSemanticProbe.transitions[id] == (enabled && count != 4) else {
        throw Failure("Unexpected row motion at \(id): \(DengSemanticProbe.transitions)")
      }
    }
    guard core.viewModel["pages"] == .number(50) else { throw Failure("Burst lost updates") }
    print("Checked row transitions after pause, rapid insertion and recovery")
  }

  static func checkRowUpdates(_ core: DengCore<JSONValue>) async throws {
    try await Task.sleep(for: .milliseconds(400))
    DengSemanticProbe.rowBodies.removeAll()
    let before = DengSemanticProbe.pageReads
    for _ in 0..<10 {
      core.dispatchJSON(#"{"event":"Log"}"#)
      try await Task.sleep(for: .milliseconds(100))
    }
    try await Task.sleep(for: .milliseconds(350))
    guard core.viewModel["pages"] == .number(150) else { throw Failure("Missing updates") }
    let rowBodies = DengSemanticProbe.rowBodies
    guard before > 0, DengSemanticProbe.pageReads == before, DengSemanticProbe.lastSource == nil else {
      throw Failure("Dismissed sheet retained a source or requested \(DengSemanticProbe.pageReads - before) pages")
    }
    let unchanged = ["picker_goal", "picker_increment", "toggle_progress", "banner_last"]
    guard unchanged.allSatisfy({ rowBodies[$0] == nil }),
          rowBodies["hero_reading"] != nil, rowBodies["metrics_stats"] != nil,
          rowBodies["row_entry-15"] == 1 else { throw Failure("Unexpected row updates: \(rowBodies)") }
    print("10 inserts, \(rowBodies.values.reduce(0, +)) row bodies, no static control updates or hidden page reads")
  }

  static func checkReusedActions(_ window: NSWindow, _ core: DengCore<JSONValue>,
                                 _ journal: DengScreenBox) async throws {
    try await click(window, "goal", fraction: 0.15)
    guard journal.screen.sections.flatMap(\.items).contains(where: {
      if case .picker("goal", _, _, "20", _) = $0 { return true }
      return false
    }) else { throw Failure("Reused picker failed") }
    try await click(window, "progress", fraction: 0.08)
    guard !journal.screen.sections.flatMap(\.items).contains(where: {
      if case .metricStrip = $0 { return true }
      return false
    }) else { throw Failure("Reused toggle failed") }
    try await click(window, "last")
    guard core.viewModel["pages"] == .number(140) else { throw Failure("Reused Undo failed") }
    let closed = DengSemanticProbe.pageReads
    try await click(window, "entries")
    guard let sheet = window.attachedSheet, DengSemanticProbe.pageReads > closed, DengSemanticProbe.lastSource != nil,
          frames(sheet)["entry-14"] != nil else { throw Failure("Missing fresh history") }
    try await click(sheet, "entry-14")
    guard core.viewModel["bookmark"] == .number(14) else { throw Failure("Reopened row failed") }
    print("Checked reused picker, toggle, undo, reopening and current row action")
  }

  struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
  }

  static func frames(_ window: NSWindow) -> [String: CGRect] {
    var result: [String: CGRect] = [:]
    func visit(_ view: NSView) {
      guard !view.isHidden else { return }
      if let marker = view as? DengControlFrame.Marker, !marker.visibleRect.isEmpty {
        result[marker.controlID] = marker.convert(marker.bounds, to: nil)
      }
      for child in view.subviews { visit(child) }
    }
    if let view = window.contentView { visit(view) }
    return result
  }

  static func click(_ window: NSWindow, _ id: String, fraction: CGFloat = 0.5) async throws {
    let controls = frames(window)
    guard let frame = controls[id] else { throw Failure("Missing \(id) in \(controls)") }
    let point = NSPoint(x: frame.minX + frame.width * fraction, y: frame.midY)
    for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
      guard let event = NSEvent.mouseEvent(with: kind, location: point, modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
        context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { throw Failure("Event") }
      NSApp.postEvent(event, atStart: false)
    }
    try await Task.sleep(for: .milliseconds(450))
  }

  static func capture(_ window: NSWindow, _ name: String) throws {
    let file = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent(name + ".png").path
    let request = try JSONSerialization.data(withJSONObject: ["cmd": "screenshot", "path": file])
    let response = hostCaptureResponse(String(decoding: request, as: UTF8.self), view: window.contentView)
    guard let response, let report = try JSONSerialization.jsonObject(with: Data(response.utf8)) as? [String: Any],
          report["ok"] as? Bool == true else { throw Failure("Cannot capture \(name)") }
  }

  static func checkLayout(_ window: NSWindow, _ core: DengCore<JSONValue>,
                          width: CGFloat, dark: Bool = false) async throws {
    let revision = core.rev
    NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.setContentSize(NSSize(width: width, height: 740))
    // AppKit may deliver appearance and size changes in different run loops.
    let scheme = JSONValue.string(dark ? "dark" : "light")
    var reply = ""
    for _ in 0..<30 {
      try await Task.sleep(for: .milliseconds(100))
      reply = core.handleDebugCommand(#"{"cmd":"env"}"#)
      let state = try JSONDecoder().decode(JSONValue.self, from: Data(reply.utf8))
      if state["env"]?["color_scheme"] == scheme,
         state["env"]?["viewport_width"] == .number(width) { break }
    }
    guard let env = try JSONDecoder().decode(JSONValue.self, from: Data(reply.utf8))["env"],
          env["os"] == .string("macos"), env["host"] == .string("swiftui"),
          env["viewport_width"] == .number(width), env["scale"] == .number(window.backingScaleFactor),
          env["compact"] == .bool(width < 600),
          env["color_scheme"] == scheme else {
      throw Failure("Unexpected environment at \(width): \(reply)")
    }
    let controls = frames(window)
    guard let log = controls["log"], let prefs = controls["goal"],
          width >= 772 ? prefs.minX > log.maxX : prefs.maxY < log.minY,
          controls.values.allSatisfy({ $0.minX >= 0 && $0.maxX <= width }) else {
      throw Failure("Incorrect layout at \(width): \(controls)")
    }
    guard core.rev == revision else { throw Failure("Presentation changed the journal revision") }
    print("Checked \(Int(width))pt, \(dark ? "dark" : "light"), revision \(revision)")
  }

  static func run(_ core: DengCore<JSONValue>, journal: DengScreenBox) async {
    do {
      try await Task.sleep(for: .milliseconds(700))
      guard let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }),
            journal.screen.id == "journal" else { throw Failure("Reader did not start") }
      try await checkTextField()
      window.makeKeyAndOrderFront(nil)
      try await checkLayout(window, core, width: 940)
      for _ in 0..<3 { try await click(window, "log") }
      try capture(window, "wide")
      guard core.viewModel["pages"] == .number(30) else { throw Failure("Logging failed") }
      try await checkLayout(window, core, width: 772, dark: true)
      try capture(window, "dark")
      try await checkLayout(window, core, width: 771, dark: true)
      try await checkLayout(window, core, width: 340)
      try await checkLayout(window, core, width: 390)
      guard core.viewModel["pages"] == .number(30) else { throw Failure("Resize lost progress") }
      try capture(window, "narrow")
      try await click(window, "show_history")
      guard let sheet = window.attachedSheet else { throw Failure("No history sheet") }
      guard DengSemanticProbe.lastSource != nil else { throw Failure("Missing row subscription") }
      try capture(sheet, "history")
      try await click(sheet, "entry-2")
      guard core.viewModel["bookmark"] == .number(2) else { throw Failure("Bookmark failed") }
      try await click(sheet, "undo")
      let rows = frames(sheet)
      guard rows["entry-3"] == nil, rows["entry-2"] != nil,
            core.viewModel["pages"] == .number(20),
            core.viewModel["bookmark"] == .number(2) else { throw Failure("Stale sheet after undo") }
      guard let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: sheet.windowNumber,
        context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}",
        isARepeat: false, keyCode: 53) else { throw Failure("Cannot create Escape event") }
      NSApp.postEvent(escape, atStart: false)
      try await Task.sleep(for: .milliseconds(600))
      guard window.attachedSheet == nil else { throw Failure("Escape did not close history") }
      try await checkLayout(window, core, width: 940)
      try await checkTransitions(core)
      try await checkRowUpdates(core)
      try await checkReusedActions(window, core, journal)
      print("Reader window checks passed")
      NSApp.terminate(nil)
    } catch {
      print("Reader window test failed", error)
      exit(1)
    }
  }
}
