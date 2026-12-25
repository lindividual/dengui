import Foundation
import XCTest
@testable import DenguiApple

final class WireV3ConformanceTests: XCTestCase {
  private struct Fixture: Decodable {
    struct MountAndUpdate: Decodable {
      let initial: DengV3WireMessage
      let update: DengV3WireMessage
      let move: DengV3WireMessage
      let remove: DengV3WireMessage
    }

    struct InvalidCase: Decodable {
      let reason: String
      let message: DengV3WireMessage
    }

    struct SpringSample: Decodable {
      let t: Double
      let expected: Double
    }

    struct AnalyticSpring: Decodable {
      let stiffness: Double
      let damping: Double
      let mass: Double
      let from: Double
      let to: Double
      let samples: [SpringSample]
    }

    let version: Int
    let mount_and_update: MountAndUpdate
    let atomic_preflight_invalid: [InvalidCase]
    let reset_recovery: DengV3WireMessage
    let analytic_spring: AnalyticSpring
  }

  private func loadFixture() throws -> Fixture {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .appendingPathComponent("../../../../testing/conformance/wire_v3.json")
    let data = try Data(contentsOf: url)
    return try JSONDecoder().decode(Fixture.self, from: data)
  }

  @MainActor
  func testWireV3ConformanceAndAtomicPreflight() throws {
    let fixture = try loadFixture()
    XCTAssertEqual(fixture.version, DengWireV3Protocol.version)

    let store = DengPrimitiveTreeStore()
    try store.apply(fixture.mount_and_update.initial)
    XCTAssertEqual(store.rev, 1)
    XCTAssertEqual(store.nodeCount, 3)
    XCTAssertEqual(store.node(2)?.spec, .text("Count: 0"))

    try store.apply(fixture.mount_and_update.update)
    XCTAssertEqual(store.rev, 2)
    XCTAssertEqual(store.node(2)?.spec, .text("Count: 1"))

    try store.apply(fixture.mount_and_update.move)
    XCTAssertEqual(store.children(of: 1), [3, 2])

    try store.apply(fixture.mount_and_update.remove)
    XCTAssertEqual(store.children(of: 1), [2])
    XCTAssertNil(store.node(3))

    for bad in fixture.atomic_preflight_invalid {
      XCTAssertThrowsError(try store.apply(bad.message), "Expected rejection for \(bad.reason)")
      XCTAssertEqual(store.rev, 4, "Rev mutated after \(bad.reason)")
      XCTAssertEqual(store.node(2)?.spec, .text("Count: 1"), "State mutated after \(bad.reason)")
    }

    try store.apply(fixture.reset_recovery)
    XCTAssertEqual(store.rev, 5)
    XCTAssertEqual(store.nodeCount, 2)
    XCTAssertEqual(store.node(2)?.spec, .text("Recovered"))
  }

  func testAnalyticSpringConformance() throws {
    let fixture = try loadFixture()
    let sp = fixture.analytic_spring
    let cfg = DengV3SpringConfig(stiffness: sp.stiffness, damping: sp.damping, mass: sp.mass)
    for s in sp.samples {
      let actual = cfg.evaluate(from: sp.from, to: sp.to, elapsedSec: s.t)
      XCTAssertEqual(actual, s.expected, accuracy: 1e-6, "Spring mismatch at t=\(s.t)")
    }
  }

  @MainActor
  func testV3BridgeHostRoundtrip() throws {
    var receivedEvents: [String] = []
    var nextRev = 1
    let host = DengV3BridgeHost(
      snapshot: {
        let rev = nextRev
        nextRev += 1
        return """
        {"version":3,"rev":\(rev),"ops":[{"op":"mount","id":1,"parent":0,"index":0,"spec":{"kind":"text","text":"Play"}}]}
        """
      },
      dispatch: { json in
        receivedEvents.append(json)
        if json.contains("bad_action") {
          return #"{"error":"unknown action"}"#
        }
        let rev = nextRev
        nextRev += 1
        return """
        {"version":3,"rev":\(rev),"ops":[{"op":"update_props","id":1,"spec":{"kind":"text","text":"Pause"}}]}
        """
      },
      setEnv: { _ in
        let rev = nextRev
        nextRev += 1
        return """
        {"version":3,"rev":\(rev),"ops":[{"op":"update_props","id":1,"spec":{"kind":"text","text":"Compact"}}]}
        """
      },
      reset: {
        let rev = nextRev
        nextRev += 1
        return """
        {"version":3,"rev":\(rev),"ops":[{"op":"reset","root":{"spec":{"kind":"text","text":"Recovered"}}}]}
        """
      }
    )

    try host.start()
    XCTAssertEqual(host.store.rev, 1)
    XCTAssertEqual(host.store.node(1)?.spec, .text("Play"))

    try host.sendAction("toggle_play", nodeId: 1)
    XCTAssertEqual(host.store.rev, 2)
    XCTAssertEqual(host.store.node(1)?.spec, .text("Pause"))
    XCTAssertTrue(receivedEvents.last?.contains("dengui.action") == true)
    XCTAssertTrue(receivedEvents.last?.contains("\"node\":1") == true)
    XCTAssertFalse(receivedEvents.last?.contains("node_id") == true)

    try host.sendInput("search_query", nodeId: 1, value: "Velvet")
    XCTAssertEqual(host.store.rev, 3)
    XCTAssertTrue(receivedEvents.last?.contains("dengui.input") == true)
    XCTAssertTrue(receivedEvents.last?.contains("\"node\":1") == true)
    XCTAssertFalse(receivedEvents.last?.contains("node_id") == true)

    XCTAssertThrowsError(try host.sendAction("bad_action", nodeId: 1))
    XCTAssertEqual(host.lastError, "unknown action")
    XCTAssertEqual(host.store.rev, 3)

    try host.setEnv(viewportWidth: 375, viewportHeight: 812, horizontalSizeClass: "compact")
    XCTAssertEqual(host.store.node(1)?.spec, .text("Compact"))
    XCTAssertNil(host.lastError)

    try host.reset()
    XCTAssertEqual(host.store.node(1)?.spec, .text("Recovered"))
  }

