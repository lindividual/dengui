import Foundation
import XCTest
@testable import DenguiApple

final class InlineTests: XCTestCase {
  @MainActor
  func testThemeKeepsTheSemanticActions() throws {
    let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/__snapshot__/inline.json")
    let page = try JSONDecoder().decode(DengInlinePage.self, from: Data(contentsOf: source))
    XCTAssertEqual(page.names.wrap, ["actions"])
    XCTAssertEqual(page.names.sections["body"], "card")
    var gate = DengActionGate()
    var events: [JSONValue] = []
    let controls = page.screen.sections.flatMap(\.items).compactMap { row in
      DengInlineControl(row, page: page, resolve: { text, _ in text }) { action in
        if let value = gate.request(action)?.eventJson { events.append(value) }
      }
    }
    XCTAssertEqual(controls.map(\.id), ["heading", "name", "save", "clear"])
    XCTAssertEqual(controls.first?.variant, "lead")
    XCTAssertEqual(controls.first?.title, "New idea")
    guard case let .field(_, edit) = controls[1].kind,
          case let .button(_, save) = controls[2].kind,
          case let .button(role, clear) = controls[3].kind else {
      return XCTFail("Missing controls")
    }
    save()
    XCTAssertTrue(events.isEmpty)
    XCTAssertTrue(controls[2].disabled)
    edit("A\nB")
    XCTAssertEqual(events, [.object(["$dengui_text": .object(["id": .string("name"), "value": .string("AB")])])])
    XCTAssertEqual(role, "destructive")
    clear()
    XCTAssertEqual(events.count, 1)
    XCTAssertNotNil(gate.pending)
    gate.cancel()
    XCTAssertNil(gate.accept())
    clear()
    XCTAssertEqual(gate.accept()?.eventJson?["op"]?.stringValue, "clear")
    XCTAssertNil(gate.accept())
  }
}
