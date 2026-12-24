import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
#if canImport(DenguiBridge)
import DenguiBridge
#endif

private func takeMoonbitString(_ ptr: UnsafePointer<UInt16>?) -> String {
  guard let ptr else { return "" }
  let count = Int(deng_moonbit_string_len(ptr))
  let s = String(utf16CodeUnits: ptr, count: count)
  moonbit_decref(UnsafeMutablePointer(mutating: ptr))
  return s
}

private func makeMoonbitString(_ s: String) -> moonbit_string_t? {
  let units = Array(s.utf16)
  guard let ptr = moonbit_make_string_raw(Int32(units.count)) else { return nil }
  for (i, u) in units.enumerated() { ptr[i] = u }
  return ptr
}

private func takeMoonbitBytes(_ ptr: UnsafePointer<UInt8>?) -> Data? {
  guard let ptr else { return nil }
  let count = Int(deng_moonbit_bytes_len(ptr))
  let data = Data(bytes: ptr, count: max(0, count))
  moonbit_decref(UnsafeMutablePointer(mutating: ptr))
  return data
}

private func makeMoonbitBytes(_ data: Data) -> moonbit_bytes_t? {
  guard let ptr = moonbit_make_bytes(Int32(data.count), 0) else { return nil }
  if !data.isEmpty {
    data.withUnsafeBytes { raw in
      if let base = raw.baseAddress {
        memcpy(ptr, base, data.count)
      }
    }
  }
  return ptr
}

private struct StepEnvelope<VM: Decodable>: Decodable {
  let rev: Int32
  let changed: Bool
  let viewModel: VM?
  let effects: [EffectRequestModel]
  let pendingEffects: Int32
  let subOps: [SubOpModel]?
  let activeSubscriptions: Int32?
  let changedSlices: [String]?
  let cancelledEffects: [Int32]?

  enum CodingKeys: String, CodingKey {
    case rev
    case changed
    case viewModel = "view_model"
    case effects
    case pendingEffects = "pending_effects"
    case subOps = "sub_ops"
    case activeSubscriptions = "active_subscriptions"
    case changedSlices = "changed_slices"
    case cancelledEffects = "cancelled_effects"
  }
}

private struct SliceKey: CodingKey {
  let stringValue: String
  var intValue: Int? { nil }
  init(stringValue: String) { self.stringValue = stringValue }
  init?(intValue: Int) { return nil }
}

// MoonBit serializes maps with unique keys. For large bridge steps, letting
// Foundation identify the JSON types avoids throwing on every mismatched
// Decodable probe while building the raw snapshot. Keep the typed observers
// on the original bytes, including any fields unknown to the host.
private enum BridgeSnapshot {
  private enum Unsupported: Error { case value }

  static func slices(_ data: Data) -> [String: JSONValue]? {
    guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let fields = root["slices"] as? [String: Any] else { return nil }
    return try? fields.mapValues(convert)
  }

  private static func convert(_ raw: Any) throws -> JSONValue {
    if let text = raw as? String { return .string(text) }
    if let n = raw as? NSNumber {
      if CFGetTypeID(n) == CFBooleanGetTypeID() { return .bool(n.boolValue) }
      // NSDecimalNumber can round differently from JSONDecoder. Fall back to
      // the normal decoder for the entire slice map in that case.
      guard !(n is NSDecimalNumber), n.doubleValue.isFinite else { throw Unsupported.value }
      return .number(n.doubleValue)
    }
    if let fields = raw as? [String: Any] { return .object(try fields.mapValues(convert)) }
    if let list = raw as? [Any] { return .array(try list.map(convert)) }
    if raw is NSNull { return .null }
    throw Unsupported.value
  }
}

private struct SliceObserver {
  weak var owner: AnyObject?
  typealias Publish = @MainActor () -> Void
  let prepare: (KeyedDecodingContainer<SliceKey>, SliceKey, JSONValue) -> Publish
  let decodeData: (Data, JSONValue) -> Publish
  let applyMerged: @MainActor (JSONValue) -> Void
}

private func extractValuesPatch(_ value: JSONValue) -> [String: JSONValue]? {
  guard case .object(let obj) = value,
        obj.count == 1,
        case .object(let values)? = obj["$values"] else {
    return nil
  }
  return values
}

private struct WeakScreenObserver {
  weak var owner: AnyObject?
  typealias Publish = @MainActor () -> Void
  let prepare: ((KeyedDecodingContainer<SliceKey>, SliceKey) -> Publish?)?
  let decodeData: ((Data) -> Publish?)?
  let applyDecodedScreen: (@MainActor (DengUiScreen) -> Void)?
  let applyBinaryPatch: (@MainActor (DengBinaryValuesPatch) -> Void)?
  let apply: @MainActor (JSONValue) -> Void
}

// Keep the decoder local and publish only after the whole envelope is valid.
private struct PreparedStep<VM: Decodable>: DecodableWithConfiguration {
  struct DecodingConfiguration {
    let observers: [String: [SliceObserver]]
    let screenObservers: [String: [WeakScreenObserver]]
    let debug: Bool
    let bridgeData: Data?
  }
  private enum DebugKey: String, CodingKey { case step }
  private enum Fields: String, CodingKey { case slices }
  let step: StepEnvelope<VM>?
  var snapshot: [String: JSONValue]?
  var updates: [String: [SliceObserver.Publish]] = [:]
  var screenUpdates: [String: [WeakScreenObserver.Publish?]] = [:]

