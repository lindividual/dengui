import Foundation
import XCTest
@testable import DenguiApple

final class SemanticConformanceTests: XCTestCase {
  private struct Fixture: Decodable {
    struct InvalidEntry: Decodable {
      let value: String
      let reason: String
    }

    struct IconValidation: Decodable {
      let valid: [String]
      let invalid: [InvalidEntry]
    }

    struct DateCase: Decodable {
      let mode: String
      let value: String
      let reason: String?
    }

    struct DateValidation: Decodable {
      let valid: [DateCase]
      let invalid: [DateCase]
    }

    struct ValuesPatchExpected: Decodable {
      let title_text: String
      let email_value: String
      let email_error: String?
      let volume_value: Double
      let volume_label_text: String
      let region_selected: String?
      let untouched_section_preserved: Bool
    }

    struct ValuesPatch: Decodable {
      let base_screen: JSONValue
      let patch: JSONValue
      let expected: ValuesPatchExpected
    }

    struct ListsPatchExpected: Decodable {
      let main_ids: [String]
      let t1_title: String
      let sheet_ids: [String]
      let s2_title: String
      let untouched_section_preserved: Bool
    }

    struct ListsPatch: Decodable {
      let base_screen: JSONValue
      let patch: JSONValue
      let expected: ListsPatchExpected
    }

    let version: Int
    let icon_validation: IconValidation
    let date_validation: DateValidation
    let values_patch: ValuesPatch
    let lists_patch: ListsPatch
  }

  private func loadFixture() throws -> Fixture {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .appendingPathComponent("../../../../testing/conformance/semantic_ui_v1.json")
    let data = try Data(contentsOf: url)
    return try JSONDecoder().decode(Fixture.self, from: data)
  }

  func testIconValidationConformance() throws {
    let fixture = try loadFixture()
    let encoder = JSONEncoder()
    let decoder = JSONDecoder()

    for raw in fixture.icon_validation.valid {
      let data = try encoder.encode(raw)
      let decoded = try decoder.decode(DengUiIcon.self, from: data)
      XCTAssertEqual(decoded.wireValue, raw, "Expected valid icon \(raw) to round-trip")
    }

    for raw in DengSemanticProtocol.builtinIcons {
      let data = try encoder.encode(raw)
      let decoded = try decoder.decode(DengUiIcon.self, from: data)
      XCTAssertEqual(decoded.wireValue, raw, "Expected built-in icon \(raw) to round-trip")
    }

    for entry in fixture.icon_validation.invalid {
      let data = try encoder.encode(entry.value)
      XCTAssertThrowsError(
        try decoder.decode(DengUiIcon.self, from: data),
        "Expected invalid icon (\(entry.reason)): \(entry.value)"
      )
    }
  }

  func testDateValidationConformance() throws {
    let fixture = try loadFixture()

    for c in fixture.date_validation.valid {
      let mode = try XCTUnwrap(DengUiDateMode(rawValue: c.mode), "Unknown mode: \(c.mode)")
      XCTAssertTrue(
        DengUiItem.validDateValue(c.value, mode: mode),
        "Expected valid \(c.mode): \(c.value)"
      )
    }

    for c in fixture.date_validation.invalid {
      let mode = try XCTUnwrap(DengUiDateMode(rawValue: c.mode), "Unknown mode: \(c.mode)")
      XCTAssertFalse(
        DengUiItem.validDateValue(c.value, mode: mode),
        "Expected invalid \(c.mode) (\(c.reason ?? "")): \(c.value)"
      )
    }
  }