  @MainActor
  func testV3BridgeHostOffMainThreadGapRequestsReset() async throws {
    let host = DengV3BridgeHost(
      snapshot: {
        """
        {"version":3,"rev":1,"ops":[{"op":"mount","id":1,"parent":0,"index":0,"spec":{"kind":"text","text":"Start"}}]}
        """
      },
      dispatch: { _ in
        // Simulates a coalesced revision gap: the store is still at rev 1.
        """
        {"version":3,"rev":3,"ops":[{"op":"update_props","id":1,"spec":{"kind":"text","text":"Skipped"}}]}
        """
      },
      reset: {
        """
        {"version":3,"rev":4,"ops":[{"op":"reset","root":{"spec":{"kind":"text","text":"Healed"}}}]}
        """
      },
      offMainThread: true
    )
    try host.start()
    try await waitUntil { host.store.rev == 1 }
    XCTAssertEqual(host.store.node(1)?.spec, .text("Start"))

    try host.sendAction("skip_ahead", nodeId: 1)
    try await waitUntil { host.store.rev == 4 }
    XCTAssertEqual(host.store.node(1)?.spec, .text("Healed"))
    XCTAssertNil(host.lastError)
  }

  @MainActor
  func testV3BridgeHostOffMainThreadQueuesConsecutiveFramesWithoutReset() async throws {
    var resetCalled = false
    var nextRev = 1
    let host = DengV3BridgeHost(
      snapshot: {
        let rev = nextRev
        nextRev += 1
        return """
        {"version":3,"rev":\(rev),"ops":[{"op":"mount","id":1,"parent":0,"index":0,"spec":{"kind":"text","text":"R1"}}]}
        """
      },
      dispatch: { json in
        let rev = nextRev
        nextRev += 1
        let label = json.contains("step2") ? "R2" : "R3"
        return """
        {"version":3,"rev":\(rev),"ops":[{"op":"update_props","id":1,"spec":{"kind":"text","text":"\(label)"}}]}
        """
      },
      reset: {
        resetCalled = true
        return """
        {"version":3,"rev":99,"ops":[{"op":"reset","root":{"spec":{"kind":"text","text":"Reset"}}}]}
        """
      },
      offMainThread: true
    )
    try host.start()
    try await waitUntil { host.store.rev == 1 }
    try host.sendAction("step2", nodeId: 1)
    try host.sendAction("step3", nodeId: 1)
    try await waitUntil { host.store.rev == 3 }
    XCTAssertEqual(host.store.node(1)?.spec, .text("R3"))
    XCTAssertFalse(resetCalled)
    XCTAssertNil(host.lastError)
  }

  @MainActor
  func testSinglePassSlicesHoverRotateDrawerAndHeroDetection() throws {
    let store = DengPrimitiveTreeStore()
    let rev1 = Data("""
    {
      "version": 3,
      "rev": 1,
      "ops": [
        {
          "op": "mount",
          "id": 1,
          "parent": 0,
          "index": 0,
          "spec": { "kind": "column" },
          "modifiers": [
            { "kind": "hover_style", "scale": 1.05, "rotate": -2.5 },
            { "kind": "matched_id", "id": "album:1" }
          ]
        },
        {
          "op": "mount",
          "id": 2,
          "parent": 0,
          "index": 1,
          "spec": { "kind": "modal", "open": true, "on_dismiss": "close" },
          "modifiers": [
            { "kind": "presentation", "style": "drawer" }
          ]
        }
      ],
      "slices": { "hero": { "preset": "aurora", "taps": 2 } }
    }
    """.utf8)
    try store.applyJSON(rev1)
    XCTAssertEqual(store.rev, 1)
    XCTAssertEqual(store.sliceDictionary("hero")?["preset"] as? String, "aurora")
    XCTAssertEqual(store.node(1)?.modifiers.first, .hoverStyle(background: nil, scale: 1.05, opacity: nil, rotate: -2.5))
    XCTAssertEqual(store.node(2)?.modifiers.first, .presentation(style: .drawer, anchorId: nil))
    XCTAssertTrue(store.lastHeroTransitionIds.isEmpty)

    let rev2 = Data("""
    {
      "version": 3,
      "rev": 2,
      "ops": [
        { "op": "remove", "id": 1 },
        {
          "op": "mount",
          "id": 3,
          "parent": 0,
          "index": 0,
          "spec": { "kind": "column" },
          "modifiers": [{ "kind": "matched_id", "id": "album:1" }]
        }
      ]
    }
    """.utf8)
    try store.applyJSON(rev2)
    XCTAssertEqual(store.lastHeroTransitionIds, ["album:1"])
  }