  init(from decoder: Decoder, configuration: DecodingConfiguration) throws {
    let source: Decoder
    if configuration.debug {
      let root = try decoder.container(keyedBy: DebugKey.self)
      guard root.contains(.step), try !root.decodeNil(forKey: .step) else {
        step = nil
        return
      }
      source = try root.superDecoder(forKey: .step)
    } else {
      source = decoder
    }
    step = try StepEnvelope<VM>(from: source)
    let fields = try source.container(keyedBy: Fields.self)
    guard fields.contains(.slices), try !fields.decodeNil(forKey: .slices) else { return }
    if let data = configuration.bridgeData, data.count >= 1024,
       let fast = BridgeSnapshot.slices(data) {
      snapshot = fast
    } else {
      snapshot = try fields.decode([String: JSONValue].self, forKey: .slices)
    }
    guard let raw = snapshot, !raw.isEmpty,
          (!configuration.observers.isEmpty || !configuration.screenObservers.isEmpty) else { return }
    let slices = try fields.nestedContainer(keyedBy: SliceKey.self, forKey: .slices)
    for (name, value) in raw {
      // Patch observers decode only the merged snapshot, never the envelope.
      let isPatch = extractValuesPatch(value) != nil
      guard !isPatch else { continue }
      let key = SliceKey(stringValue: name)
      if let observers = configuration.observers[name] {
        updates[name] = observers.compactMap { observer in
          observer.owner == nil ? nil : observer.prepare(slices, key, value)
        }
      }
      if value != .null, let scrObservers = configuration.screenObservers[name] {
        screenUpdates[name] = scrObservers.map { observer in
          guard observer.owner != nil, let prep = observer.prepare else { return nil }
          return prep(slices, key)
        }
      }
    }
  }
}

@MainActor
public final class SliceBox<S: Decodable & Equatable & Sendable>: ObservableObject {
  @Published public private(set) var value: S

  init(initial: S) {
    self.value = initial
  }

  fileprivate func update(_ next: S) {
    if value != next {
      value = next
    }
  }
}

// Scaling a one-point metric rounds to a display pixel. That gave the
// same Dynamic Type category different breakpoints on 2x and 3x devices.
// Use the body font ratio for both the core and the native layout.
@MainActor
@propertyWrapper
struct DengFontScale: DynamicProperty {
  #if os(iOS)
  @Environment(\.dynamicTypeSize) private var size

  private static let ratios: [DynamicTypeSize: CGFloat] = {
    func bodySize(_ size: DynamicTypeSize) -> CGFloat {
      let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
      return UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits).pointSize
    }
    let base = bodySize(.large)
    return Dictionary(uniqueKeysWithValues: DynamicTypeSize.allCases.map { ($0, bodySize($0) / base) })
  }()

  static func ratio(for size: DynamicTypeSize) -> CGFloat { ratios[size] ?? 1 }
  var wrappedValue: CGFloat { Self.ratio(for: size) }
  #else
  @ScaledMetric(relativeTo: .body) private var points: CGFloat = 100
  var wrappedValue: CGFloat { points / 100 }
  #endif
}

// Observe the content viewport, in the same logical units as the SwiftUI grid.
// Keep timestamps out of the comparison so a model update cannot trigger
// another environment step when none of these platform facts changed.
private struct DengHostFacts: Equatable {
  let size: CGSize
  let insets: EdgeInsets
  let scale: CGFloat
  let fontScale: CGFloat
  let scheme: ColorScheme
  let reduceMotion: Bool
  let locale: Locale
  let phase: ScenePhase
}

extension EnvironmentValues {
  #if (DENGUI_IOS_CAPTURE && targetEnvironment(simulator)) || (DENGUI_SEMANTIC_PROBE && os(macOS))
  private struct CaptureMotion: EnvironmentKey {
    static let defaultValue = false
  }
  var dengCaptureReduceMotion: Bool {
    get { self[CaptureMotion.self] }
    set { self[CaptureMotion.self] = newValue }
  }
  var dengReduceMotion: Bool { accessibilityReduceMotion || dengCaptureReduceMotion }
  #else
  var dengReduceMotion: Bool { accessibilityReduceMotion }
  #endif
}

private struct DengHost<VM: Decodable & Sendable>: ViewModifier {
  let core: DengCore<VM>
  @Environment(\.displayScale) private var scale
  @DengFontScale private var fontScale: CGFloat
  @Environment(\.colorScheme) private var scheme
  @Environment(\.dengReduceMotion) private var reduceMotion
  @Environment(\.locale) private var locale
  @Environment(\.scenePhase) private var phase

  func body(content: Content) -> some View {
    content.background {
      GeometryReader { proxy in
        let facts = DengHostFacts(size: proxy.size, insets: proxy.safeAreaInsets,
          scale: scale, fontScale: fontScale,
          scheme: scheme, reduceMotion: reduceMotion, locale: locale, phase: phase)
        Color.clear.onChange(of: facts, initial: true) { _, next in
          core.start()
          core.updateAppleEnvironment(
            size: next.size, scale: next.scale, insets: next.insets,
            lifecycle: next.phase == .background ? "background" : next.phase == .inactive ? "inactive" : "active",
            fontScale: next.fontScale, colorScheme: next.scheme,
            reduceMotion: next.reduceMotion, locale: next.locale
          )
        }
      }
      .allowsHitTesting(false)
    }
  }
}

extension View {
  /// Start the core and keep its viewport and preferences in sync at the root.
  func dengHost<VM>(_ core: DengCore<VM>) -> some View {
    modifier(DengHost(core: core))
  }
}

