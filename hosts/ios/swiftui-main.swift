import UIKit
import SwiftUI
import Combine

// iOS semantic shell. UIKit/SwiftUI owns the main thread; MoonBit runs on a
// dedicated runtime thread. Every FFI call is marshalled through the command
// queue below — the hard-won part of the wei spike is preserved, while the
// event loop itself is dengui's pull model rather than wei's wei_run loop.

// MARK: - Runtime-thread command bridge

enum ShellCommand {
  case uiEvent(Int32, String)
  case hostEvent(String)
  case key(String)
  case inputFocused
  case pull((String) -> Void)
  case ack(Int64)
  case debug(String, (String) -> Void)
  case platformInfo(String)
  case geometryFlush(Int64, Int64)
  case audioIntent((String) -> Void)
  case audioPosition(Double)
}

final class MoonbitRuntime: @unchecked Sendable {
  // Queue and wake flags are protected by `condition`. SwiftUI object
  // references crossing this boundary are always dispatched back to main.
  static let shared = MoonbitRuntime()

  private let condition = NSCondition()
  private var commands: [ShellCommand] = []
  private var wakePending = false
  private var pullPending = false
  private var started = false
  private var store: MirrorStore?
  private var nextTickAt: Date?

  func start() {
    condition.lock()
    if started {
      condition.unlock()
      return
    }
    started = true
    condition.unlock()

    Thread.detachNewThread {
      moonbit_init()
      deng_setup()
      // Host-owned audio: a valid intent means the audio service drives
      // positions, so the tick fallback must not run — both advancing
      // position would double-drive playback. This read is legal here
      // because start() already runs on the runtime thread.
      let audioContract = DengAudioService.contractPresent {
        takeMoonbitString(deng_audio_intent())
      }
      if audioContract {
        DispatchQueue.main.async {
          self.startAudioService()
        }
      }
      let tickMs = audioContract ? 0 : deng_tick_interval_ms()
      if tickMs > 0 {
        self.nextTickAt = Date().addingTimeInterval(Double(tickMs) / 1000.0)
      }
      self.runLoop(tickMs: tickMs)
    }
  }

  // Owned here rather than by the app struct: the runtime singleton is the
  // one object every event path (mirror taps, keys, debug commands) can
  // already reach, and every one of those paths must reconcile the service.
  private(set) var audioService: DengAudioService?

  private func startAudioService() {
    guard audioService == nil else { return }
    let service = DengAudioService(
      readIntent: { [weak self] in
        self?.audioIntentSync() ?? ""
      },
      pushPosition: { [weak self] position in
        self?.enqueue(.audioPosition(position))
      }
    )
    service.start()
    audioService = service
  }

  // Synchronous intent read for the audio service: same semaphore shape as
  // debugCommandSync. Command order is FIFO, so an intent read enqueued
  // after a uiEvent always observes the updated model. Only ever called
  // from the service's main-thread timer.
  func audioIntentSync() -> String {
    let semaphore = DispatchSemaphore(value: 0)
    let box = DebugResponseBox()
    enqueue(.audioIntent { response in
      box.store(response)
      semaphore.signal()
    })
    semaphore.wait()
    return box.load()
  }

  private func runLoop(tickMs: Int32) {
    while true {
      autoreleasepool {
        let timeoutMs: Int32
        if tickMs > 0 {
          timeoutMs = min(20, tickMs)
        } else {
          timeoutMs = 20
        }
        let pending = waitForCommands(timeoutMs: timeoutMs)
        for command in pending {
          execute(command)
        }
        if tickMs > 0, let due = nextTickAt, Date() >= due {
          deng_tick()
          nextTickAt = Date().addingTimeInterval(Double(tickMs) / 1000.0)
        }
      }
    }
  }

  func attach(_ store: MirrorStore) {
    condition.lock()
    self.store = store
    condition.unlock()
    requestPull()
  }

  private func enqueueLocked(_ command: ShellCommand) {
    commands.append(command)
    wakePending = true
    condition.signal()
  }

  func enqueue(_ command: ShellCommand) {
    condition.lock()
    enqueueLocked(command)
    condition.unlock()
  }

