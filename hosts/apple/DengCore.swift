import Foundation
import SwiftUI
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

private struct StepEnvelope<VM: Decodable>: Decodable {
  let rev: Int32
  let changed: Bool
  let viewModel: VM?
  let effects: [EffectRequestModel]
  let pendingEffects: Int32
  let subOps: [SubOpModel]?
  let activeSubscriptions: Int32?
  let changedSlices: [String]?
  let slices: [String: JSONValue]?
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
    case slices
    case cancelledEffects = "cancelled_effects"
  }
}

private struct DebugStepEnvelope<VM: Decodable>: Decodable {
  let step: StepEnvelope<VM>?
}

@MainActor
final class SliceBox<S: Decodable & Equatable & Sendable>: ObservableObject {
  @Published private(set) var value: S

  init(initial: S) {
    self.value = initial
  }

  fileprivate func update(_ next: S) {
    if value != next {
      value = next
    }
  }
}

@MainActor
final class DengCore<VM: Decodable & Sendable>: ObservableObject {
  @Published private(set) var viewModel: VM
  @Published private(set) var rev: Int32 = 0
  @Published private(set) var pendingEffects: Int32 = 0
  @Published private(set) var activeSubscriptions: Int32 = 0
  @Published private(set) var lastChangedSlices: [String] = []
  @Published private(set) var slices: [String: JSONValue] = [:]

  let effectRuntime: EffectRuntime
  let subscriptionRuntime: SubscriptionRuntime
  private var started = false
  private var debugServerStarted = false
  private var opQueue: [() -> Void] = []
  private var isDraining = false
  private var effectTasks: [Int32: Task<Void, Never>] = [:]
  private var sliceObservers: [String: [(JSONValue) -> Bool]] = [:]
  private let decoder = JSONDecoder()
  private let encoder = JSONEncoder()

  init(
    initial: VM,
    effectRuntime: EffectRuntime? = nil,
    subscriptionRuntime: SubscriptionRuntime? = nil
  ) {
    let sharedSession = EffectRuntime.makeSharedSession()
    let subRuntime = subscriptionRuntime ?? SubscriptionRuntime(session: sharedSession)
    let effRuntime = effectRuntime ?? EffectRuntime(session: sharedSession)
    self.viewModel = initial
    self.effectRuntime = effRuntime
    self.subscriptionRuntime = subRuntime
    self.effectRuntime.subscriptionRuntime = subRuntime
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

  func start() {
    guard !started else { return }
    started = true
    moonbit_init()
    deng_setup()
    let raw = takeMoonbitString(deng_snapshot())
    applyStepJSON(raw)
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
    lifecycle: String = "active"
  ) {
    guard size.width > 0, size.height > 0 else { return }
    #if os(macOS)
    let osName = "macos"
    #else
    let osName = "ios"
    #endif
    let lang = Locale.current.language.languageCode?.identifier ?? Locale.current.identifier
    setEnvironment([
      "viewport_width": .number(Double(size.width)),
      "viewport_height": .number(Double(size.height)),
      "scale": .number(scale > 0 ? scale : 1.0),
      "lifecycle": .string(lifecycle),
      "os": .string(osName),
      "host": .string("swiftui"),
      "locale": .string(lang),
    ])
  }

  func dispatch<E: Encodable>(_ event: E) {
    guard let data = try? encoder.encode(event),
          let json = String(data: data, encoding: .utf8) else { return }
    dispatchJSON(json)
  }

  func dispatchJSON(_ json: String) {
    enqueueOp {
      guard let ptr = makeMoonbitString(json) else { return }
      let raw = takeMoonbitString(deng_dispatch(ptr))
      moonbit_decref(ptr)
      self.applyStepJSON(raw)
    }
  }

  func dispatchBatch<E: Encodable>(_ events: [E]) {
    guard let data = try? encoder.encode(events),
          let json = String(data: data, encoding: .utf8) else { return }
    dispatchJSON(json)
  }

  func setEnvironment(_ env: [String: JSONValue]) {
    guard let data = try? encoder.encode(env),
          let json = String(data: data, encoding: .utf8) else { return }
    enqueueOp {
      guard let ptr = makeMoonbitString(json) else { return }
      let raw = takeMoonbitString(deng_set_env(ptr))
      moonbit_decref(ptr)
      self.applyStepJSON(raw)
    }
  }

  func resolve(effectId: Int32, result: JSONValue) {
    let resultJSON: String
    if let data = try? encoder.encode(result),
       let text = String(data: data, encoding: .utf8) {
      resultJSON = text
    } else {
      resultJSON = "null"
    }
    enqueueOp {
      guard let ptr = makeMoonbitString(resultJSON) else { return }
      let raw = takeMoonbitString(deng_resolve(effectId, ptr))
      moonbit_decref(ptr)
      self.applyStepJSON(raw)
    }
  }

  func handleDebugCommand(_ line: String) -> String {
    drainQueue()
    guard let ptr = makeMoonbitString(line) else {
      return "{\"ok\":false,\"error\":\"string allocation failed\"}"
    }
    let response = takeMoonbitString(deng_debug(ptr))
    moonbit_decref(ptr)
    if let data = response.data(using: .utf8),
       let envelope = try? decoder.decode(DebugStepEnvelope<VM>.self, from: data),
       let step = envelope.step {
      applyStep(step)
    }
    return response
  }

  private func applyStepJSON(_ raw: String) {
    guard let data = raw.data(using: .utf8),
          let step = try? decoder.decode(StepEnvelope<VM>.self, from: data) else {
      return
    }
    applyStep(step)
  }

  func decodeSlice<S: Decodable>(_ key: String, as type: S.Type) -> S? {
    guard let value = slices[key],
          let data = try? encoder.encode(value) else { return nil }
    return try? decoder.decode(S.self, from: data)
  }

  func slice<S: Decodable & Equatable & Sendable>(
    _ key: String,
    initial: S
  ) -> SliceBox<S> {
    let box = SliceBox(initial: initial)
    if let current = decodeSlice(key, as: S.self) {
      box.update(current)
    }
    var observers = sliceObservers[key] ?? []
    observers.append { [weak box, weak self] value in
      guard let box, let self else { return false }
      guard let data = try? self.encoder.encode(value),
            let decoded = try? self.decoder.decode(S.self, from: data) else {
        return true
      }
      box.update(decoded)
      return true
    }
    sliceObservers[key] = observers
    return box
  }

  private func notifySliceObservers(key: String, value: JSONValue) {
    guard var observers = sliceObservers[key] else { return }
    observers = observers.filter { $0(value) }
    if observers.isEmpty {
      sliceObservers.removeValue(forKey: key)
    } else {
      sliceObservers[key] = observers
    }
  }

  private func applyStep(_ step: StepEnvelope<VM>) {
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
    if let stepSlices = step.slices {
      for (key, value) in stepSlices {
        if value == .null {
          slices.removeValue(forKey: key)
        } else {
          slices[key] = value
          notifySliceObservers(key: key, value: value)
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
