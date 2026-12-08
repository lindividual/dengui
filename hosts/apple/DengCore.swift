import Foundation
import SwiftUI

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
  let viewModel: VM
  let effects: [EffectRequestModel]
  let pendingEffects: Int32
  let subOps: [SubOpModel]?
  let activeSubscriptions: Int32?
  let changedSlices: [String]?

  enum CodingKeys: String, CodingKey {
    case rev
    case changed
    case viewModel = "view_model"
    case effects
    case pendingEffects = "pending_effects"
    case subOps = "sub_ops"
    case activeSubscriptions = "active_subscriptions"
    case changedSlices = "changed_slices"
  }
}

private struct DebugStepEnvelope<VM: Decodable>: Decodable {
  let step: StepEnvelope<VM>?
}

@MainActor
final class DengCore<VM: Decodable & Sendable>: ObservableObject {
  @Published private(set) var viewModel: VM
  @Published private(set) var rev: Int32 = 0
  @Published private(set) var pendingEffects: Int32 = 0
  @Published private(set) var activeSubscriptions: Int32 = 0
  @Published private(set) var lastChangedSlices: [String] = []

  let effectRuntime: EffectRuntime
  let subscriptionRuntime: SubscriptionRuntime
  private var started = false
  private let decoder = JSONDecoder()
  private let encoder = JSONEncoder()

  init(
    initial: VM,
    effectRuntime: EffectRuntime = EffectRuntime(),
    subscriptionRuntime: SubscriptionRuntime = SubscriptionRuntime()
  ) {
    self.viewModel = initial
    self.effectRuntime = effectRuntime
    self.subscriptionRuntime = subscriptionRuntime
    self.effectRuntime.subscriptionRuntime = subscriptionRuntime
  }

  func start() {
    guard !started else { return }
    started = true
    moonbit_init()
    deng_setup()
    let raw = takeMoonbitString(deng_snapshot())
    applyStepJSON(raw)
  }

  func dispatch<E: Encodable>(_ event: E) {
    guard let data = try? encoder.encode(event),
          let json = String(data: data, encoding: .utf8) else { return }
    dispatchJSON(json)
  }

  func dispatchJSON(_ json: String) {
    guard let ptr = makeMoonbitString(json) else { return }
    let raw = takeMoonbitString(deng_dispatch(ptr))
    moonbit_decref(ptr)
    applyStepJSON(raw)
  }

  func setEnvironment(_ env: [String: JSONValue]) {
    guard let data = try? encoder.encode(env),
          let json = String(data: data, encoding: .utf8),
          let ptr = makeMoonbitString(json) else { return }
    let raw = takeMoonbitString(deng_set_env(ptr))
    moonbit_decref(ptr)
    applyStepJSON(raw)
  }

  func resolve(effectId: Int32, result: JSONValue) {
    let resultJSON: String
    if let data = try? encoder.encode(result),
       let text = String(data: data, encoding: .utf8) {
      resultJSON = text
    } else {
      resultJSON = "null"
    }
    guard let ptr = makeMoonbitString(resultJSON) else { return }
    let raw = takeMoonbitString(deng_resolve(effectId, ptr))
    moonbit_decref(ptr)
    applyStepJSON(raw)
  }

  func handleDebugCommand(_ line: String) -> String {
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

  private func applyStep(_ step: StepEnvelope<VM>) {
    rev = step.rev
    pendingEffects = step.pendingEffects
    activeSubscriptions = step.activeSubscriptions ?? activeSubscriptions
    lastChangedSlices = step.changedSlices ?? []
    if step.changed || rev <= 1 {
      viewModel = step.viewModel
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
    Task { [weak self] in
      let result = await runtime.run(effect)
      guard let self else { return }
      if effect.expectsResult {
        self.resolve(effectId: effect.id, result: result)
      }
    }
  }
}