  func waitForCommands(timeoutMs: Int32) -> [ShellCommand] {
    condition.lock()
    if commands.isEmpty && !wakePending && timeoutMs != 0 {
      if timeoutMs < 0 {
        while commands.isEmpty && !wakePending {
          condition.wait()
        }
      } else {
        let deadline = Date().addingTimeInterval(Double(timeoutMs) / 1000.0)
        while commands.isEmpty && !wakePending {
          if !condition.wait(until: deadline) { break }
        }
      }
    }
    wakePending = false
    let pending = commands
    commands.removeAll()
    condition.unlock()
    return pending
  }

  func requestPull() {
    condition.lock()
    guard !pullPending else {
      condition.unlock()
      return
    }
    pullPending = true
    let attachedStore = store
    enqueueLocked(.pull { [weak self] json in
      guard !json.isEmpty else { return }
      DispatchQueue.main.async { [weak self] in
        guard let attachedStore else { return }
        let seq = attachedStore.apply(json)
        if seq > 0 { self?.enqueue(.ack(seq)) }
      }
    })
    condition.unlock()
  }

  private func clearPullPending() {
    condition.lock()
    pullPending = false
    condition.unlock()
  }

  func execute(_ command: ShellCommand) {
    switch command {
    case .uiEvent(let handler, let payload):
      guard let text = makeMoonbitString(payload) else { return }
      deng_ui_event(handler, text)
      moonbit_decref(text)
    case .hostEvent(let payload):
      guard let text = makeMoonbitString(payload) else { return }
      deng_host_event(text)
      moonbit_decref(text)
    case .key(let name):
      guard let text = makeMoonbitString(name) else { return }
      deng_semantic_key(text)
      moonbit_decref(text)
    case .inputFocused:
      deng_semantic_input_focused()
    case .pull(let completion):
      clearPullPending()
      guard deng_dirty() != 0 else {
        completion("")
        return
      }
      completion(takeMoonbitString(deng_ops()))
    case .ack(let seq):
      deng_output_ack(seq, 1)
    case .debug(let line, let completion):
      guard let input = makeMoonbitString(line) else {
        completion("{\"ok\":false,\"error\":\"string allocation failed\"}")
        return
      }
      let output = deng_debug_command(input)
      moonbit_decref(input)
      completion(takeMoonbitString(output))
    case .platformInfo(let json):
      guard let text = makeMoonbitString(json) else { return }
      deng_platform_info(text)
      moonbit_decref(text)
    case .geometryFlush(let outputSeq, let revision):
      deng_geometry_flush(outputSeq, revision)
    case .audioIntent(let completion):
      completion(takeMoonbitString(deng_audio_intent()))
    case .audioPosition(let position):
      deng_audio_position(position)
    }
  }

  func debugCommandSync(_ line: String) -> String {
    var commandLine = line
    if line.contains("native_layout") {
      var nativeLine: String?
      if Thread.isMainThread {
        nativeLine = store.flatMap { nativeLayoutCommandLine(line, store: $0) }
      } else {
        DispatchQueue.main.sync {
          nativeLine = store.flatMap { nativeLayoutCommandLine(line, store: $0) }
        }
      }
      if let nativeLine { commandLine = nativeLine }
    }
    if line.contains("screenshot") {
      var captureLine: String?
      if Thread.isMainThread {
        captureLine = hostCaptureCommandLine(line, view: firstCaptureView())
      } else {
        DispatchQueue.main.sync {
          captureLine = hostCaptureCommandLine(line, view: firstCaptureView())
        }
      }
      if let captureLine { commandLine = captureLine }
    }
    let semaphore = DispatchSemaphore(value: 0)
    let box = DebugResponseBox()
    enqueue(.debug(commandLine) { response in
      box.store(response)
      semaphore.signal()
    })
    semaphore.wait()
    let response = box.load()
    nudgeAudioService()
    return response
  }

  func sendPlatformInfo(_ json: String) {
    enqueue(.platformInfo(json))
  }
}

final class DebugResponseBox: @unchecked Sendable {
  private let lock = NSLock()
  private var value = "{\"ok\":false,\"error\":\"debug response missing\"}"

  func store(_ response: String) {
    lock.lock()
    value = response
    lock.unlock()
  }

