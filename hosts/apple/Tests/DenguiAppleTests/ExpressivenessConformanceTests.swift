import Foundation
import XCTest
@testable import DenguiApple

final class ExpressivenessConformanceTests: XCTestCase {
  private struct Fixture: Decodable {
    struct HostVarExprCase: Decodable {
      let name: String
      let expr: DengHostExpr
      let input: Double
      let expected: Double
    }
    struct NamedNode: Decodable {
      let name: String
      let node: DengNode
    }
    struct SlotValidation: Decodable {
      let valid_passive: DengNode
      let interactive_cell_slot: DengNode
      let disallowed_in_interactive_slot: DengNode
    }
    struct NodeValidation: Decodable {
      let valid_active: [NamedNode]
      let invalid_active: [NamedNode]
      let slot_validation: SlotValidation
    }
    let version: Int
    let host_var_expr: [HostVarExprCase]
    let node_validation: NodeValidation
    let screen_overlays: DengUiScreen
  }

  private func loadFixture() throws -> Fixture {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .appendingPathComponent("../../../../testing/conformance/expressiveness_v1.json")
    let data = try Data(contentsOf: url)
    return try JSONDecoder().decode(Fixture.self, from: data)
  }

  func testHostVarExprConformance() throws {
    let fixture = try loadFixture()
    XCTAssertEqual(fixture.version, 1)
    for c in fixture.host_var_expr {
      XCTAssertTrue(c.expr.valid, "Expected expr \(c.name) to be valid")
      XCTAssertEqual(c.expr.evaluate(c.input), c.expected, accuracy: 0.001, "Expr mismatch for \(c.name)")
    }
  }

  func testNodeAndSlotValidationConformance() throws {
    let fixture = try loadFixture()
    for c in fixture.node_validation.valid_active {
      XCTAssertTrue(c.node.valid(for: []), "Expected active node \(c.name) to be valid")
    }
    for c in fixture.node_validation.invalid_active {
      XCTAssertFalse(c.node.valid(for: []), "Expected active node \(c.name) to be invalid")
    }

    let slots = fixture.node_validation.slot_validation
    XCTAssertTrue(slots.valid_passive.validPassive)
    XCTAssertTrue(slots.valid_passive.validInteractiveSlot)
    XCTAssertFalse(slots.interactive_cell_slot.validPassive)
    XCTAssertTrue(slots.interactive_cell_slot.validInteractiveSlot)
    XCTAssertFalse(slots.disallowed_in_interactive_slot.validPassive)
    XCTAssertFalse(slots.disallowed_in_interactive_slot.validInteractiveSlot)
  }

  func testScreenOverlaysAndInteractiveCellSlotConformance() throws {
    let fixture = try loadFixture()
    let screen = fixture.screen_overlays
    XCTAssertEqual(screen.navStack?.entries.count, 2)
    XCTAssertEqual(screen.navStack?.entries.last?.id, "detail")
    XCTAssertEqual(screen.popover?.anchorId, "anchor_btn")
    XCTAssertEqual(screen.popover?.edge, "bottom")
    XCTAssertEqual(screen.presentation?.placement, "fullscreen")

    guard let section = screen.sections.first,
          case .table(_, _, _, let rows, _, _) = section.items.last,
          let cellSlot = rows.first?.cellContents?[1] else {
      XCTFail("Expected interactive cell slot in table row")
      return
    }
    XCTAssertTrue(cellSlot.validInteractiveSlot)
    XCTAssertEqual(cellSlot.modifiers?.first?.kind, "on_tap")
    XCTAssertEqual(cellSlot.modifiers?.first?.id, "cell_retry")
  }
}
