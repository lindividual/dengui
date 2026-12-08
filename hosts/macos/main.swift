import AppKit

// The macOS shell: a dumb painter and event forwarder.
// Everything semantic — layout, hit testing, state — lives in the
// MoonBit side of the FFI. This file measures text when asked
// (CoreText), paints display lists, positions the input overlay,
// and pulls frames whenever the dirty flag says something changed.

// MARK: - Display list model

struct DrawCmd {
  let kind: String
  let x: Double, y: Double, w: Double, h: Double
  let color: Int
  let radius: Double
  let text: String
  let size: Double
  let bold: Bool
  let maxW: Double
  let viewport: Double
  let viewportWidth: Double
  let viewportHeight: Double
}

struct OverlaySpec {
  let x: Double, y: Double, w: Double, h: Double
  let value: String
  let placeholder: String
  let focused: Bool
}

func utf16String(_ ptr: UnsafePointer<UInt16>?) -> String {
  guard let ptr else { return "" }
  let len = moonbitStringLen(ptr)
  return String(utf16CodeUnits: ptr, count: len)
}

// Copy a MoonBit string out and release the returned reference.
func takeMoonbitString(_ ptr: UnsafePointer<UInt16>?) -> String {
  guard let ptr else { return "" }
  let s = utf16String(ptr)
  moonbit_decref(UnsafeMutablePointer(mutating: ptr))
  return s
}