  func load() -> String {
    lock.lock()
    defer { lock.unlock() }
    return value
  }
}

// Post-event audio reconcile, same shape as the web shell's post-event
// audio.sync(): without it a pause tap would only reach the service on its
// next 80ms tick while the host clock kept advancing. The nudge is async on
// main; correctness comes from the runtime queue being FIFO, not timing.
func nudgeAudioService() {
  DispatchQueue.main.async {
    MoonbitRuntime.shared.audioService?.sync()
  }
}

func sendUIEvent(_ handler: Int32, _ payload: String) {
  MoonbitRuntime.shared.enqueue(.uiEvent(handler, payload))
  nudgeAudioService()
}

/// Enqueue an application-defined asynchronous platform fact. Safe to call
/// from any thread; the runtime queue preserves FIFO order before the FFI
/// crosses into MoonBit. The payload is opaque to the host — JSON is common,
/// but the schema belongs to the application.
func sendHostEvent(_ payload: String) {
  MoonbitRuntime.shared.enqueue(.hostEvent(payload))
  nudgeAudioService()
}

func sendKey(_ name: String) {
  MoonbitRuntime.shared.enqueue(.key(name))
  nudgeAudioService()
}

func sendInputFocused() {
  MoonbitRuntime.shared.enqueue(.inputFocused)
}

func uiSizeClassName(_ value: UIUserInterfaceSizeClass?) -> String {
  switch value {
  case .compact: return "compact"
  case .regular: return "regular"
  default: return ""
  }
}


func swiftUISizeClassName(_ value: UserInterfaceSizeClass?) -> String {
  switch value {
  case .compact: return "compact"
  case .regular: return "regular"
  default: return ""
  }
}

func measuredSafeAreaInsets(_ view: UIView) -> UIEdgeInsets {
  if #available(iOS 26.0, macCatalyst 26.0, *) {
    return view.edgeInsets(for: .safeArea())
  }
  return view.safeAreaInsets
}

func semanticKeyWindow() -> UIWindow? {
  for scene in UIApplication.shared.connectedScenes {
    guard let windowScene = scene as? UIWindowScene else { continue }
    if let key = windowScene.windows.first(where: { $0.isKeyWindow }) { return key }
    if let first = windowScene.windows.first { return first }
  }
  return nil
}

func semanticPlatformInfoJSON(
  keyboardVisible: Bool = false,
  keyboardBottomInset: Double = 0,
  viewportWidth: Double? = nil,
  viewportHeight: Double? = nil,
  safeAreaTop: Double? = nil,
  safeAreaBottom: Double? = nil,
  safeAreaLeading: Double? = nil,
  safeAreaTrailing: Double? = nil,
  horizontalSizeClassName: String? = nil,
  verticalSizeClassName: String? = nil
) -> String {
  let window = semanticKeyWindow()
  let frame = window?.bounds ?? UIScreen.main.bounds
  let safe = window.map(measuredSafeAreaInsets) ?? .zero
  let traits = window?.traitCollection
  let object: [String: Any] = [
    "os": "ios",
    "backend": "semantic",
    "host": "swiftui-uikit",
    "viewport_width": viewportWidth ?? Double(frame.width),
    "viewport_height": viewportHeight ?? Double(frame.height),
    "scale": Double(UIScreen.main.scale),
    "safe_area_top": safeAreaTop ?? Double(safe.top),
    "safe_area_bottom": safeAreaBottom ?? Double(safe.bottom),
    "safe_area_leading": safeAreaLeading ?? Double(safe.left),
    "safe_area_trailing": safeAreaTrailing ?? Double(safe.right),
    "keyboard_visible": keyboardVisible,
    "keyboard_bottom_inset": keyboardBottomInset,
    "reduce_motion": UIAccessibility.isReduceMotionEnabled,
    "horizontal_size_class": horizontalSizeClassName ?? uiSizeClassName(traits?.horizontalSizeClass),
    "vertical_size_class": verticalSizeClassName ?? uiSizeClassName(traits?.verticalSizeClass),
    "content_size_category": traits?.preferredContentSizeCategory.rawValue ?? "",
    "lifecycle": "active",
  ]
  guard let data = try? JSONSerialization.data(withJSONObject: object),
        let json = String(data: data, encoding: .utf8) else { return "{}" }
  return json
}

