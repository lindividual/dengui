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
      let snapshot_native_items: String
      let snapshot_native_screen_fields: String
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
      let native_items_screen_id: String
      let native_items_title: String
      let native_items_picker_id: String
      let native_items_picker_selected: String
      let native_items_menu_id: String
      let native_items_menu_action_id: String
      let native_items_table_id: String
      let native_items_table_sort_column: String
      let native_items_table_row_count: Int
      let native_screen_id: String
      let native_screen_title: String
      let native_screen_nav_section: String
      let native_screen_nav_selected: String
      let native_screen_nav_style: String
      let native_screen_toolbar: String
      let native_screen_presentation_id: String
      let native_screen_presentation_placement: String
      let native_screen_badge_text: String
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

  func testNativeDgw2PickerMenuAndTableDecode() throws {
    let strings = [
      "main", "native-items", "Catalog", "sec1",
      "p1", "View", "grid", "Grid", "list", "List",
      "m1", "More", "b1", "Export",
      "t1", "Orders", "c_sym", "Symbol", "c_px", "Price", "row1", "AAPL", "192.50",
    ]
    func varint(_ buf: inout [UInt8], _ val: Int) {
      var v = UInt32(val)
      while v >= 0x80 { buf.append(UInt8((v & 0x7F) | 0x80)); v >>= 7 }
      buf.append(UInt8(v))
    }
    func i32(_ buf: inout [UInt8], _ val: Int32) {
      var le = val.littleEndian
      withUnsafeBytes(of: &le) { buf.append(contentsOf: $0) }
    }
    func tlv(_ buf: inout [UInt8], _ tag: UInt8, _ payload: [UInt8]) {
      buf.append(tag); i32(&buf, Int32(payload.count)); buf.append(contentsOf: payload)
    }

    var strTbl: [UInt8] = []
    varint(&strTbl, strings.count)
    for s in strings {
      let b = Array(s.utf8)
      varint(&strTbl, b.count)
      strTbl.append(contentsOf: b)
    }

    var body: [UInt8] = []
    varint(&body, 0) // slice key "main"
    varint(&body, 1) // screen id
    body.append(0); varint(&body, 2) // title "Catalog"
    body.append(0) // title_mode = large
    body.append(contentsOf: [0, 0]) // flags = 0
    varint(&body, 1) // 1 section
    varint(&body, 3); body.append(0); varint(&body, 3) // sec1, flags=0, 3 items

    // 0x0C Picker
    body.append(0x0C)
    varint(&body, 4); body.append(0); varint(&body, 5)
    body.append(1) // menu
    varint(&body, 6) // selected "grid"
    varint(&body, 2)
    varint(&body, 6); body.append(0); varint(&body, 7); body.append(0)
    varint(&body, 8); body.append(0); varint(&body, 9); body.append(0)

    // 0x0D Menu
    body.append(0x0D); body.append(1) // has_icon
    varint(&body, 10); body.append(0); varint(&body, 11)
    body.append(contentsOf: [1, 16]) // builtin settings
    varint(&body, 1)
    body.append(0); varint(&body, 12); body.append(0); varint(&body, 13); body.append(0); body.append(0)

    // 0x0E Table
    body.append(0x0E); body.append(3) // has_sort | striped
    varint(&body, 14); body.append(0); varint(&body, 15)
    varint(&body, 2)
    body.append(1); varint(&body, 16); body.append(0); varint(&body, 17)
    body.append(7); varint(&body, 18); body.append(0); varint(&body, 19); body.append(2); i32(&body, 120)
    varint(&body, 1)
    body.append(0); varint(&body, 20); varint(&body, 2)
    body.append(0); varint(&body, 21)
    body.append(0); varint(&body, 22)
    varint(&body, 18); body.append(1) // sort c_px desc

    varint(&body, 0) // 0 sheets

    var frame: [UInt8] = [0x44, 0x47, 0x57, 0x32, 2, 1, 3, 0]
    tlv(&frame, 0x0A, strTbl)
    var revBytes: [UInt8] = []; i32(&revBytes, 1)
    tlv(&frame, 0x01, revBytes)
    tlv(&frame, 0x0C, body)

    let decoded = try DengBinaryWire.decodeStep(Data(frame))
    XCTAssertTrue(decoded.ok)
    guard case .screen("main", let screen)? = decoded.slices.first else {
      return XCTFail("expected decoded screen slice")
    }
    let items = screen.sections[0].items
    XCTAssertEqual(items.count, 3)
    if case .picker(let id, _, let style, let selected, let opts) = items[0] {
      XCTAssertEqual(id, "p1")
      XCTAssertEqual(style, .menu)
      XCTAssertEqual(selected, "grid")
      XCTAssertEqual(opts.count, 2)
    } else {
      XCTFail("expected picker at index 0")
    }
    if case .menu(let id, _, let icon, let disabled, let actions, _) = items[1] {
      XCTAssertEqual(id, "m1")
      XCTAssertEqual(icon, .settings)
      XCTAssertFalse(disabled)
      XCTAssertEqual(actions.first?.id, "b1")
    } else {
      XCTFail("expected menu at index 1")
    }
    if case .table(let id, _, let cols, let rows, let sort, let striped) = items[2] {
      XCTAssertEqual(id, "t1")
      XCTAssertEqual(cols.count, 2)
      XCTAssertEqual(cols[1].align, .end)
      XCTAssertEqual(cols[1].width, 120)
      XCTAssertEqual(rows.count, 1)
      XCTAssertEqual(rows[0].cells, [.literal("AAPL"), .literal("192.50")])
      XCTAssertEqual(sort, DengUiTableSort(column: "c_px", direction: .desc))
      XCTAssertTrue(striped)
    } else {
      XCTFail("expected table at index 2")
    }
  }

  func testPatchesPreserveFloatingBars() {
    let bars = DengUiFloatingBars(navigation: "routes", toolbar: "tools")
    let screen = DengUiScreen(
      id: "mail",
      title: .literal("Inbox"),
      titleMode: .large,
      sections: [DengUiSection(id: "s1", header: nil, footer: nil, items: [.divider])],
      sheets: [],
      floatingBars: bars
    )
    let jsonPatched = screen.applyingValuesPatch(["$title": .string("Updated")])
    XCTAssertEqual(jsonPatched.title, .literal("Updated"))
    XCTAssertEqual(jsonPatched.floatingBars, bars)

    let binPatched = screen.applyingBinaryPatch(DengBinaryValuesPatch(ops: [.screenTitle(.literal("Binary"))]))
    XCTAssertEqual(binPatched.title, .literal("Binary"))
    XCTAssertEqual(binPatched.floatingBars, bars)
  }

  func testGoldenDgw2NativeItemsDecode() throws {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .appendingPathComponent("../../../../testing/conformance/wire_binary_v2.json")
    let fixture = try JSONDecoder().decode(FixtureV2.self, from: Data(contentsOf: url))
    let exp = fixture.expected

    let decoded = try DengBinaryWire.decodeStep(try decodeBase64(fixture.frames.snapshot_native_items))
    XCTAssertTrue(decoded.ok)
    XCTAssertEqual(decoded.rev, 1)
    guard case .screen("main", let screen)? = decoded.slices.first else {
      return XCTFail("expected decoded golden native-items screen")
    }
    XCTAssertEqual(screen.id, exp.native_items_screen_id)
    XCTAssertEqual(screen.title, .literal(exp.native_items_title))
    XCTAssertEqual(screen.style?.inset, 16)
    XCTAssertEqual(screen.style?.max_width, 1040)
    XCTAssertEqual(screen.style?.serif, false)
    XCTAssertEqual(screen.layout?.count, 1)
    XCTAssertEqual(screen.layout?.first?.columns, 1)
    XCTAssertEqual(screen.layout?.first?.motion.curve, .EaseOut)
    let items = screen.sections[0].items
    XCTAssertEqual(items.count, 3)

    if case .picker(let id, let title, let style, let selected, let opts) = items[0] {
      XCTAssertEqual(id, exp.native_items_picker_id)
      XCTAssertEqual(title, .literal("View"))
      XCTAssertEqual(style, .menu)
      XCTAssertEqual(selected, exp.native_items_picker_selected)
      XCTAssertEqual(opts.count, 2)
      XCTAssertEqual(opts[0].action.eventJson, .object(["event": .number(1)]))
      XCTAssertEqual(opts[1].action.eventJson, .object(["event": .number(2)]))
    } else {
      XCTFail("expected golden picker at index 0")
    }

    if case .menu(let id, let title, let icon, let disabled, let actions, _) = items[1] {
      XCTAssertEqual(id, exp.native_items_menu_id)
      XCTAssertEqual(title, .literal("More"))
      XCTAssertEqual(icon, .settings)
      XCTAssertFalse(disabled)
      XCTAssertEqual(actions.first?.id, exp.native_items_menu_action_id)
      XCTAssertEqual(actions.first?.role, .primary)
      XCTAssertEqual(actions.first?.action.eventJson, .object(["event": .number(3)]))
    } else {
      XCTFail("expected golden menu at index 1")
    }

    if case .table(let id, let title, let cols, let rows, let sort, let striped) = items[2] {
      XCTAssertEqual(id, exp.native_items_table_id)
      XCTAssertEqual(title, .literal("Orders"))
      XCTAssertEqual(cols.count, 2)
      XCTAssertEqual(cols[0].sortable, true)
      XCTAssertEqual(cols[1].align, .end)
      XCTAssertEqual(cols[1].width, 120)
      XCTAssertEqual(rows.count, exp.native_items_table_row_count)
      XCTAssertEqual(rows[0].cells, [.literal("AAPL"), .literal("192.50")])
      XCTAssertEqual(rows[1].cells, [.literal("MSFT"), .literal("420.10")])
      XCTAssertEqual(sort, DengUiTableSort(column: exp.native_items_table_sort_column, direction: .desc))
      XCTAssertTrue(striped)
    } else {
      XCTFail("expected golden table at index 2")
    }
  }

  func testGoldenDgw2NativeScreenFieldsAndAccessoriesDecode() throws {
    let url = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .appendingPathComponent("../../../../testing/conformance/wire_binary_v2.json")
    let fixture = try JSONDecoder().decode(FixtureV2.self, from: Data(contentsOf: url))
    let exp = fixture.expected

    let decoded = try DengBinaryWire.decodeStep(try decodeBase64(fixture.frames.snapshot_native_screen_fields))
    XCTAssertTrue(decoded.ok)
    XCTAssertEqual(decoded.rev, 1)
    guard case .screen("main", let screen)? = decoded.slices.first else {
      return XCTFail("expected decoded golden native-screen")
    }
    XCTAssertEqual(screen.id, exp.native_screen_id)
    XCTAssertEqual(screen.title, .literal(exp.native_screen_title))
    XCTAssertEqual(screen.style?.inset, 16)
    XCTAssertEqual(screen.style?.light.page, 0xf3f2ed)
    XCTAssertEqual(screen.style?.dark.accent, 0x91e5cd)
    XCTAssertEqual(screen.layout?.count, 3)
    XCTAssertEqual(screen.layout?[2].motion.fade, true)
    XCTAssertEqual(screen.navigation?.section, exp.native_screen_nav_section)
    XCTAssertEqual(screen.navigation?.selected, exp.native_screen_nav_selected)
    XCTAssertEqual(screen.navigation?.railWidth, 0)
    XCTAssertEqual(screen.navigation?.style, exp.native_screen_nav_style)
    XCTAssertEqual(screen.floatingBars?.navigation, exp.native_screen_nav_section)
    XCTAssertEqual(screen.floatingBars?.toolbar, exp.native_screen_toolbar)
    XCTAssertEqual(screen.presentation?.id, exp.native_screen_presentation_id)
    XCTAssertEqual(screen.presentation?.placement, exp.native_screen_presentation_placement)
    XCTAssertEqual(screen.presentation?.onDismiss, .object(["event": .number(9)]))

    let rows = screen.sections[2].items
    XCTAssertEqual(rows.count, 3)
    if case .row(let id, _, _, _, _, _, let acc, _, _, _, _) = rows[0] {
      XCTAssertEqual(id, "r_chev")
      XCTAssertEqual(acc, .chevron)
    } else {
      XCTFail("expected chevron row")
    }
    if case .row(let id, _, _, _, _, _, let acc, _, _, _, _) = rows[1] {
      XCTAssertEqual(id, "r_chk")
      XCTAssertEqual(acc, .checkmark)
    } else {
      XCTFail("expected checkmark row")
    }
    if case .row(let id, _, _, _, _, _, let acc, _, _, _, _) = rows[2] {
      XCTAssertEqual(id, "r_badge")
      XCTAssertEqual(acc, .badge(.literal(exp.native_screen_badge_text)))
    } else {
      XCTFail("expected badge row")
    }
  }

  func testNativeDgw2ExtendedScreenFieldsDecode() throws {
    let strings = [
      "main", "ext-screen", "Extended",
      "history", "entries",
      "sc1", "k", "Search",
      "d1", "Detail", "dsec",
      "pop1", "anchor_btn", "psec",
    ]
    func varint(_ buf: inout [UInt8], _ val: Int) {
      var v = UInt32(val)
      while v >= 0x80 { buf.append(UInt8((v & 0x7F) | 0x80)); v >>= 7 }
      buf.append(UInt8(v))
    }
    func i32(_ buf: inout [UInt8], _ val: Int32) {
      var le = val.littleEndian
      withUnsafeBytes(of: &le) { buf.append(contentsOf: $0) }
    }
    func tlv(_ buf: inout [UInt8], _ tag: UInt8, _ payload: [UInt8]) {
      buf.append(tag); i32(&buf, Int32(payload.count)); buf.append(contentsOf: payload)
    }

    var strTbl: [UInt8] = []
    varint(&strTbl, strings.count)
    for s in strings {
      let b = Array(s.utf8)
      varint(&strTbl, b.count)
      strTbl.append(contentsOf: b)
    }

    var body: [UInt8] = []
    varint(&body, 0) // slice key "main"
    varint(&body, 1) // screen id
    body.append(0); varint(&body, 2) // title "Extended"
    body.append(0) // title_mode = large
    body.append(contentsOf: [0x00, 0x40]) // flags = 16384 (has_ext)
    varint(&body, 0) // 0 sections
    varint(&body, 0) // 0 sheets

    body.append(0x3F) // ext_flags = all 6 fields
    // bit 0: route + allows_exit
    body.append(3) // presented | allows_exit
    i32(&body, 5); i32(&body, 1)
    varint(&body, 2); i32(&body, 1); i32(&body, 4)
    varint(&body, 3); i32(&body, 1); i32(&body, 2); i32(&body, 4)
    // bit 1: motion_theme
    for v: Int32 in [300, 220, 400, 200, 70, 310, 95, 24, 18] { i32(&body, v) }
    // bit 2: sheet_rows
    varint(&body, 1); varint(&body, 3); varint(&body, 4)
    // bit 3: shortcuts
    varint(&body, 1)
    body.append(3) // has_label | allow_in_input
    varint(&body, 5); varint(&body, 6)
    varint(&body, 2); body.append(0); body.append(1) // primary, shift
    body.append(0) // empty action
    body.append(0); varint(&body, 7) // label "Search"
    // bit 4: nav_stack
    varint(&body, 1)
    varint(&body, 8); body.append(0); varint(&body, 9)
    varint(&body, 1); varint(&body, 10); body.append(0); varint(&body, 1); body.append(0x0A)
    body.append(0) // on_pop
    // bit 5: popover
    varint(&body, 11); varint(&body, 12); body.append(3) // trailing
    varint(&body, 1); varint(&body, 13); body.append(0); varint(&body, 1); body.append(0x0A)
    body.append(0) // on_dismiss

    var frame: [UInt8] = [0x44, 0x47, 0x57, 0x32, 2, 1, 3, 0]
    tlv(&frame, 0x0A, strTbl)
    var revBytes: [UInt8] = []; i32(&revBytes, 1)
    tlv(&frame, 0x01, revBytes)
    tlv(&frame, 0x0C, body)

    let decoded = try DengBinaryWire.decodeStep(Data(frame))
    XCTAssertTrue(decoded.ok)
    guard case .screen("main", let screen)? = decoded.slices.first else {
      return XCTFail("expected decoded extended screen")
    }
    XCTAssertEqual(screen.route, DengRoutePath(version: 5, tab: 1, path: [1, 4], retained: [1, 2, 4], presented: true))
    XCTAssertEqual(screen.allowsExit, true)
    XCTAssertEqual(screen.motionTheme?.route, 0.3)
    XCTAssertEqual(screen.motionTheme?.card, 0.4)
    XCTAssertEqual(screen.motionTheme?.corner, 18)
    XCTAssertEqual(screen.sheetRows, ["history": "entries"])
    XCTAssertEqual(screen.shortcuts.count, 1)
    XCTAssertEqual(screen.shortcuts[0].id, "sc1")
    XCTAssertEqual(screen.shortcuts[0].key, "k")
    XCTAssertEqual(screen.shortcuts[0].modifiers, [.primary, .shift])
    XCTAssertEqual(screen.shortcuts[0].label, .literal("Search"))
    XCTAssertTrue(screen.shortcuts[0].allowInInput)
    XCTAssertEqual(screen.navStack?.entries.count, 1)
    XCTAssertEqual(screen.navStack?.entries[0].id, "d1")
    XCTAssertEqual(screen.navStack?.entries[0].title, .literal("Detail"))
    XCTAssertEqual(screen.navStack?.entries[0].sections.first?.id, "dsec")
    XCTAssertEqual(screen.popover?.id, "pop1")
    XCTAssertEqual(screen.popover?.anchorId, "anchor_btn")
    XCTAssertEqual(screen.popover?.edge, "trailing")
    XCTAssertEqual(screen.popover?.sections.first?.id, "psec")
  }
}