// Create a real MoonBit string object the runtime can own/refcount.
func makeMoonbitString(_ s: String) -> moonbit_string_t? {
  let units = Array(s.utf16)
  guard let ptr = moonbit_make_string_raw(Int32(units.count)) else { return nil }
  for (i, u) in units.enumerated() { ptr[i] = u }
  return ptr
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
  let execute = {
    if let captureLine = hostCaptureCommandLine(line, view: firstCaptureView()) {
      return callDebugCommand(captureLine)
    }
    return callDebugCommand(line)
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

func canvasPlatformInfoJSON(window: NSWindow) -> String {
  let frame = window.contentView?.bounds ?? .zero
  let object: [String: Any] = [
    "os": "macos",
    "backend": "canvas",
    "host": "appkit",
    "viewport_width": Double(frame.width),
    "viewport_height": Double(frame.height),
    "scale": Double(window.backingScaleFactor),
    "lifecycle": "active",
  ]
  guard let data = try? JSONSerialization.data(withJSONObject: object),
        let json = String(data: data, encoding: .utf8) else { return "{}" }
  return json
}

func parseFrame(_ json: String) -> ([DrawCmd], OverlaySpec?, Int64) {
  guard let data = json.data(using: .utf8),
        let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        let cmds = root["commands"] as? [[String: Any]] else {
    return ([], nil, 0)
  }
  func d(_ v: Any?) -> Double { (v as? NSNumber)?.doubleValue ?? 0 }
  func s(_ v: Any?) -> String { (v as? String) ?? "" }
  let parsed = cmds.map { c in
    DrawCmd(
      kind: s(c["cmd"]),
      x: d(c["x"]), y: d(c["y"]), w: d(c["w"]), h: d(c["h"]),
      color: (c["color"] as? NSNumber)?.intValue ?? 0,
      radius: d(c["radius"]),
      text: s(c["text"]),
      size: d(c["size"]),
      bold: (c["bold"] as? NSNumber)?.boolValue ?? false,
      maxW: d(c["maxW"]),
      viewport: d(c["viewport"]),
      viewportWidth: d(c["viewport_width"]),
      viewportHeight: d(c["viewport_height"])
    )
  }
  var overlay: OverlaySpec? = nil
  if let o = root["input"] as? [String: Any] {
    overlay = OverlaySpec(
      x: d(o["x"]), y: d(o["y"]), w: d(o["w"]), h: d(o["h"]),
      value: s(o["value"]), placeholder: s(o["placeholder"]),
      focused: (o["focused"] as? NSNumber)?.boolValue ?? false
    )
  }
  return (parsed, overlay, (root["seq"] as? NSNumber)?.int64Value ?? 0)
}

func nsColor(_ argb: Int) -> NSColor {
  let a = CGFloat((argb >> 24) & 0xff) / 255
  return NSColor(
    calibratedRed: CGFloat((argb >> 16) & 0xff) / 255,
    green: CGFloat((argb >> 8) & 0xff) / 255,
    blue: CGFloat(argb & 0xff) / 255,
    alpha: a
  )
}

// MARK: - The view

final class DengView: NSView, NSTextFieldDelegate {
  var commands: [DrawCmd] = []
  private var frameSeq: Int64 = 0
  let input = NSTextField()
  var inputEditing = false
  private var hoverTrackingArea: NSTrackingArea?

  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    input.delegate = self
    input.isBezeled = true
    input.bezelStyle = .roundedBezel
    input.font = NSFont.systemFont(ofSize: 15)
    input.target = self
    input.action = #selector(inputAction(_:))
    input.isHidden = true
    addSubview(input)
  }

  required init?(coder: NSCoder) { fatalError() }

  // Pull a fresh frame. Caller decides when — after events, or when
  // the dirty flag says an async change happened.
  func pull() {
    let width = Double(bounds.width)
    guard width > 1 else { return }
    let json = takeMoonbitString(deng_frame(width, Double(bounds.height)))
    applyFrame(json)
  }

  func pullIfDirty() {
    if deng_dirty() != 0 { pull() }
  }

  func applyFrame(_ json: String) {
    let (cmds, overlay, seq) = parseFrame(json)
    commands = cmds
    frameSeq = seq
    if let o = overlay {
      input.isHidden = false
      input.frame = NSRect(x: o.x, y: o.y, width: o.w, height: o.h)
      input.placeholderString = o.placeholder
      // never rewrite the text while the user is editing it —
      // the value round-trips through the model anyway
      if input.stringValue != o.value, window?.firstResponder !== input.currentEditor() {
        input.stringValue = o.value
      }
      if o.focused, window?.firstResponder !== input.currentEditor() {
        window?.makeFirstResponder(input)
      }
    } else {
      input.isHidden = true
    }
    needsDisplay = true
  }

  @objc func inputAction(_ sender: NSTextField) {
    deng_submit()
    pull()
  }

  func controlTextDidChange(_ obj: Notification) {
    guard let field = obj.object as? NSTextField, field === input else { return }
    if let mstr = makeMoonbitString(field.stringValue) {
      deng_input(mstr)
      moonbit_decref(mstr)
      pull()
    }
  }

  func controlTextDidBeginEditing(_ obj: Notification) {
    deng_input_focused()
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    if let hoverTrackingArea { removeTrackingArea(hoverTrackingArea) }
    let area = NSTrackingArea(
      rect: bounds,
      options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited],
      owner: self,
      userInfo: nil
    )
    addTrackingArea(area)
    hoverTrackingArea = area
  }

  override func mouseMoved(with event: NSEvent) {
    let pt = convert(event.locationInWindow, from: nil)
    if deng_pointer_move(Double(pt.x), Double(pt.y)) != 0 { pull() }
  }

  override func mouseExited(with event: NSEvent) {
    if deng_pointer_move(-1, -1) != 0 { pull() }
  }

  override func mouseDown(with event: NSEvent) {
    let pt = convert(event.locationInWindow, from: nil)
    // a tap on the canvas yields the input's focus, exactly like
    // clicking outside a text field should
    if window?.firstResponder === input.currentEditor(),
      !input.frame.contains(pt) {
      window?.makeFirstResponder(self)
    }
    deng_tap(Double(pt.x), Double(pt.y))
    pull()
  }

  override func scrollWheel(with event: NSEvent) {
    let pt = convert(event.locationInWindow, from: nil)
    // natural scrolling: fingers up means content up means offset down.
    // the framework's sign convention is offset positive = scrolled down
    deng_wheel_xy(Double(pt.x), Double(pt.y), -Double(event.scrollingDeltaX), -Double(event.scrollingDeltaY))
    pull()
  }

  // keys are semantic names; the app decides what they mean. When the
  // input overlay is editing, keyDown never reaches us — exactly right,
  // text editing owns the keyboard then.
  override func keyDown(with event: NSEvent) {
    let name: String?
    switch event.keyCode {
    case 126: name = "up"
    case 125: name = "down"
    case 123: name = "left"
    case 124: name = "right"
    case 36, 76: name = "enter"
    case 53: name = "escape"
    case 49: name = "space"
    case 48: name = "tab"
    case 51: name = "backspace"
    case 117: name = "delete"
    default:
      if let chars = event.charactersIgnoringModifiers, chars.count == 1,
         let scalar = chars.unicodeScalars.first, scalar.value < 128 {
        name = chars.lowercased()
      } else {
        name = nil
      }
    }
    if let name, let mstr = makeMoonbitString(name) {
      deng_key(mstr)
      moonbit_decref(mstr)
      pull()
    } else {
      super.keyDown(with: event)
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    NSColor(calibratedWhite: 0.97, alpha: 1).setFill()
    dirtyRect.fill()
    var clipDepth = 0
    for cmd in commands {
      switch cmd.kind {
      case "rect":
        let rect = NSRect(x: cmd.x, y: cmd.y, width: cmd.w, height: cmd.h)
        nsColor(cmd.color).setFill()
        if cmd.radius > 0 {
          NSBezierPath(roundedRect: rect, xRadius: cmd.radius, yRadius: cmd.radius).fill()
        } else {
          rect.fill()
        }
      case "text":
        let weight: NSFont.Weight = cmd.bold ? .semibold : .regular
        let font = NSFont.systemFont(ofSize: cmd.size, weight: weight)
        let attrs: [NSAttributedString.Key: Any] = [
          .font: font,
          .foregroundColor: nsColor(cmd.color),
        ]
        let rect = NSRect(x: cmd.x, y: cmd.y, width: max(cmd.maxW, 1), height: 10000)
        let size = (cmd.text as NSString).boundingRect(
          with: NSSize(width: rect.width, height: .greatestFiniteMagnitude),
          options: [.usesLineFragmentOrigin, .usesFontLeading],
          attributes: attrs
        )
        (cmd.text as NSString).draw(
          with: NSRect(x: cmd.x, y: cmd.y, width: rect.width, height: size.height),
          options: [.usesLineFragmentOrigin],
          attributes: attrs
        )
      case "shape":
        nsColor(cmd.color).setFill()
        let legacyViewport = cmd.viewport > 0 ? cmd.viewport : 24
        vectorBezierPath(
          cmd.text,
          viewportWidth: cmd.viewportWidth > 0 ? cmd.viewportWidth : legacyViewport,
          viewportHeight: cmd.viewportHeight > 0 ? cmd.viewportHeight : legacyViewport,
          in: NSRect(x: cmd.x, y: cmd.y, width: cmd.w, height: cmd.h)
        ).fill()
      case "clipPush":
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: NSRect(x: cmd.x, y: cmd.y, width: cmd.w, height: cmd.h)).addClip()
        clipDepth += 1
      case "clipPop":
        NSGraphicsContext.restoreGraphicsState()
        clipDepth -= 1
      default:
        break
      }
    }
    while clipDepth > 0 {
      NSGraphicsContext.restoreGraphicsState()
      clipDepth -= 1
    }
    if frameSeq > 0 { deng_output_ack(frameSeq, 2) }
  }
}