  @MainActor
  func testValuesPatchConformance() throws {
    let fixture = try loadFixture()
    let encoder = JSONEncoder()
    let decoder = JSONDecoder()
    let expected = fixture.values_patch.expected

    let baseData = try encoder.encode(fixture.values_patch.base_screen)
    let baseScreen = try decoder.decode(DengUiScreen.self, from: baseData)

    guard case .object(let patchRoot) = fixture.values_patch.patch,
          case .object(let patchValues)? = patchRoot["$values"] else {
      XCTFail("Fixture patch missing $values object")
      return
    }

    func assertPatchedScreen(_ screen: DengUiScreen, context: String) {
      XCTAssertEqual(screen.title, .literal(expected.title_text), context)

      let items = screen.sections[0].items
      if case .textField(let id, _, let value, _, _, _, _, _, _, _, _, let error) = items[0] {
        XCTAssertEqual(id, "email", context)
        XCTAssertEqual(value, expected.email_value, context)
        XCTAssertEqual(error, expected.email_error.map { .literal($0) }, context)
      } else {
        XCTFail("\(context): expected email text_field")
      }

      if case .slider(let id, _, let value, _, _, _, let label, _) = items[1] {
        XCTAssertEqual(id, "volume", context)
        XCTAssertEqual(value, expected.volume_value, context)
        XCTAssertEqual(label, .literal(expected.volume_label_text), context)
      } else {
        XCTFail("\(context): expected volume slider")
      }

      if case .searchPicker(let id, _, let selected, _, _, _, _) = items[2] {
        XCTAssertEqual(id, "region", context)
        XCTAssertEqual(selected, expected.region_selected, context)
      } else {
        XCTFail("\(context): expected region search_picker")
      }

      XCTAssertTrue(expected.untouched_section_preserved, context)
      XCTAssertEqual(screen.sections[1], baseScreen.sections[1], context)
    }

    // 1. In-memory DengUiScreen struct patch path
    let patchedStruct = baseScreen.applyingValuesPatch(patchValues)
    assertPatchedScreen(patchedStruct, context: "applyingValuesPatch")

    // 2. Merged JSON snapshot patch path
    let patchedJSON = DengCore<JSONValue>.applyingValuesPatchJSON(
      patchValues,
      to: fixture.values_patch.base_screen
    )
    let patchedFromJSON = try decoder.decode(DengUiScreen.self, from: encoder.encode(patchedJSON))
    assertPatchedScreen(patchedFromJSON, context: "applyingValuesPatchJSON")

    // 3. DengScreenBox + DengSlotStore path
    let box = DengScreenBox(initial: baseScreen)
    box.apply(rawSlice: fixture.values_patch.patch)
    assertPatchedScreen(box.currentScreen, context: "DengScreenBox.apply(rawSlice:)")
    XCTAssertEqual(box.slots.titleCell.title, .literal(expected.title_text))
    XCTAssertEqual(box.slots.cell(for: "email").stringValue, expected.email_value)
    XCTAssertNil(box.slots.cell(for: "email").errorText)
    XCTAssertEqual(box.slots.cell(for: "volume").numberValue, expected.volume_value)
    XCTAssertEqual(box.slots.cell(for: "volume").labelText, .literal(expected.volume_label_text))
    XCTAssertNil(box.slots.cell(for: "region").choiceValue)
  }

  @MainActor
  func testListsPatchConformance() throws {
    let fixture = try loadFixture()
    let encoder = JSONEncoder()
    let decoder = JSONDecoder()
    let expected = fixture.lists_patch.expected

    let baseData = try encoder.encode(fixture.lists_patch.base_screen)
    let baseScreen = try decoder.decode(DengUiScreen.self, from: baseData)

    guard case .object(let patchRoot) = fixture.lists_patch.patch,
          case .object(let patchValues)? = patchRoot["$values"] else {
      XCTFail("Fixture lists_patch missing $values object")
      return
    }

    func assertPatched(_ screen: DengUiScreen, context: String) {
      XCTAssertEqual(screen.sections[0].items.compactMap(\.itemKey), expected.main_ids, context)
      if case .row(let id, let title, _, _, _, _, _, _, _, _, _) = screen.sections[0].items[2] {
        XCTAssertEqual(id, "t-1", context)
        XCTAssertEqual(title, .literal(expected.t1_title), context)
      } else {
        XCTFail("\(context): expected t-1 row at index 2")
      }
      XCTAssertEqual(screen.sheets[0].sections[0].items.compactMap(\.itemKey), expected.sheet_ids, context)
      if case .row(let id, let title, _, _, _, _, _, _, _, _, _) = screen.sheets[0].sections[0].items[1] {
        XCTAssertEqual(id, "s-2", context)
        XCTAssertEqual(title, .literal(expected.s2_title), context)
      } else {
        XCTFail("\(context): expected s-2 row at index 1")
      }
      XCTAssertTrue(expected.untouched_section_preserved, context)
      XCTAssertEqual(screen.sections[1], baseScreen.sections[1], context)
    }

    let patchedStruct = baseScreen.applyingValuesPatch(patchValues)
    assertPatched(patchedStruct, context: "applyingValuesPatch($lists)")

    let patchedJSON = DengCore<JSONValue>.applyingValuesPatchJSON(
      patchValues,
      to: fixture.lists_patch.base_screen
    )
    let patchedFromJSON = try decoder.decode(DengUiScreen.self, from: encoder.encode(patchedJSON))
    assertPatched(patchedFromJSON, context: "applyingValuesPatchJSON($lists)")

    let box = DengScreenBox(initial: baseScreen)
    box.apply(rawSlice: fixture.lists_patch.patch)
    assertPatched(box.currentScreen, context: "DengScreenBox.apply($lists)")
    XCTAssertEqual(box.screen, box.currentScreen)
    XCTAssertEqual(box.slots.cell(for: "t-1").title, .literal(expected.t1_title))
    XCTAssertEqual(box.slots.cell(for: "s-2").title, .literal(expected.s2_title))
  }
}