/// Coalesces high-frequency events (e.g. sliders, gestures, scroll sync) into at most
/// one batch per frame. Entries with the same non-nil `key` overwrite in-place at the
/// tail (last-wins), preserving causal order of last writes across keys.
@MainActor
final class DengFrameCoalescer<Payload> {
  typealias CancelFrame = () -> Void
  typealias FrameScheduler = (@escaping @MainActor () -> Void) -> CancelFrame

  private struct Entry {
    let key: String?
    let payload: Payload
  }

  private let onFlush: @MainActor ([Payload]) -> Void
  private let scheduleFrame: FrameScheduler
  private var queue: [Entry] = []
  private var cancelPending: CancelFrame?

  init(
    scheduleFrame: @escaping FrameScheduler = { cb in
      var cancelled = false
      let item = DispatchWorkItem {
        guard !cancelled else { return }
        MainActor.assumeIsolated { cb() }
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(16), execute: item)
      return {
        cancelled = true
        item.cancel()
      }
    },
    onFlush: @escaping @MainActor ([Payload]) -> Void
  ) {
    self.scheduleFrame = scheduleFrame
    self.onFlush = onFlush
  }

  var pendingCount: Int { queue.count }

  func enqueue(_ payload: Payload, key: String? = nil) {
    if let key {
      queue.removeAll { $0.key == key }
    }
    queue.append(Entry(key: key, payload: payload))
    if cancelPending == nil {
      cancelPending = scheduleFrame { [weak self] in
        self?.flush()
      }
    }
  }

  func flush() {
    let cancel = cancelPending
    cancelPending = nil
    cancel?()
    guard !queue.isEmpty else { return }
    let batch = queue.map(\.payload)
    queue.removeAll(keepingCapacity: true)
    onFlush(batch)
  }

  func cancel() {
    let cancel = cancelPending
    cancelPending = nil
    cancel?()
    queue.removeAll(keepingCapacity: false)
  }
}

@MainActor
public final class DengCore<VM: Decodable & Sendable>: ObservableObject {
  @Published private(set) var viewModel: VM
  @Published private(set) var rev: Int32 = 0
  @Published private(set) var pendingEffects: Int32 = 0
  @Published private(set) var activeSubscriptions: Int32 = 0
  @Published private(set) var lastChangedSlices: [String] = []
  @Published private(set) var slices: [String: JSONValue] = [:]
  @Published private(set) var lastDecodeError: String? = nil
  /// Opt in only for synthetic fixtures. An effect can contain private local records.
  var includeDecodePayloads = false

  let effectRuntime: EffectRuntime
  let subscriptionRuntime: SubscriptionRuntime
  public let isOffMainThread: Bool
  private let coreQueue: DispatchQueue?
  private var pendingCoreOps: Int = 0
  private var idleContinuations: [CheckedContinuation<Void, Never>] = []
  private var started = false
  private var debugServerStarted = false
  private var opQueue: [() -> Void] = []
  private var isDraining = false
  private var isFlushingCoalesced = false

  private enum CoreStepOutcome: Sendable {
    case decodedBinary(DengDgw2StepFrame)
    case binaryDecodeFailure(byteCount: Int, errorDescription: String)
    case jsonString(String)
    case none
  }
  private lazy var coalescer: DengFrameCoalescer<String> = DengFrameCoalescer { [weak self] batch in
    guard let self else { return }
    self.isFlushingCoalesced = true
    if batch.count == 1 {
      self.dispatchJSON(batch[0])
    } else {
      self.dispatchJSON("[" + batch.joined(separator: ",") + "]")
    }
    self.isFlushingCoalesced = false
  }
  private var effectTasks: [Int32: Task<Void, Never>] = [:]
  private var sliceObservers: [String: [SliceObserver]] = [:]
  private var screenObservers: [String: [WeakScreenObserver]] = [:]
  private var lastBinaryScreens: [String: DengUiScreen] = [:]

  func observeScreen(key: String, owner: AnyObject, apply: @escaping @MainActor (JSONValue) -> Void) {
    screenObservers[key, default: []].append(WeakScreenObserver(owner: owner, prepare: nil, decodeData: nil, applyDecodedScreen: nil, applyBinaryPatch: nil, apply: apply))
    if let current = publishingSlices?[key] ?? slices[key] {
      apply(current)
    }
  }

  /// Observe a screen slice with single-pass direct decoding from the incoming step
  /// bytes, avoiding JSONValue -> Data -> Decodable round-trips on full screen updates.
  func observeScreen<S: Decodable & Sendable>(
    key: String,
    owner: AnyObject,
    as _: S.Type,
    applyDecoded: @escaping @MainActor (S) -> Void,
    applyRaw: @escaping @MainActor (JSONValue) -> Void,
    applyBinaryPatch: (@MainActor (DengBinaryValuesPatch) -> Void)? = nil
  ) {
    let applyTypedScreen: (@MainActor (DengUiScreen) -> Void)? = {
      if S.self == DengUiScreen.self {
        return { screen in
          if let cast = screen as? S { applyDecoded(cast) }
        }
      }
      return nil
    }()
    screenObservers[key, default: []].append(WeakScreenObserver(
      owner: owner,
      prepare: { slices, name in
        guard let decoded = try? slices.decode(S.self, forKey: name) else { return nil }
        return { applyDecoded(decoded) }
      },
      decodeData: { data in
        guard let decoded = try? JSONDecoder().decode(S.self, from: data) else { return nil }
        return { applyDecoded(decoded) }
      },
      applyDecodedScreen: applyTypedScreen,
      applyBinaryPatch: applyBinaryPatch,
      apply: applyRaw
    ))
    if let current = publishingSlices?[key] ?? slices[key] {
      applyRaw(current)
    } else if let cached = lastBinaryScreens[key], let fn = applyTypedScreen {
      fn(cached)
    }
  }