func keyboardFactsFromWindowFrame(endFrame: CGRect) -> (Bool, Double) {
  guard let window = semanticKeyWindow() ?? activePlatformFactsMeasurementView?.window else { return (false, 0) }
  let frameInWindow = window.convert(endFrame, from: nil)
  let overlap = max(0, Double(window.bounds.maxY - frameInWindow.minY))
  // keyboard_bottom_inset is additional obstruction beyond the bottom safe
  // area, so callers can subtract both without double-counting the home area.
  let inset = max(0, overlap - Double(window.safeAreaInsets.bottom))
  return (inset > 0.5, inset)
}

// MARK: - iOS platform fact probe

private weak var activePlatformFactsMeasurementView: UIView?

private final class WindowSafeAreaMeasurementView: UIView {
  var publish: (UIView) -> Void = { _ in }
  private var lastPublished: UIEdgeInsets?
  private var lastPublishedSize: CGSize?
  private var traitChangeRegistration: (any UITraitChangeRegistration)?

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if #available(iOS 17.0, macCatalyst 17.0, *), traitChangeRegistration == nil {
      traitChangeRegistration = registerForTraitChanges(
        [UITraitHorizontalSizeClass.self, UITraitVerticalSizeClass.self]
      ) { (view: WindowSafeAreaMeasurementView, _) in
        view.publishIfNeeded()
      }
    }
  }

  override func safeAreaInsetsDidChange() {
    super.safeAreaInsetsDidChange()
    publishIfNeeded()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    publishIfNeeded()
  }

  private func publishIfNeeded() {
    let measured = measuredSafeAreaInsets(self)
    let size = bounds.size
    guard window != nil else { return }
    guard lastPublished != measured || lastPublishedSize != size else { return }
    lastPublished = measured
    lastPublishedSize = size
    publish(self)
  }
}

private final class PlatformFactsProbeView: UIView {
  var publish: (UIView) -> Void = { _ in }
  private var measurementView: WindowSafeAreaMeasurementView?

  override var intrinsicContentSize: CGSize {
    CGSize(width: 1, height: 1)
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    guard let window, measurementView == nil else { return }
    // SwiftUI content is already inside the safe area, so an in-hierarchy
    // probe inherits zero insets. Measure a transparent full-window overlay:
    // as a direct edge-to-edge window child it receives the device's real
    // safe-area insets without intercepting input or affecting presentation.
    let measurement = WindowSafeAreaMeasurementView()
    measurement.isUserInteractionEnabled = false
    measurement.alpha = 0
    measurement.translatesAutoresizingMaskIntoConstraints = false
    measurement.publish = { [weak self] measuredView in
      self?.publish(measuredView)
    }
    window.addSubview(measurement)
    NSLayoutConstraint.activate([
      measurement.topAnchor.constraint(equalTo: window.topAnchor),
      measurement.bottomAnchor.constraint(equalTo: window.bottomAnchor),
      measurement.leadingAnchor.constraint(equalTo: window.leadingAnchor),
      measurement.trailingAnchor.constraint(equalTo: window.trailingAnchor),
    ])
    measurementView = measurement
    activePlatformFactsMeasurementView = measurement
  }
}

private struct PlatformFactsProbe: UIViewRepresentable {
  var publish: (UIView) -> Void

  func makeUIView(context: Context) -> PlatformFactsProbeView {
    let view = PlatformFactsProbeView()
    view.publish = publish
    return view
  }

  func updateUIView(_ uiView: PlatformFactsProbeView, context: Context) {
    uiView.publish = publish
  }
}

// MARK: - iOS app

@main
struct DenguiSemanticIOSApp: App {
  @StateObject private var store = MirrorStore()
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  @State private var keyboardVisible = false
  @State private var keyboardBottomInset = 0.0
  private let pullTimer = Timer.publish(every: 1.0 / 30.0, on: .main, in: .common).autoconnect()

