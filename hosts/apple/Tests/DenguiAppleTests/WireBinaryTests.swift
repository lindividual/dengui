import Foundation
import XCTest
@testable import DenguiApple

final class WireBinaryTests: XCTestCase {
  private struct Fixture: Decodable {
    struct Frames: Decodable {
      let snapshot: String
      let patch: String
      let error: String
      let row_page: String
      let row_page_error: String
    }

    struct Expected: Decodable {
      let snapshot_rev: Int32
      let snapshot_title: String
      let snapshot_step: Int
      let patch_rev: Int32
      let patch_title: String
      let patch_volume: Double
      let patch_volume_label: String
      let patch_pending_effects: Int32
      let patch_step: Int
      let error_message: String
      let row_page_rev: Int32
      let row_page_generation: Int32
      let row_page_offset: Int32
      let row_page_total: Int32
      let row_page_next_offset: Int32
      let row_page_error_message: String
    }

    let version: Int
    let frames: Frames
    let expected: Expected
  }

  private struct StepVM: Decodable, Equatable, Sendable {
    let step: Int
  }

  private func loadFixture() throws -> Fixture {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .appendingPathComponent("../../../../testing/conformance/wire_binary_v1.json")
    return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
  }

  private func decodeBase64(_ s: String) throws -> Data {
    try XCTUnwrap(Data(base64Encoded: s))
  }

  @MainActor
  func testGoldenBinaryFramesAndDengCoreIntegration() throws {
    let fixture = try loadFixture()
    let exp = fixture.expected

    let snapData = try decodeBase64(fixture.frames.snapshot)
    let patchData = try decodeBase64(fixture.frames.patch)
    let errData = try decodeBase64(fixture.frames.error)
    let pageData = try decodeBase64(fixture.frames.row_page)
    let pageErrData = try decodeBase64(fixture.frames.row_page_error)

    let snapFrame = try DengBinaryWire.decodeStep(snapData)
    XCTAssertTrue(snapFrame.ok)
    XCTAssertEqual(snapFrame.rev, exp.snapshot_rev)
    XCTAssertTrue(snapFrame.changed)
    XCTAssertEqual(snapFrame.slices.count, 2)

    let patchFrame = try DengBinaryWire.decodeStep(patchData)
    XCTAssertTrue(patchFrame.ok)
    XCTAssertEqual(patchFrame.rev, exp.patch_rev)
    XCTAssertEqual(patchFrame.pendingEffects, exp.patch_pending_effects)
    XCTAssertEqual(patchFrame.effects.count, 1)

    let errFrame = try DengBinaryWire.decodeStep(errData)
    XCTAssertFalse(errFrame.ok)
    XCTAssertEqual(errFrame.error, exp.error_message)

    // Feed real DGW1 frames directly into DengCore + DengScreenBox
    let core = DengCore<StepVM>(initial: StepVM(step: -1))
    let box = DengScreenBox()
    core.observeScreen(
      key: "main",
      owner: box,
      as: DengUiScreen.self,
      applyDecoded: { [weak box] screen in box?.apply(decoded: screen) },
      applyRaw: { [weak box] raw in box?.apply(rawSlice: raw) }
    )

    core.applyBinaryStep(snapData)
    XCTAssertEqual(core.rev, exp.snapshot_rev)
    XCTAssertEqual(core.viewModel.step, exp.snapshot_step)
    XCTAssertEqual(box.currentScreen.title, .literal(exp.snapshot_title))
    XCTAssertEqual(box.slots.titleCell.title, .literal(exp.snapshot_title))

    core.applyBinaryStep(patchData)
    XCTAssertEqual(core.rev, exp.patch_rev)
    XCTAssertEqual(core.viewModel.step, exp.patch_step)
    XCTAssertEqual(core.pendingEffects, exp.patch_pending_effects)
    XCTAssertEqual(box.slots.titleCell.title, .literal(exp.patch_title))
    XCTAssertEqual(box.slots.cell(for: "volume").numberValue, exp.patch_volume)
    XCTAssertEqual(box.slots.cell(for: "volume").labelText, .literal(exp.patch_volume_label))

    // Row page decoding
    let page = try XCTUnwrap(core.decodeBinaryRowPage(pageData))
    XCTAssertTrue(page.ok)
    XCTAssertEqual(page.rev, exp.row_page_rev)
    XCTAssertEqual(page.generation, exp.row_page_generation)
    XCTAssertEqual(page.offset, exp.row_page_offset)
    XCTAssertEqual(page.total, exp.row_page_total)
    XCTAssertEqual(page.nextOffset, exp.row_page_next_offset)
    XCTAssertEqual(page.items.count, 2)

    let pageErr = try XCTUnwrap(core.decodeBinaryRowPage(pageErrData))
    XCTAssertFalse(pageErr.ok)
    XCTAssertEqual(pageErr.error, exp.row_page_error_message)
  }