  static func applyingValuesPatchJSON(_ values: [String: JSONValue], to prev: JSONValue) -> JSONValue {
    DengSemanticProtocol.applyValuesPatchJSON(values, to: prev)
  }
  private var publishingSlices: [String: JSONValue]?
  private let decoder = JSONDecoder()
  private let encoder = JSONEncoder()

  init(
    initial: VM,
    effectRuntime: EffectRuntime? = nil,
    subscriptionRuntime: SubscriptionRuntime? = nil,
    offMainThread: Bool = false,
    coreQueue: DispatchQueue? = nil
  ) {
    let network = DengResource { EffectRuntime.makeSharedSession() }
    let subRuntime = subscriptionRuntime ?? SubscriptionRuntime(network: network)
    let effRuntime = effectRuntime ?? EffectRuntime(network: network)
    self.viewModel = initial
    self.effectRuntime = effRuntime
    self.subscriptionRuntime = subRuntime
    self.effectRuntime.subscriptionRuntime = subRuntime
    self.isOffMainThread = offMainThread
    self.coreQueue = offMainThread ? (coreQueue ?? DispatchQueue(label: "ai.dengui.core", qos: .userInitiated)) : nil
  }

  /// Waits until all queued off-main-thread Core operations and their `@MainActor` commits finish.
  public func awaitCoreIdle() async {
    if pendingCoreOps == 0 { return }
    await withCheckedContinuation { cont in
      if pendingCoreOps == 0 {
        cont.resume()
      } else {
        idleContinuations.append(cont)
      }
    }
  }

  private func finishCoreOp() {
    pendingCoreOps = max(0, pendingCoreOps - 1)
    if pendingCoreOps == 0 && !idleContinuations.isEmpty {
      let continuations = idleContinuations
      idleContinuations.removeAll()
      for cont in continuations {
        cont.resume()
      }
    }
  }

  private func runCoreStepOffMain(_ work: @escaping @Sendable () -> CoreStepOutcome) {
    guard let queue = coreQueue else { return }
    pendingCoreOps += 1
    queue.async { [weak self] in
      let outcome = work()
      Task { @MainActor [weak self] in
        guard let self else { return }
        defer { self.finishCoreOp() }
        switch outcome {
        case .decodedBinary(let frame):
          self.applyDecodedBinaryStep(frame)
        case .binaryDecodeFailure(let byteCount, let errorDescription):
          self.recordDecodeError(
            context: "dgw2_step",
            payloadSnippet: "DGW2(\(byteCount) bytes)",
            error: NSError(domain: "DengBinaryWire", code: 3, userInfo: [NSLocalizedDescriptionKey: errorDescription])
          )
        case .jsonString(let raw):
          self.applyBridgeStepJSON(raw)
        case .none:
          break
        }
      }
    }
  }

  /// Test hook: runs a binary step producer + DGW2 decode on the serial off-main-thread core queue
  /// and commits the decoded `DengDgw2StepFrame` back on `@MainActor`.
  func submitOffMainBinaryFrame(_ produce: @escaping @Sendable () -> Data?) {
    if isOffMainThread {
      runCoreStepOffMain {
        guard let data = produce() else { return .none }
        do {
          let decoded = try DengBinaryWire.decodeStep(data)
          return .decodedBinary(decoded)
        } catch {
          return .binaryDecodeFailure(byteCount: data.count, errorDescription: String(describing: error))
        }
      }
    } else if let data = produce() {
      applyBinaryStep(data)
    }
  }

  private func drainQueue() {
    guard !isDraining else { return }
    isDraining = true
    defer { isDraining = false }
    while !opQueue.isEmpty {
      let next = opQueue.removeFirst()
      next()
    }
  }

  private func enqueueOp(_ op: @escaping () -> Void) {
    opQueue.append(op)
    drainQueue()
  }

  private var useBinaryWire: Bool {
    deng_bridge_has_binary() != 0
  }

  func start() {
    guard !started else { return }
    started = true
    if isOffMainThread {
      runCoreStepOffMain {
        moonbit_init()
        deng_setup()
        if deng_bridge_has_binary() != 0, let frame = takeMoonbitBytes(deng_bridge_snapshot_bin()) {
          do {
            return .decodedBinary(try DengBinaryWire.decodeStep(frame))
          } catch {
            return .binaryDecodeFailure(byteCount: frame.count, errorDescription: String(describing: error))
          }
        }
        return .jsonString(takeMoonbitString(deng_snapshot()))
      }
      return
    }
    moonbit_init()
    deng_setup()
    if useBinaryWire, let frame = takeMoonbitBytes(deng_bridge_snapshot_bin()) {
      applyBinaryStep(frame)
      return
    }
    let raw = takeMoonbitString(deng_snapshot())
    applyBridgeStepJSON(raw)
  }

  func startDebugServerIfRequested() {
    guard !debugServerStarted else { return }
    debugServerStarted = true
    DebugServer.startIfRequested { [weak self] line in
      DispatchQueue.main.sync {
        self?.handleDebugCommand(line) ?? "{\"ok\":false,\"error\":\"core released\"}"
      }
    }
  }

