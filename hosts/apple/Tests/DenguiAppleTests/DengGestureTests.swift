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
}
