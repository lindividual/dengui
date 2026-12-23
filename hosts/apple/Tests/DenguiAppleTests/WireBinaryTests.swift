import Foundation
import XCTest
@testable import DenguiApple

final class WireBinaryTests: XCTestCase {
  private struct StepVM: Decodable, Equatable, Sendable {
    let step: Int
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

  private func decodeBase64(_ s: String) throws -> Data {
    try XCTUnwrap(Data(base64Encoded: s))
  }

  private func makeDgw2RowPage(
    rev: Int32,
    generation: Int32,
    offset: Int32,
    total: Int32,
    nextOffset: Int32,
    items: [String]
  ) -> Data {
    var out = Data([0x44, 0x47, 0x57, 0x32, 2, 2, nextOffset >= 0 ? 3 : 2, 0]) // DGW2 v2 RowPageReply
    func appendLE(_ v: Int32) {
      var le = v.littleEndian
      withUnsafeBytes(of: &le) { out.append(contentsOf: $0) }
    }
    out.append(0x10) // TAG_ROW_META
    appendLE(20)
    appendLE(rev)
    appendLE(generation)
    appendLE(offset)
    appendLE(total)
    appendLE(nextOffset)
    for item in items {
      let bytes = Data(item.utf8)
      out.append(0x11) // TAG_ROW_ITEM_JSON
      appendLE(Int32(bytes.count))
      out.append(bytes)
    }
    return out
  }

  private func makeDgw2Error(_ message: String) -> Data {
    var out = Data([0x44, 0x47, 0x57, 0x32, 2, 3, 0, 0]) // DGW2 v2 ErrorReply
    let bytes = Data(message.utf8)
    out.append(0x1F)
    var le = Int32(bytes.count).littleEndian
    withUnsafeBytes(of: &le) { out.append(contentsOf: $0) }
    out.append(bytes)
    return out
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

    let errFrame = try DengBinaryWire.decodeStep(errData)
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

    // DGW2 row page & error decoding
    let pageData = makeDgw2RowPage(
      rev: 2, generation: 2, offset: 0, total: 3, nextOffset: 2,
      items: ["{\"id\":\"r-0\",\"n\":1}", "{\"id\":\"r-1\",\"n\":2}"]
    )
    let page = try XCTUnwrap(core.decodeBinaryRowPage(pageData))
    XCTAssertTrue(page.ok)
    XCTAssertEqual(page.rev, 2)
    XCTAssertEqual(page.generation, 2)
    XCTAssertEqual(page.offset, 0)
    XCTAssertEqual(page.total, 3)
    XCTAssertEqual(page.nextOffset, 2)
    XCTAssertEqual(page.items.count, 2)

    let pageErr = try XCTUnwrap(core.decodeBinaryRowPage(makeDgw2Error("stale row generation")))
    XCTAssertFalse(pageErr.ok)
    XCTAssertEqual(pageErr.error, "stale row generation")
  }

  func testMalformedAndLegacyDgw1FramesRejected() {
    XCTAssertThrowsError(try DengBinaryWire.decodeStep(Data()))
    XCTAssertThrowsError(try DengBinaryWire.decodeStep(Data("NOPE\u{02}\u{01}\u{02}\u{00}".utf8)))
    XCTAssertThrowsError(try DengBinaryWire.decodeStep(Data([0x44, 0x47, 0x57, 0x31, 0x01, 0x01, 0x02, 0x00])))
    XCTAssertThrowsError(try DengBinaryWire.decodeStep(Data([0x44, 0x47, 0x57, 0x32, 0x01, 0x01, 0x02, 0x00])))
    XCTAssertThrowsError(try DengBinaryWire.decodeRowPage(Data([0x44, 0x47, 0x57, 0x31, 0x01, 0x02, 0x02, 0x00])))
    XCTAssertThrowsError(try DengBinaryWire.decodeRowPage(Data([0x44, 0x47, 0x57, 0x32, 0x01, 0x02, 0x02, 0x00])))
  }
}