  init() {
    MoonbitRuntime.shared.start()
    // Seed facts before opening the socket; onAppear later replaces this
    // screen-sized snapshot with the real window/safe-area facts.
    MoonbitRuntime.shared.sendPlatformInfo(semanticPlatformInfoJSON())
    // Simulator/smoke-test hook: deliberately independent of the debug
    // socket, so it exercises the same production FIFO host-event path an
    // HTTP or authorization callback uses. It is inert unless explicitly set.
    if let smokePayload = ProcessInfo.processInfo.environment["DENGUI_HOST_EVENT_SMOKE"] {
      DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
        sendHostEvent(smokePayload)
      }
    }
    DebugServer.startIfRequested { line in
      MoonbitRuntime.shared.debugCommandSync(line)
    }
  }

  private func publishFacts(geometry: GeometryProxy, measurement: UIView?) {
    // The direct full-window measurement view is the reliable fact source on
    // iOS 26+: UIWindowScene.windows can be empty for a SwiftUI scene even
    // while its view hierarchy is visible. GeometryReader still supplies the
    // content-layout invalidation signal; window geometry itself comes from
    // the measured UIKit view.
    let factView = measurement ?? activePlatformFactsMeasurementView
    let measuredSize = factView?.bounds.size ?? .zero
    let measuredInsets = factView.map(measuredSafeAreaInsets)
    let measuredHorizontal = factView.map { uiSizeClassName($0.traitCollection.horizontalSizeClass) }
    let measuredVertical = factView.map { uiSizeClassName($0.traitCollection.verticalSizeClass) }
    MoonbitRuntime.shared.sendPlatformInfo(
      semanticPlatformInfoJSON(
        keyboardVisible: keyboardVisible,
        keyboardBottomInset: keyboardBottomInset,
        viewportWidth: measuredSize.width > 0 ? Double(measuredSize.width) : nil,
        viewportHeight: measuredSize.height > 0 ? Double(measuredSize.height) : nil,
        safeAreaTop: measuredInsets.map { Double($0.top) },
        safeAreaBottom: measuredInsets.map { Double($0.bottom) },
        safeAreaLeading: measuredInsets.map { Double($0.left) },
        safeAreaTrailing: measuredInsets.map { Double($0.right) },
        horizontalSizeClassName: measuredHorizontal ?? swiftUISizeClassName(horizontalSizeClass),
        verticalSizeClassName: measuredVertical ?? swiftUISizeClassName(verticalSizeClass)
      )
    )
  }

  var body: some Scene {
    WindowGroup {
      GeometryReader { geometry in
        SemanticRootView(store: store)
          .overlay(
            PlatformFactsProbe(publish: { measuredView in
              publishFacts(geometry: geometry, measurement: measuredView)
            })
            .frame(width: 1, height: 1),
            alignment: .topLeading
          )
          .onAppear {
            // Capability declaration first (see the macOS host): output_seq 0
            // closes the settle gate until the first real flush arrives.
            MoonbitRuntime.shared.enqueue(.geometryFlush(0, 0))
            store.onGeometryFlush = { outputSeq, revision in
              MoonbitRuntime.shared.enqueue(.geometryFlush(outputSeq, revision))
            }
            MoonbitRuntime.shared.attach(store)
            publishFacts(geometry: geometry, measurement: nil)
          }
          .onReceive(pullTimer) { _ in
            if scenePhase == .active { MoonbitRuntime.shared.requestPull() }
          }
          .onChange(of: scenePhase) { _, phase in
            if phase == .active { MoonbitRuntime.shared.requestPull() }
          }
          .onChange(of: geometry.size) { _, _ in publishFacts(geometry: geometry, measurement: nil) }
          .onChange(of: horizontalSizeClass) { _, _ in publishFacts(geometry: geometry, measurement: nil) }
          .onChange(of: verticalSizeClass) { _, _ in publishFacts(geometry: geometry, measurement: nil) }
          .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            publishFacts(geometry: geometry, measurement: nil)
          }
          .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { notification in
            guard let endFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            let facts = keyboardFactsFromWindowFrame(endFrame: endFrame)
            keyboardVisible = facts.0
            keyboardBottomInset = facts.1
            publishFacts(geometry: geometry, measurement: nil)
          }
          .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
            keyboardBottomInset = 0
            publishFacts(geometry: geometry, measurement: nil)
          }
      }
    }
  }
}