  func updateAppleEnvironment(
    size: CGSize,
    scale: Double,
    insets: EdgeInsets = EdgeInsets(),
    lifecycle: String = "active",
    fontScale: Double? = nil,
    colorScheme: ColorScheme? = nil,
    reduceMotion: Bool = false,
    locale: Locale = .current
  ) {
    guard size.width > 0, size.height > 0 else { return }
    #if os(macOS)
    let osName = "macos"
    let rawScale = fontScale ?? 1
    #else
    let osName = "ios"
    let rawScale = fontScale ?? (Double(UIFontMetrics.default.scaledValue(for: 100.0)) / 100.0)
    #endif
    let nowMs = Double(Int64(Date().timeIntervalSince1970 * 1000.0))
    setEnvironment([
      // SwiftUI proposes the safe content size to the root. Preserve it
      // through Environment.safe_width()/safe_height() while also making
      // the physical window and logical leading/trailing insets observable.
      "viewport_width": .number(Double(size.width + insets.leading + insets.trailing)),
      "viewport_height": .number(Double(size.height + insets.top + insets.bottom)),
      "safe_area_top": .number(Double(insets.top)),
      "safe_area_leading": .number(Double(insets.leading)),
      "safe_area_bottom": .number(Double(insets.bottom)),
      "safe_area_trailing": .number(Double(insets.trailing)),
      "horizontal_size_class": .string(size.width < 600 ? "compact" : "regular"),
      "vertical_size_class": .string(size.height < 480 ? "compact" : "regular"),
      "scale": .number(scale > 0 ? scale : 1.0),
      "font_scale": .number(rawScale > 0 ? rawScale : 1),
      "color_scheme": .string(colorScheme.map { $0 == .dark ? "dark" : "light" } ?? ""),
      "reduce_motion": .bool(reduceMotion),
      "now_ms": .number(nowMs),
      "lifecycle": .string(lifecycle),
      "os": .string(osName),
      "host": .string("swiftui"),
      // Keep the script and region for catalog matching, e.g. zh-Hant-TW.
      "locale": .string(locale.identifier(.bcp47)),
    ])
  }

  func dispatch<E: Encodable>(_ event: E) {
    guard let data = try? encoder.encode(event),
          let json = String(data: data, encoding: .utf8) else { return }
    dispatchJSON(json)
  }

  public func dispatchJSON(_ json: String) {
    if !isFlushingCoalesced { coalescer.flush() }
    if isOffMainThread {
      runCoreStepOffMain {
        if deng_bridge_has_binary() != 0, let ptr = makeMoonbitBytes(Data(json.utf8)) {
          let frame = takeMoonbitBytes(deng_bridge_dispatch_bin(ptr))
          moonbit_decref(ptr)
          if let frame {
            do {
              return .decodedBinary(try DengBinaryWire.decodeStep(frame))
            } catch {
              return .binaryDecodeFailure(byteCount: frame.count, errorDescription: String(describing: error))
            }
          }
        }
        guard let ptr = makeMoonbitString(json) else { return .none }
        let raw = takeMoonbitString(deng_dispatch(ptr))
        moonbit_decref(ptr)
        return .jsonString(raw)
      }
      return
    }
    enqueueOp {
      if self.useBinaryWire, let ptr = makeMoonbitBytes(Data(json.utf8)) {
        let frame = takeMoonbitBytes(deng_bridge_dispatch_bin(ptr))
        moonbit_decref(ptr)
        if let frame {
          self.applyBinaryStep(frame)
          return
        }
      }
      guard let ptr = makeMoonbitString(json) else { return }
      let raw = takeMoonbitString(deng_dispatch(ptr))
      moonbit_decref(ptr)
      self.applyBridgeStepJSON(raw)
    }
  }

  func dispatchCoalesced<E: Encodable>(_ event: E, key: String? = nil) {
    guard let data = try? encoder.encode(event),
          let json = String(data: data, encoding: .utf8) else { return }
    dispatchCoalescedJSON(json, key: key)
  }

  public func dispatchCoalescedJSON(_ json: String, key: String? = nil) {
    if json.contains("$dengui_row"),
       let data = json.data(using: .utf8),
       let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
       obj["$dengui_row"] != nil {
      flushCoalesced()
      dispatchJSON(json)
      return
    }
    coalescer.enqueue(json, key: key)
  }

  public func flushCoalesced() {
    coalescer.flush()
  }

  func dispatchBatch<E: Encodable>(_ events: [E]) {
    guard let data = try? encoder.encode(events),
          let json = String(data: data, encoding: .utf8) else { return }
    dispatchJSON(json)
  }

  func setEnvironment(_ env: [String: JSONValue]) {
    if !isFlushingCoalesced { coalescer.flush() }
    guard let data = try? encoder.encode(env) else { return }
    if isOffMainThread {
      runCoreStepOffMain {
        if deng_bridge_has_binary() != 0, let ptr = makeMoonbitBytes(data) {
          let frame = takeMoonbitBytes(deng_bridge_set_env_bin(ptr))
          moonbit_decref(ptr)
          if let frame {
            do {
              return .decodedBinary(try DengBinaryWire.decodeStep(frame))
            } catch {
              return .binaryDecodeFailure(byteCount: frame.count, errorDescription: String(describing: error))
            }
          }
        }
        guard let json = String(data: data, encoding: .utf8),
              let ptr = makeMoonbitString(json) else { return .none }
        let raw = takeMoonbitString(deng_set_env(ptr))
        moonbit_decref(ptr)
        return .jsonString(raw)
      }
      return
    }
    enqueueOp {
      if self.useBinaryWire, let ptr = makeMoonbitBytes(data) {
        let frame = takeMoonbitBytes(deng_bridge_set_env_bin(ptr))
        moonbit_decref(ptr)
        if let frame {
          self.applyBinaryStep(frame)
          return
        }
      }
      guard let json = String(data: data, encoding: .utf8),
            let ptr = makeMoonbitString(json) else { return }
      let raw = takeMoonbitString(deng_set_env(ptr))
      moonbit_decref(ptr)
      self.applyBridgeStepJSON(raw)
    }
  }

