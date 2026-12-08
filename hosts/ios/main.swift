import UIKit

// The iOS shell: a dumb painter and event forwarder, same contract
// as the macOS shell — measure when asked (with the exact same API
// the painter uses), paint display lists, position the input overlay,
// pull frames when dirty. Everything semantic lives in MoonBit.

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

func takeMoonbitString(_ ptr: UnsafePointer<UInt16>?) -> String {
  guard let ptr else { return "" }
  let s = utf16String(ptr)
  moonbit_decref(UnsafeMutablePointer(mutating: ptr))
  return s
}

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

func measuredCanvasSafeAreaInsets(_ view: UIView) -> UIEdgeInsets {
  if #available(iOS 26.0, macCatalyst 26.0, *) {
    return view.edgeInsets(for: .safeArea())
  }
  return view.safeAreaInsets
}

func canvasPlatformInfoJSON(window: UIWindow) -> String {
  let frame = window.bounds
  let safe = measuredCanvasSafeAreaInsets(window)
  let object: [String: Any] = [
    "os": "ios",
    "backend": "canvas",
    "host": "uikit",
    "viewport_width": Double(frame.width),
    "viewport_height": Double(frame.height),
    "scale": Double(UIScreen.main.scale),
    "safe_area_top": Double(safe.top),
    "safe_area_bottom": Double(safe.bottom),
    "safe_area_leading": Double(safe.left),
    "safe_area_trailing": Double(safe.right),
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
      maxW: d(c["maxW"])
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

func uiColor(_ argb: Int) -> UIColor {
  UIColor(
    red: CGFloat((argb >> 16) & 0xff) / 255,
    green: CGFloat((argb >> 8) & 0xff) / 255,
    blue: CGFloat(argb & 0xff) / 255,
    alpha: CGFloat((argb >> 24) & 0xff) / 255
  )
}

// MARK: - The view

final class DengView: UIView, UITextFieldDelegate {
  var commands: [DrawCmd] = []
  private var frameSeq: Int64 = 0
  let input = UITextField()
  private var pullWorkItem: DispatchWorkItem?

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = UIColor(white: 0.97, alpha: 1)
    input.delegate = self
    input.borderStyle = .roundedRect
    input.font = UIFont.systemFont(ofSize: 15)
    input.isHidden = true
    input.addTarget(self, action: #selector(inputChanged), for: .editingChanged)
    input.addTarget(self, action: #selector(inputSubmitted), for: .editingDidEndOnExit)
    addSubview(input)
    let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
    addGestureRecognizer(tap)
    let hover = UIHoverGestureRecognizer(target: self, action: #selector(hovered(_:)))
    addGestureRecognizer(hover)
    // touch is the primary input on a phone: a swipe is the semantic
    // equivalent of an arrow key, and key events are how apps listen
    for dir: (UISwipeGestureRecognizer.Direction, String) in [
      (.up, "up"), (.down, "down"), (.left, "left"), (.right, "right"),
    ] {
      let swipe = UISwipeGestureRecognizer(target: self, action: #selector(swiped(_:)))
      swipe.direction = dir.0
      swipe.accessibilityLabel = dir.1
      addGestureRecognizer(swipe)
    }
  }

  required init?(coder: NSCoder) { fatalError() }

  func pull() {
    let width = Double(bounds.width)
    guard width > 1 else { return }
    let json = takeMoonbitString(deng_frame(width, Double(bounds.height)))
    applyFrame(json)
  }

  func pullIfDirty() {
    if deng_dirty() != 0 { pull() }
  }

  // events and timers already pull synchronously; this timer only covers
  // invalidations with no shell-visible cause — coalesce to once per tick
  func schedulePull() {
    pullWorkItem?.cancel()
    let item = DispatchWorkItem { [weak self] in self?.pull() }
    pullWorkItem = item
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.016, execute: item)
  }

  var rootColor: UIColor?

  func applyFrame(_ json: String) {
    let (cmds, overlay, seq) = parseFrame(json)
    commands = cmds
    frameSeq = seq
    // the page's own background, extended into the unsafe areas:
    // the first full-width rect of the frame is the root background
    // by every dengui app's layout convention
    if let first = cmds.first, first.kind == "rect", first.x == 0, first.y == 0,
       first.w >= Double(bounds.width) - 1 {
      let c = uiColor(first.color)
      if rootColor != c {
        rootColor = c
        superview?.backgroundColor = c
      }
    }
    if let o = overlay {
      input.isHidden = false
      input.frame = CGRect(x: o.x, y: o.y, width: o.w, height: o.h)
      input.placeholder = o.placeholder
      if input.text != o.value, !input.isFirstResponder {
        input.text = o.value
      }
      if o.focused, !input.isFirstResponder {
        input.becomeFirstResponder()
      }
    } else {
      input.isHidden = true
    }
    setNeedsDisplay()
  }

  @objc func hovered(_ gesture: UIHoverGestureRecognizer) {
    let pt = gesture.location(in: self)
    let inside = gesture.state != .ended && gesture.state != .cancelled && bounds.contains(pt)
    let x = inside ? Double(pt.x) : -1.0
    let y = inside ? Double(pt.y) : -1.0
    if deng_pointer_move(x, y) != 0 { schedulePull() }
  }

  @objc func swiped(_ gesture: UISwipeGestureRecognizer) {
    guard let name = gesture.accessibilityLabel, let mstr = makeMoonbitString(name) else { return }
    deng_key(mstr)
    moonbit_decref(mstr)
    schedulePull()
  }

  @objc func inputChanged() {
    if let mstr = makeMoonbitString(input.text ?? "") {
      deng_input(mstr)
      moonbit_decref(mstr)
      schedulePull()
    }
  }

  @objc func inputSubmitted() {
    deng_submit()
    schedulePull()
  }

  func textFieldDidBeginEditing(_ textField: UITextField) {
    deng_input_focused()
  }

  @objc func tapped(_ gesture: UITapGestureRecognizer) {
    let pt = gesture.location(in: self)
    if input.isFirstResponder, !input.frame.contains(pt) {
      input.resignFirstResponder()
    }
    deng_tap(Double(pt.x), Double(pt.y))
    schedulePull()
  }

  // keyboard: hardware keys on iPad/simulator. Touch-driven snake uses
  // swipe as well — keys are bonus input, not the only path
  override var canBecomeFirstResponder: Bool { true }

  override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
    var handled = false
    for press in presses {
      guard let key = press.key else { continue }
      let name: String?
      switch key.keyCode {
      case .keyboardUpArrow: name = "up"
      case .keyboardDownArrow: name = "down"
      case .keyboardLeftArrow: name = "left"
      case .keyboardRightArrow: name = "right"
      case .keyboardReturnOrEnter: name = "enter"
      case .keyboardEscape: name = "escape"
      case .keyboardSpacebar: name = "space"
      case .keyboardDeleteOrBackspace: name = "backspace"
      default:
        let chars = key.charactersIgnoringModifiers
        if chars.count == 1 {
          name = chars.lowercased()
        } else {
          name = nil
        }
      }
      if let name, let mstr = makeMoonbitString(name) {
        deng_key(mstr)
        moonbit_decref(mstr)
        handled = true
      }
    }
    if handled {
      schedulePull()
    } else {
      super.pressesBegan(presses, with: event)
    }
  }

  override func draw(_ rect: CGRect) {
    guard let ctx = UIGraphicsGetCurrentContext() else { return }
    for cmd in commands {
      switch cmd.kind {
      case "rect":
        let r = CGRect(x: cmd.x, y: cmd.y, width: cmd.w, height: cmd.h)
        ctx.setFillColor(uiColor(cmd.color).cgColor)
        if cmd.radius > 0 {
          let path = UIBezierPath(roundedRect: r, cornerRadius: cmd.radius)
          ctx.addPath(path.cgPath)
          ctx.fillPath()
        } else {
          ctx.fill(r)
        }
      case "text":
        let weight: UIFont.Weight = cmd.bold ? .semibold : .regular
        let font = UIFont.systemFont(ofSize: cmd.size, weight: weight)
        let attrs: [NSAttributedString.Key: Any] = [
          .font: font,
          .foregroundColor: uiColor(cmd.color),
        ]
        let r = CGRect(x: cmd.x, y: cmd.y, width: max(cmd.maxW, 1), height: 10000)
        let size = (cmd.text as NSString).boundingRect(
          with: CGSize(width: r.width, height: .greatestFiniteMagnitude),
          options: [.usesLineFragmentOrigin, .usesFontLeading],
          attributes: attrs,
          context: nil
        )
        (cmd.text as NSString).draw(
          with: CGRect(x: cmd.x, y: cmd.y, width: r.width, height: size.height),
          options: [.usesLineFragmentOrigin],
          attributes: attrs,
          context: nil
        )
      case "clipPush":
        ctx.saveGState()
        ctx.clip(to: CGRect(x: cmd.x, y: cmd.y, width: cmd.w, height: cmd.h))
      case "clipPop":
        ctx.restoreGState()
      default:
        break
      }
    }
    if frameSeq > 0 { deng_output_ack(frameSeq, 2) }
  }
}

// MARK: - App bootstrap

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?
  var dengView: DengView?
  var displayLink: CADisplayLink?

  func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
    guard let ws = scene as? UIWindowScene else { return }
    moonbit_init()
    deng_setup()
    window = UIWindow(windowScene: ws)
    let view = DengView(frame: window!.bounds)
    let container = UIView()
    window!.rootViewController = UIViewController()
    window!.rootViewController!.view = container
    container.addSubview(view)
    // content respects the safe area — the status bar and home
    // indicator are not ours to paint under
    view.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      view.topAnchor.constraint(equalTo: container.safeAreaLayoutGuide.topAnchor),
      view.bottomAnchor.constraint(equalTo: container.safeAreaLayoutGuide.bottomAnchor),
      view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
    ])
    window!.makeKeyAndVisible()
    dengView = view
    view.becomeFirstResponder()
    view.pull()
    sendPlatformInfo(canvasPlatformInfoJSON(window: window!))
    DebugServer.startIfRequested { line in
      debugCommandOnMain(line)
    }

    let tickMs = deng_tick_interval_ms()
    if tickMs > 0 {
      Timer.scheduledTimer(withTimeInterval: Double(tickMs) / 1000.0, repeats: true) { _ in
        deng_tick()
      }
    }
    // display-linked dirty check: async invalidations (tick, timers)
    // repaint within one frame, idle costs nothing but a flag read
    displayLink = CADisplayLink(target: self, selector: #selector(tickLink))
    displayLink?.add(to: .main, forMode: .common)
  }

  @objc func tickLink() {
    dengView?.pullIfDirty()
  }
}

final class AppDelegate: UIResponder, UIApplicationDelegate {
  func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
    let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
    config.delegateClass = SceneDelegate.self
    return config
  }
}

// no SwiftUI lifecycle — the scene delegate owns the window, main is
// the plain UIApplicationMain entry the linker expects
UIApplicationMain(
  CommandLine.argc,
  CommandLine.unsafeArgv,
  nil,
  NSStringFromClass(AppDelegate.self)
)