// MARK: - App bootstrap

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  var window: NSWindow!
  var dengView: DengView!
  var dirtyTimer: Timer?

  func applicationDidFinishLaunching(_ notification: Notification) {
    moonbit_init()
    deng_setup()
    window = NSWindow(
      contentRect: NSRect(x: 200, y: 200, width: configuredWindowSize().0, height: configuredWindowSize().1),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered,
      defer: false
    )
    window.title = ProcessInfo.processInfo.environment["DENGUI_TITLE"] ?? "dengui"
    dengView = DengView(frame: window.contentView!.bounds)
    dengView.autoresizingMask = [.width, .height]
    window.contentView!.addSubview(dengView)
    window.delegate = self
    window.makeKeyAndOrderFront(nil)
    dengView.pull()
    NSApp.activate(ignoringOtherApps: true)
    sendPlatformInfo(canvasPlatformInfoJSON(window: window))
    DebugServer.startIfRequested { line in
      debugCommandOnMain(line)
    }

    // tick is app policy: the entry exports its interval, the host
    // only provides the mechanism
    let tickMs = deng_tick_interval_ms()
    if tickMs > 0 {
      Timer.scheduledTimer(withTimeInterval: Double(tickMs) / 1000.0, repeats: true) { _ in
        deng_tick()
      }
    }
    // async changes (ticks, timers, streams) invalidate the model with
    // no shell-visible cause — pull when dirty, cheaply, forever
    dirtyTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
      self?.dengView.pullIfDirty()
    }
  }

  func windowDidResize(_ notification: Notification) {
    sendPlatformInfo(canvasPlatformInfoJSON(window: window))
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