  func resolve(effectId: Int32, result: JSONValue) {
    let resultData = (try? encoder.encode(result)) ?? Data("null".utf8)
    if isOffMainThread {
      runCoreStepOffMain {
        if deng_bridge_has_binary() != 0, let ptr = makeMoonbitBytes(resultData) {
          let frame = takeMoonbitBytes(deng_bridge_resolve_bin(effectId, ptr))
          moonbit_decref(ptr)
          if let frame {
            do {
              return .decodedBinary(try DengBinaryWire.decodeStep(frame))
            } catch {
              return .binaryDecodeFailure(byteCount: frame.count, errorDescription: String(describing: error))
            }
          }
        }
        let resultJSON = String(data: resultData, encoding: .utf8) ?? "null"
        guard let ptr = makeMoonbitString(resultJSON) else { return .none }
        let raw = takeMoonbitString(deng_resolve(effectId, ptr))
        moonbit_decref(ptr)
        return .jsonString(raw)
      }
      return
    }
    enqueueOp {
      if self.useBinaryWire, let ptr = makeMoonbitBytes(resultData) {
        let frame = takeMoonbitBytes(deng_bridge_resolve_bin(effectId, ptr))
        moonbit_decref(ptr)
        if let frame {
          self.applyBinaryStep(frame)
          return
        }
      }
      let resultJSON = String(data: resultData, encoding: .utf8) ?? "null"
      guard let ptr = makeMoonbitString(resultJSON) else { return }
      let raw = takeMoonbitString(deng_resolve(effectId, ptr))
      moonbit_decref(ptr)
      self.applyBridgeStepJSON(raw)
    }
  }

  private func describeDecodeError(_ error: Error) -> String {
    if !includeDecodePayloads {
      switch error {
      case DecodingError.keyNotFound(let key, _): return "keyNotFound('\(key.stringValue)')"
      case DecodingError.typeMismatch(let type, _): return "typeMismatch(\(type))"
      case DecodingError.valueNotFound(let type, _): return "valueNotFound(\(type))"
      case DecodingError.dataCorrupted: return "dataCorrupted"
      default: return String(describing: type(of: error))
      }
    }
    if let decodingError = error as? DecodingError {
      let pathString: ([CodingKey]) -> String = { keys in
        let joined = keys.map { key in
          if let idx = key.intValue { return "[\(idx)]" }
          return key.stringValue
        }.joined(separator: ".")
        return joined.isEmpty ? "<root>" : joined
      }
      switch decodingError {
      case .keyNotFound(let key, let ctx):
        return "keyNotFound('\(key.stringValue)') at \(pathString(ctx.codingPath)): \(ctx.debugDescription)"
      case .typeMismatch(let type, let ctx):
        return "typeMismatch(\(type)) at \(pathString(ctx.codingPath)): \(ctx.debugDescription)"
      case .valueNotFound(let type, let ctx):
        return "valueNotFound(\(type)) at \(pathString(ctx.codingPath)): \(ctx.debugDescription)"
      case .dataCorrupted(let ctx):
        return "dataCorrupted at \(pathString(ctx.codingPath)): \(ctx.debugDescription)"
      @unknown default:
        return decodingError.localizedDescription
      }
    }
    return error.localizedDescription
  }

  private func recordDecodeError(context: String, payloadSnippet: String, error: Error) {
    #if DEBUG
    var message = "[DengCore] \(context) decode failed: \(describeDecodeError(error))"
    if includeDecodePayloads {
      let singleLine = payloadSnippet.replacingOccurrences(of: "\n", with: " ")
      let snippet = singleLine.count > 240 ? String(singleLine.prefix(240)) + "..." : singleLine
      message += " | snippet: \(snippet)"
    }
    lastDecodeError = message
    fputs("\(message)\n", stderr)
    #endif
  }

  private func recordDecodeError(context: String, payloadValue: JSONValue, error: Error) {
    #if DEBUG
    guard includeDecodePayloads else {
      recordDecodeError(context: context, payloadSnippet: "", error: error)
      return
    }
    let snippet: String
    if let data = try? encoder.encode(payloadValue), let text = String(data: data, encoding: .utf8) {
      snippet = text
    } else {
      snippet = String(describing: payloadValue)
    }
    recordDecodeError(context: context, payloadSnippet: snippet, error: error)
    #endif
  }

  // A synchronous, read-only request over the existing six-symbol ABI.
  // No debug server, operation queue drain or step application during rendering.
  func readRows(_ key: String, offset: Int, limit: Int, generation: Int) -> Data? {
    guard (0...Int(Int32.max)).contains(offset), (1...100).contains(limit),
          (1...Int(Int32.max)).contains(generation),
          let request = try? JSONSerialization.data(withJSONObject: [
            "cmd": "slice_page", "key": key, "offset": offset,
            "limit": limit, "generation": generation,
          ]), let ptr = makeMoonbitString(String(decoding: request, as: UTF8.self)) else { return nil }
    defer { moonbit_decref(ptr) }
    #if targetEnvironment(simulator)
    if ProcessInfo.processInfo.arguments.contains("--trace-rows") {
      NSLog("DengRows offset=%ld limit=%ld generation=%ld", offset, limit, generation)
    }
    #endif
    if isOffMainThread, let queue = coreQueue {
      return queue.sync {
        Data(takeMoonbitString(deng_debug(ptr)).utf8)
      }
    }
    return Data(takeMoonbitString(deng_debug(ptr)).utf8)
  }

