import Foundation
import XCTest
@testable import DenguiApple

final class DengGestureTests: XCTestCase {
  func testInteractiveContainers() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/__snapshot__/containers.json")
    let data = try Data(contentsOf: url)
    let screen = try JSONDecoder().decode(DengUiScreen.self, from: data)
    let section = screen.sections[0]
    let tree = try XCTUnwrap(section.composition)
    XCTAssertTrue(tree.valid(for: section.items))
    let pager = try XCTUnwrap(tree.pager)
    XCTAssertEqual(pager.selected, 0)
    XCTAssertEqual(pager.actions[1].eventJson, .object(["event": .number(1)]))
    let feed = tree.children[0]
    XCTAssertEqual(feed.refresh?.action.eventJson, .object(["event": .string("reload")]))
    let card = feed.children[0].children[0]
    XCTAssertEqual(card.gesture?.id, "card")
    XCTAssertEqual(card.children.last?.kind, "item")
    let broken = String(decoding: data, as: UTF8.self)
      .replacingOccurrences(of: #""selected":0"#, with: #""selected":2"#)
    let bad = try? JSONDecoder().decode(DengUiScreen.self, from: Data(broken.utf8))
    XCTAssertNotEqual(bad?.sections[0].composition?.valid(for: section.items), true)
  }

  func testGestureContract() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/__snapshot__/gestures.json")
    let screen = try JSONDecoder().decode(DengUiScreen.self, from: Data(contentsOf: url))
    let section = screen.sections[0]
    let node = try XCTUnwrap(section.composition)
    XCTAssertTrue(node.valid(for: section.items))
    let spec = try XCTUnwrap(node.gesture)
    XCTAssertTrue(spec.accepts(CGPoint(x: -12, y: 4)))
    XCTAssertFalse(spec.accepts(CGPoint(x: 1, y: 10)))
    let drag = try XCTUnwrap(spec.action("Drag", "Changed", delta: CGPoint(x: 3, y: 5)))
    XCTAssertEqual(drag.eventJson, .object(["gesture": .object([
      "id": .string("card"), "kind": .string("Drag"), "phase": .string("Changed"),
      "dx": .number(3), "dy": .number(5), "scale": .number(1), "rotation": .number(0)
    ])]))
    let endOnly = DengGestureSpec(id: "card", kinds: ["Rotate"], axis: "both", live: false, preview: false)
    XCTAssertNil(endOnly.action("Rotate", "Changed"))
    XCTAssertNil(endOnly.action("Tap"))
    XCTAssertNotNil(endOnly.action("Rotate", rotation: 1))
    XCTAssertFalse(DengGestureSpec(id: "card", kinds: ["Tap", "Tap"], axis: "both", live: true, preview: false).valid)
  }

  func testDeclarativeBindingsAndSpringSnapConformance() throws {
    struct Vec: Decodable { let x: Double; let y: Double }
    struct ExpectedTransform: Decodable {
      let offsetX: Double
      let offsetY: Double
      let scale: Double
      let rotation: Double
      let opacity: Double
    }
    struct BindingCase: Decodable {
      let name: String
      let spec: DengGestureSpec
      let delta: Vec
      let scale: Double
      let rotation: Double
      let expected: ExpectedTransform
    }
    struct ExpectedSnap: Decodable {
      let committed: Bool
      let direction: Double
      let targetOffset: Double
    }
    struct SnapCase: Decodable {
      let name: String
      let axis: String
      let snap: DengSpringSnap
      let delta: Vec
      let velocity: Vec
      let expected: ExpectedSnap
    }
    struct Fixture: Decodable {
      let binding_cases: [BindingCase]
      let snap_cases: [SnapCase]
    }
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../testing/conformance/gesture_bindings_v1.json")
    let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))

    for c in fixture.binding_cases {
      XCTAssertTrue(c.spec.valid, c.name)
      let t = c.spec.evaluateBindings(
        delta: CGPoint(x: c.delta.x, y: c.delta.y),
        scale: CGFloat(c.scale),
        rotation: CGFloat(c.rotation)
      )
      XCTAssertEqual(Double(t.offsetX), c.expected.offsetX, accuracy: 1e-6, c.name)
      XCTAssertEqual(Double(t.offsetY), c.expected.offsetY, accuracy: 1e-6, c.name)
      XCTAssertEqual(Double(t.scale), c.expected.scale, accuracy: 1e-6, c.name)
      XCTAssertEqual(Double(t.rotation), c.expected.rotation, accuracy: 1e-6, c.name)
      XCTAssertEqual(t.opacity, c.expected.opacity, accuracy: 1e-6, c.name)
    }

    for c in fixture.snap_cases {
      let spec = DengGestureSpec(id: "card", kinds: ["Drag", "Swipe"], axis: c.axis, live: false, preview: false, snap: c.snap)
      XCTAssertTrue(spec.valid, c.name)
      let decision = try XCTUnwrap(spec.evaluateSnap(
        delta: CGPoint(x: c.delta.x, y: c.delta.y),
        velocity: CGPoint(x: c.velocity.x, y: c.velocity.y)
      ), c.name)
      XCTAssertEqual(decision.committed, c.expected.committed, c.name)
      XCTAssertEqual(decision.direction, c.expected.direction, accuracy: 1e-6, c.name)
      XCTAssertEqual(decision.targetOffset, c.expected.targetOffset, accuracy: 1e-6, c.name)
    }
  }
}