  private struct FixtureV2: Decodable {
    struct Frames: Decodable {
      let snapshot_screen: String
      let patch_leaf: String
      let patch_lists: String
      let error: String
    }

    struct Expected: Decodable {
      let screen_id: String
      let snapshot_rev: Int32
      let snapshot_title: String
      let snapshot_item_count: Int
      let snapshot_row_source: String
      let patch_leaf_rev: Int32
      let patch_leaf_title: String
      let patch_leaf_selected_row: String
      let patch_leaf_toast_message: String
      let patch_leaf_volume: Double
      let patch_leaf_volume_label: String
      let patch_lists_rev: Int32
      let patch_lists_ids: [String]
      let patch_lists_r1_title: String
      let error_message: String
    }

    let version: Int
    let frames: Frames
    let expected: Expected
  }

  @MainActor
  func testGoldenDgw2FramesAndZeroJsonDecode() throws {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .appendingPathComponent("../../../../testing/conformance/wire_binary_v2.json")
    let fixture = try JSONDecoder().decode(FixtureV2.self, from: Data(contentsOf: url))
    let exp = fixture.expected

    let snapData = try decodeBase64(fixture.frames.snapshot_screen)
    let leafData = try decodeBase64(fixture.frames.patch_leaf)
    let listsData = try decodeBase64(fixture.frames.patch_lists)
    let errData = try decodeBase64(fixture.frames.error)

    XCTAssertTrue(DengBinaryWire.isDgw2(snapData))
    let errFrame = try DengBinaryWire.decodeStepV2(errData)
    XCTAssertFalse(errFrame.ok)
    XCTAssertEqual(errFrame.error, exp.error_message)

    let core = DengCore<StepVM>(initial: StepVM(step: -1))
    let box = DengScreenBox()
    core.observeScreen(
      key: "main",
      owner: box,
      as: DengUiScreen.self,
      applyDecoded: { [weak box] screen in box?.apply(decoded: screen) },
      applyRaw: { [weak box] raw in box?.apply(rawSlice: raw) },
      applyBinaryPatch: { [weak box] patch in box?.apply(binaryPatch: patch) }
    )

    core.applyBinaryStep(snapData)
    XCTAssertEqual(core.rev, exp.snapshot_rev)
    XCTAssertEqual(box.currentScreen.id, exp.screen_id)
    XCTAssertEqual(box.currentScreen.title, .literal(exp.snapshot_title))
    XCTAssertEqual(box.currentScreen.sections[0].items.count, exp.snapshot_item_count)
    XCTAssertEqual(box.currentScreen.rowSource, exp.snapshot_row_source)

    core.applyBinaryStep(leafData)
    XCTAssertEqual(core.rev, exp.patch_leaf_rev)
    XCTAssertEqual(box.slots.titleCell.title, .literal(exp.patch_leaf_title))
    XCTAssertEqual(box.slots.transient.selectedRow, exp.patch_leaf_selected_row)
    XCTAssertEqual(box.slots.transient.toast?.message, .literal(exp.patch_leaf_toast_message))
    XCTAssertEqual(box.slots.cell(for: "volume").numberValue, exp.patch_leaf_volume)
    XCTAssertEqual(box.slots.cell(for: "volume").labelText, .literal(exp.patch_leaf_volume_label))

    core.applyBinaryStep(listsData)
    XCTAssertEqual(core.rev, exp.patch_lists_rev)
    XCTAssertEqual(box.currentScreen.sections[0].items.compactMap(\.itemKey), exp.patch_lists_ids)
    XCTAssertEqual(box.slots.cell(for: "r-1").title, .literal(exp.patch_lists_r1_title))
  }

  func testMalformedBinaryFramesRejected() {
    XCTAssertThrowsError(try DengBinaryWire.decodeStep(Data()))
    XCTAssertThrowsError(try DengBinaryWire.decodeStep(Data("NOPE\u{01}\u{01}\u{02}\u{00}".utf8)))
    XCTAssertThrowsError(try DengBinaryWire.decodeRowPage(Data([0x44, 0x47, 0x57, 0x31, 0x02, 0x02, 0x02, 0x00])))
  }
}