  func handleDebugCommand(_ line: String) -> String {
    drainQueue()
    guard let ptr = makeMoonbitString(line) else {
      return "{\"ok\":false,\"error\":\"string allocation failed\"}"
    }
    let response = takeMoonbitString(deng_debug(ptr))
    moonbit_decref(ptr)
    applyStepJSON(response, debug: true)
    return response
  }

  private enum StepSource { case bridge, debug, external }

  func applyBridgeStepJSON(_ raw: String) {
    receive(raw, from: .bridge)
  }

  func applyStepJSON(_ raw: String, debug: Bool = false) {
    receive(raw, from: debug ? .debug : .external)
  }

  private func receive(_ raw: String, from source: StepSource) {
    do {
      try applyStep(Data(raw.utf8), from: source)
    } catch {
      recordDecodeError(context: source == .debug ? "debug_response" : "step", payloadSnippet: raw, error: error)
    }
  }

  func decodeSlice<S: Decodable>(_ key: String, as type: S.Type) -> S? {
    guard let value = publishingSlices?[key] ?? slices[key], value != .null else { return nil }
    return decodeSliceValue(value, key: key, as: type)
  }

  private func decodeSliceValue<S: Decodable>(_ value: JSONValue, key: String, as type: S.Type) -> S? {
    do {
      let data = try encoder.encode(value)
      return try decoder.decode(S.self, from: data)
    } catch {
      recordDecodeError(context: "slice '\(key)' as \(S.self)", payloadValue: value, error: error)
      return nil
    }
  }

  public func slice<S: Decodable & Equatable & Sendable>(
    _ key: String,
    initial: S
  ) -> SliceBox<S> {
    let box = SliceBox(initial: initial)
    // A synchronous @Published listener can subscribe between preparing
    // updates and assigning this key. It missed the prepared observer list.
    if let value = publishingSlices?[key] ?? slices[key], value != .null,
       let current = decodeSliceValue(value, key: key, as: S.self) {
      box.update(current)
    }
    sliceObservers[key, default: []].append(SliceObserver(
      owner: box,
      prepare: { [weak box, weak self] slices, name, value in
        if value == .null {
          return { [weak box] in box?.update(initial) }
        }
        do {
          let decoded = try slices.decode(S.self, forKey: name)
          return { [weak box] in box?.update(decoded) }
        } catch {
          return { [weak box, weak self] in
            guard box != nil else { return }
            self?.recordDecodeError(
              context: "slice observer '\(key)' as \(S.self)",
              payloadValue: value,
              error: error
            )
          }
        }
      },
      decodeData: { [weak box, weak self] data, value in
        if value == .null {
          return { [weak box] in box?.update(initial) }
        }
        do {
          let decoded = try JSONDecoder().decode(S.self, from: data)
          return { [weak box] in box?.update(decoded) }
        } catch {
          return { [weak box, weak self] in
            guard box != nil else { return }
            self?.recordDecodeError(
              context: "slice observer '\(key)' as \(S.self)",
              payloadValue: value,
              error: error
            )
          }
        }
      },
      applyMerged: { [weak box, weak self] merged in
        guard let box else { return }
        if merged == .null {
          box.update(initial)
        } else if let decoded = self?.decodeSliceValue(merged, key: key, as: S.self) {
          box.update(decoded)
        }
      }
    ))
    return box
  }

  private func applyStep(_ data: Data, from source: StepSource) throws {
    let prepared = try decoder.decode(
      PreparedStep<VM>.self, from: data,
      configuration: .init(observers: sliceObservers, screenObservers: screenObservers,
                           debug: source == .debug,
                           bridgeData: source == .bridge ? data : nil)
    )
    guard let step = prepared.step else { return }
    let previous = publishingSlices
    // A subscriber created by a synchronous publisher needs a full value,
    // including when the incoming step contains only a patch.
    var snapshot = prepared.snapshot
    if let raw = prepared.snapshot {
      for (key, value) in raw {
        if let patch = extractValuesPatch(value), let base = slices[key] {
          snapshot?[key] = Self.applyingValuesPatchJSON(patch, to: base)
        }
      }
    }
    publishingSlices = snapshot
    defer { publishingSlices = previous }
    rev = step.rev
    pendingEffects = step.pendingEffects
    activeSubscriptions = step.activeSubscriptions ?? activeSubscriptions
    lastChangedSlices = step.changedSlices ?? []
    if let cancelled = step.cancelledEffects {
      for effectId in cancelled {
        effectTasks[effectId]?.cancel()
        effectTasks.removeValue(forKey: effectId)
      }
    }
    if let stepSlices = prepared.snapshot {
      for (key, value) in stepSlices {
        let patchValues = extractValuesPatch(value)
        if value == .null {
          slices.removeValue(forKey: key)
        } else {
          slices[key] = snapshot?[key]
        }
        if patchValues != nil, let merged = slices[key] {
          if let observers = sliceObservers[key] {
            for entry in observers where entry.owner != nil {
              entry.applyMerged(merged)
            }
          }
        } else if let updates = prepared.updates[key] {
          for publish in updates { publish() }
        }
        sliceObservers[key]?.removeAll { $0.owner == nil }
        if sliceObservers[key]?.isEmpty == true { sliceObservers[key] = nil }
        if let boxes = screenObservers[key] {
          let decodedUpdates = prepared.screenUpdates[key]
          for (idx, entry) in boxes.enumerated() where entry.owner != nil {
            if patchValues == nil, value != .null,
               let decodedUpdates, idx < decodedUpdates.count,
               let publish = decodedUpdates[idx] {
              publish()
            } else {
              entry.apply(value)
            }
          }
          screenObservers[key]?.removeAll { $0.owner == nil }
          if screenObservers[key]?.isEmpty == true { screenObservers[key] = nil }
        }
      }
    }
    if let vm = step.viewModel, step.changed || rev <= 1 {
      viewModel = vm
    }
    if let ops = step.subOps, !ops.isEmpty {
      subscriptionRuntime.apply(ops) { [weak self] subId, payload in
        Task { @MainActor [weak self] in
          self?.resolve(effectId: subId, result: payload)
        }
      }
    }
    for effect in step.effects {
      scheduleEffect(effect)
    }
  }