  @MainActor
  func testVirtualListDecodingAndChildMounting() throws {
    let store = DengPrimitiveTreeStore()
    let data = Data("""
    {
      "version": 3,
      "rev": 1,
      "ops": [
        {
          "op": "mount",
          "id": 1,
          "parent": 0,
          "index": 0,
          "spec": { "kind": "virtual_list", "horizontal": false, "item_extent": 52.0, "overscan": 3 }
        },
        {
          "op": "mount",
          "id": 2,
          "parent": 1,
          "index": 0,
          "spec": { "kind": "text", "text": "Row 0" }
        }
      ]
    }
    """.utf8)
    try store.applyJSON(data)
    XCTAssertEqual(store.node(1)?.spec, .virtualList(horizontal: false, itemExtent: 52.0, overscan: 3))
    XCTAssertEqual(store.children(of: 1), [2])
  }

  @MainActor
  func testEffectsSubscriptionsCancellationFullEnvAndInputOnSubmit() async throws {
    let runtime = EffectRuntime()
    runtime.register(kind: "custom.echo") { payload in
      let msg = payload["msg"]?.stringValue ?? ""
      return .object(["echo": .string(msg)])
    }
    let subs = SubscriptionRuntime()
    var lastEnvJSON = ""
    var receivedResolutions: [(Int32, String)] = []
    var rev = 1

    let host = DengV3BridgeHost(
      snapshot: {
        let r = rev; rev += 1
        return """
        {
          "version": 3,
          "rev": \(r),
          "ops": [
            {
              "op": "mount",
              "id": 1,
              "parent": 0,
              "index": 0,
              "spec": { "kind": "input", "value": "", "placeholder": "Search", "action": "q", "input_kind": "search", "disabled": false, "on_submit": "do_search" }
            }
          ],
          "effects": [
            { "id": 10, "kind": "custom.echo", "payload": { "msg": "hi" }, "expects_result": true },
            { "id": 11, "kind": "timer.after", "payload": { "ms": 5000 }, "expects_result": true }
          ],
          "sub_ops": [
            { "op": "start", "id": 7, "key": "tick", "kind": "interval", "payload": { "ms": 20 } }
          ]
        }
        """
      },
      dispatch: { json in
        let r = rev; rev += 1
        if json.contains("cancel_slow") {
          return """
          {"version":3,"rev":\(r),"ops":[],"cancelled_effects":[11],"sub_ops":[{"op":"stop","id":7,"key":"tick"}]}
          """
        }
        return "{\"version\":3,\"rev\":\(r),\"ops\":[]}"
      },
      resolve: { id, json in
        receivedResolutions.append((id, json))
        let r = rev; rev += 1
        if id == 10 {
          return """
          {"version":3,"rev":\(r),"ops":[{"op":"mount","id":2,"parent":0,"index":1,"spec":{"kind":"text","text":"Echoed"}}]}
          """
        }
        return "{\"version\":3,\"rev\":\(r),\"ops\":[]}"
      },
      setEnv: { json in
        lastEnvJSON = json
        let r = rev; rev += 1
        return "{\"version\":3,\"rev\":\(r),\"ops\":[]}"
      },
      effectRuntime: runtime,
      subscriptionRuntime: subs
    )

    try host.start()
    XCTAssertEqual(
      host.store.node(1)?.spec,
      .input(value: "", placeholder: "Search", action: "q", inputKind: .search, disabled: false, onSubmit: "do_search")
    )

    try host.setEnv(
      viewportWidth: 390,
      viewportHeight: 844,
      horizontalSizeClass: "compact",
      colorScheme: "dark",
      reduceMotion: true,
      locale: "zh_CN"
    )
    XCTAssertTrue(lastEnvJSON.contains("\"color_scheme\":\"dark\""))
    XCTAssertTrue(lastEnvJSON.contains("\"reduce_motion\":true"))
    XCTAssertTrue(lastEnvJSON.contains("\"locale\":\"zh_CN\""))

    try await waitUntil {
      host.store.node(2)?.spec == .text("Echoed") &&
      receivedResolutions.contains(where: { $0.0 == 7 })
    }
    try host.sendAction("cancel_slow", nodeId: 0)
    XCTAssertFalse(receivedResolutions.contains(where: { $0.0 == 11 }))
    host.stop()
  }

  @MainActor
  private func waitUntil(
    timeout: TimeInterval = 2.0,
    _ condition: @escaping @MainActor () -> Bool
  ) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
      if condition() { return }
      try await Task.sleep(nanoseconds: 5_000_000)
    }
    XCTFail("Timed out waiting for condition")
  }
}