  /// Apply a zero-JSON `DGW2` binary `StepReply` (or `ErrorReply`) frame:
  /// decodes directly into `DengUiScreen` and `DengBinaryValuesPatch` without
  /// touching `JSONDecoder` or `JSONValue`.
  func applyBinaryStep(_ data: Data) {
    let frame: DengDgw2StepFrame
    do {
      frame = try DengBinaryWire.decodeStep(data)
    } catch {
      recordDecodeError(context: "dgw2_step", payloadSnippet: "DGW2(\(data.count) bytes)", error: error)
      return
    }
    applyDecodedBinaryStep(frame)
  }

  /// Commits a pre-decoded `DengDgw2StepFrame` on `@MainActor`.
  func applyDecodedBinaryStep(_ frame: DengDgw2StepFrame) {
    guard frame.ok else {
      let msg = frame.error ?? "unknown DGW2 error"
      recordDecodeError(
        context: "dgw2_step",
        payloadSnippet: msg,
        error: NSError(domain: "DengBinaryWire", code: 2, userInfo: [NSLocalizedDescriptionKey: msg])
      )
      return
    }
    rev = frame.rev
    pendingEffects = frame.pendingEffects
    activeSubscriptions = frame.activeSubscriptions
    lastChangedSlices = frame.changedSlices
    for effectId in frame.cancelledEffects {
      effectTasks[effectId]?.cancel()
      effectTasks.removeValue(forKey: effectId)
    }
    for entry in frame.slices {
      switch entry {
      case .screen(let key, let decodedScreen):
        lastBinaryScreens[key] = decodedScreen
        if let boxes = screenObservers[key] {
          for observer in boxes where observer.owner != nil {
            if let fn = observer.applyDecodedScreen {
              fn(decodedScreen)
            }
          }
          screenObservers[key]?.removeAll { $0.owner == nil }
          if screenObservers[key]?.isEmpty == true { screenObservers[key] = nil }
        }
      case .patch(let key, let binPatch):
        if let prev = lastBinaryScreens[key] {
          lastBinaryScreens[key] = prev.applyingBinaryPatch(binPatch)
        }
        if let boxes = screenObservers[key] {
          for observer in boxes where observer.owner != nil {
            if let fn = observer.applyBinaryPatch {
              fn(binPatch)
            }
          }
          screenObservers[key]?.removeAll { $0.owner == nil }
          if screenObservers[key]?.isEmpty == true { screenObservers[key] = nil }
        }
      case .value(let key, let val):
        if val == .null {
          slices.removeValue(forKey: key)
          lastBinaryScreens.removeValue(forKey: key)
        } else {
          slices[key] = val
        }
        if let observers = sliceObservers[key] {
          for obs in observers where obs.owner != nil {
            obs.applyMerged(val)
          }
          sliceObservers[key]?.removeAll { $0.owner == nil }
          if sliceObservers[key]?.isEmpty == true { sliceObservers[key] = nil }
        }
        if let boxes = screenObservers[key] {
          for obs in boxes where obs.owner != nil {
            obs.apply(val)
          }
        }
      }
    }
    if let vmVal = frame.viewModel, frame.changed || rev <= 1 {
      if let cast = vmVal as? VM {
        viewModel = cast
      } else if let encoded = try? encoder.encode(vmVal),
                let decoded = try? decoder.decode(VM.self, from: encoded) {
        viewModel = decoded
      }
    }
    if !frame.subOps.isEmpty {
      let ops = frame.subOps.compactMap { DengUiScreen.decodeValue(SubOpModel.self, from: $0) }
      if !ops.isEmpty {
        subscriptionRuntime.apply(ops) { [weak self] subId, payload in
          Task { @MainActor [weak self] in
            self?.resolve(effectId: subId, result: payload)
          }
        }
      }
    }
    for effVal in frame.effects {
      if let eff = DengUiScreen.decodeValue(EffectRequestModel.self, from: effVal) {
        scheduleEffect(eff)
      }
    }
  }

  /// Decode a `DGW2` `RowPageReply` (or `ErrorReply`) frame.
  func decodeBinaryRowPage(_ data: Data) -> DengBinaryRowPage? {
    try? DengBinaryWire.decodeRowPage(data)
  }

  private func scheduleEffect(_ effect: EffectRequestModel) {
    let runtime = effectRuntime
    let task = Task { [weak self] in
      let result = await runtime.run(effect)
      guard let self else { return }
      self.effectTasks.removeValue(forKey: effect.id)
      guard !Task.isCancelled else { return }
      if effect.expectsResult {
        self.resolve(effectId: effect.id, result: result)
      }
    }
    effectTasks[effect.id] = task
  }
}
