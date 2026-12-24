import Foundation
import SwiftUI
import XCTest
@testable import DenguiApple

final class DengSemanticUITests: XCTestCase {
  @MainActor
  func testButtonThemeSelectsNativeGlassAndRespectsTransparency() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/__snapshot__/button_theme.json")
    let screen = try JSONDecoder().decode(DengUiScreen.self, from: Data(contentsOf: url))
    guard case .button(let save) = screen.sections[0].items[0],
          case .button(let copy) = screen.sections[1].items[0],
          case .button(let cancel) = screen.sections[1].items[1] else { return XCTFail("buttons") }
    let look = try XCTUnwrap(save.look)
    XCTAssertEqual(look.min_height, 52)
    XCTAssertEqual(look.surface(role: save.role, supportsGlass: true, reduceTransparency: false), .glassProminent)
    XCTAssertEqual(look.surface(role: save.role, supportsGlass: false, reduceTransparency: false), .filled)
    XCTAssertEqual(look.surface(role: save.role, supportsGlass: true, reduceTransparency: true), .filled)
    XCTAssertEqual(cancel.look?.surface(role: cancel.role, supportsGlass: true, reduceTransparency: false), .glass)
    XCTAssertEqual(copy.look?.radius, 8)
    XCTAssertEqual(copy.look?.min_height, 60)
    #if os(macOS)
    XCTAssertEqual(look.radius, 18)
    XCTAssertEqual(copy.look?.material, "glass")
    let _ = NSApplication.shared
    let view = DengSemanticScreenView(screen: screen, resolveText: { key, _ in key },
                                      dispatchJSON: { _ in XCTFail("style dispatched an action") })
    let host = NSHostingView(rootView: view.frame(width: 430, height: 600))
    host.layoutSubtreeIfNeeded()
    XCTAssertEqual(host.fittingSize.width, 430, accuracy: 1)
    #else
    XCTAssertEqual(look.radius, 24)
    XCTAssertEqual(copy.look?.material, "solid")
    #endif
  }

  #if os(macOS)
  @MainActor
  func testButtonMinimumIncludesNativeInsetsAndAllowsGrowth() throws {
    let _ = NSApplication.shared
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/__snapshot__/button_theme.json")
    let screen = try JSONDecoder().decode(DengUiScreen.self, from: Data(contentsOf: url))
    guard case .button(let button) = screen.sections[0].items[0] else { return XCTFail("button") }

    func height(_ look: DengButtonLook, label: AnyView? = nil) -> CGFloat {
      let view = DengThemedButton(button: button, look: look, resolve: { key, _ in key },
                                  activate: { _ in XCTFail("layout triggered action") }, customLabel: label)
      let host = NSHostingView(rootView: view.frame(width: 240))
      return host.fittingSize.height
    }

    for material in ["glass", "solid"] {
      for preset in ["filled", "outlined"] {
        let look = DengButtonLook(preset: preset, material: material, radius: 16, min_height: 52)
        XCTAssertEqual(height(look), 52, accuracy: 1, "\(material) \(preset)")
        XCTAssertEqual(height(look, label: AnyView(Text("Back"))), 52, accuracy: 1)
        XCTAssertGreaterThan(height(look, label: AnyView(Text("One\nTwo\nThree").font(.system(size: 32)))), 80)
      }
    }
  }
  #endif

  func testStyledTonesRespectTheActivePalette() {
    let p = DengUiPalette(page: 0, surface: 1, ink: 0x151637, muted: 0x424551, accent: 0x56112c)
    XCTAssertEqual(DengUiTone.default.color(in: p), Color(rgb: p.ink))
    XCTAssertEqual(DengUiTone.secondary.color(in: p), Color(rgb: p.muted))
    XCTAssertEqual(DengUiTone.accent.color(in: p), Color(rgb: p.accent))
    XCTAssertEqual(DengUiTone.positive.color(in: p), Color(rgb: p.accent))
    XCTAssertEqual(DengUiTone.positive.color(in: nil), .green)
    XCTAssertEqual(DengUiTone.accent.color(in: nil), .accentColor)
  }

  func testCustomControlLabelsPreserveTheOriginalItems() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/__snapshot__/control_content.json")
    let data = try Data(contentsOf: url)
    let screen = try JSONDecoder().decode(DengUiScreen.self, from: data)
    let section = try XCTUnwrap(screen.sections.first)
    let nodes = try XCTUnwrap(section.checkedComposition).children
    XCTAssertEqual(section.items.count, 5)
    XCTAssertEqual(nodes[0].control?.style, "filled")
    guard case .button(let locked) = section.items[1] else { return XCTFail("missing button") }
    XCTAssertTrue(locked.disabled)
    XCTAssertEqual(nodes[2].children.first?.caption, .literal("On"))
    XCTAssertEqual(nodes[3].children.count, 2)
    guard case .row(_, _, _, _, _, _, _, _, let rowAction, _, _) = section.items[4], rowAction != nil else { return XCTFail("missing action row") }
    XCTAssertEqual(nodes[4].control?.style, "outlined")
    XCTAssertEqual(nodes[4].children.first?.children.last?.caption, .literal("Ada"))
    let bad = String(decoding: data, as: UTF8.self)
      .replacingOccurrences(of: "\"filled\"", with: "\"unknown\"")
    let invalid = try JSONDecoder().decode(DengUiScreen.self, from: Data(bad.utf8))
    XCTAssertNil(invalid.sections.first?.checkedComposition)
  }

  func testCustomNavigationSeparatesDestinationsFromAccessoryControls() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/__snapshot__/navigation_content.json")
    let screen = try JSONDecoder().decode(DengUiScreen.self, from: Data(contentsOf: url))
    let routes = try XCTUnwrap(screen.destinations)
    XCTAssertTrue(routes.top && !routes.rail)
    XCTAssertEqual(routes.buttons.map(\.id), ["shop", "cart", "later"])
    XCTAssertEqual(routes.spec.selected, "cart")
    XCTAssertTrue(routes.buttons.last?.disabled == true)
    let nav = routes.spec
    var invalidStyle = screen
    invalidStyle.navigation = DengUiNavigation(
      section: nav.section, selected: nav.selected, railWidth: nav.railWidth,
      style: "sidebar", destinations: nav.destinations
    )
    XCTAssertNil(invalidStyle.destinations)
    var invalidDestinations = screen
    invalidDestinations.navigation = DengUiNavigation(
      section: nav.section, selected: nav.selected, railWidth: nav.railWidth,
      style: nav.style, destinations: ["cart", "unknown"]
    )
    XCTAssertNil(invalidDestinations.destinations)
    XCTAssertEqual(screen.destinations?.buttons.map(\.id), ["shop", "cart", "later"])
  }

  func testCompositionUsesExistingItemsAndValidatesReferences() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/__snapshot__/composition.json")
    let data = try Data(contentsOf: url)
    let screen = try JSONDecoder().decode(DengUiScreen.self, from: data)
    let section = try XCTUnwrap(screen.sections.first)
    let tree = try XCTUnwrap(section.checkedComposition)
    XCTAssertEqual(tree.below, 640)
    XCTAssertEqual(tree.children[0].children[0].typography?.heading, 2)
    XCTAssertEqual(tree.children[1].children[0].image?.dark, "images/night.png")
    XCTAssertFalse(tree.valid(for: Array(section.items.dropFirst())))
    let bad = String(decoding: data, as: UTF8.self)
      .replacingOccurrences(of: "images/night.png", with: "../escape.png")
    let invalid = try JSONDecoder().decode(DengUiScreen.self, from: Data(bad.utf8))
    XCTAssertNil(invalid.sections.first?.checkedComposition)
  }

  func testChartPreservesGapsAndRejectsUnknownLayers() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/__snapshot__/chart.json")
    let data = try Data(contentsOf: url)
    guard case .graphic(let graphic) = try JSONDecoder().decode(DengUiItem.self, from: data)
    else { return XCTFail("missing chart") }
    let chart = try XCTUnwrap(graphic.chart)
    XCTAssertEqual(chart.series[1].values, [6, 8, nil, 10, 10])
    XCTAssertEqual(chart.tips[2].text, "D4 · Sales 7")
    XCTAssertEqual(chart.dashed.count, 2)
    let view = try XCTUnwrap(graphic.viewport)
    XCTAssertEqual(view.shapes.count, graphic.shapes.count)
    let anchor = CGPoint(x: 500, y: 500)
    let zoomed = DengChartCamera().changed(view, factor: 2, anchor: anchor)
    XCTAssertEqual(zoomed.x(500), 500, accuracy: 0.001)
    let panned = zoomed.changed(view, factor: 1, anchor: anchor, shift: CGSize(width: 5000, height: 0))
    XCTAssertEqual(panned.x(view.left), CGFloat(view.left), accuracy: 0.001)
    XCTAssertEqual(panned.changed(view, factor: 100, anchor: anchor).scale, view.limit)
    let invalid = String(decoding: data, as: UTF8.self)
      .replacingOccurrences(of: "\"limit\":8", with: "\"limit\":99")
    XCTAssertThrowsError(try JSONDecoder().decode(DengUiItem.self, from: Data(invalid.utf8)))
    XCTAssertEqual(graphic.actions?.count, 5)
    XCTAssertEqual(try JSONDecoder().decode(DengUiGraphic.self,
      from: JSONEncoder().encode(graphic)), graphic)
    let edited = String(decoding: data, as: UTF8.self)
      .replacingOccurrences(of: "\"dashed\":[", with: "\"dashed\":[9999,")
    XCTAssertThrowsError(try JSONDecoder().decode(DengUiItem.self, from: Data(edited.utf8)))
  }

  func testGraphicsPreserveSeriesAndRejectInvalidShapes() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/driver/fixtures/graphics/__snapshot__/graphics.json")
    let data = try Data(contentsOf: url)
    let page = try JSONDecoder().decode(DengUiScreen.self, from: data)
    guard case .graphic(let area) = page.sections[0].items[0],
          case .graphic(let bars) = page.sections[1].items[0] else {
      return XCTFail("missing graphics")
    }
    XCTAssertEqual(area.values?.count, 14)
    XCTAssertEqual(area.shapes.last?.kind, .dot)
    XCTAssertEqual(area.shapes.last?.points, [CGPoint(x: 976, y: 82)])
    XCTAssertEqual(bars.values?.first, 10)
    XCTAssertEqual(bars.shapes.filter { $0.kind == .fill }.count, 13)
    XCTAssertEqual(try JSONDecoder().decode(DengUiScreen.self,
      from: JSONEncoder().encode(page)), page)
    let source = String(decoding: data, as: UTF8.self)
    XCTAssertNil(area.shapes.last?.square)
    let withSquare = source.replacingOccurrences(of: "\"kind\":\"dot\"", with: "\"kind\":\"dot\",\"square\":true")
    let marked = try JSONDecoder().decode(DengUiScreen.self, from: Data(withSquare.utf8))
    guard case .graphic(let plot) = marked.sections[0].items[0] else {
      return XCTFail("expected a graphic")
    }
    XCTAssertEqual(plot.shapes.last?.square, true)
    for key in ["\"kind\":\"stroke\"", "\"kind\":\"fill\""] {
      let invalid = source.replacingOccurrences(of: key, with: key + ",\"square\":true")
      XCTAssertNotEqual(invalid, source)
      XCTAssertThrowsError(try JSONDecoder().decode(DengUiScreen.self, from: Data(invalid.utf8)))
    }
    for bad in ["[1001,60]", "[-1,60]", "[1.5,60]", "[1,2,3]"] {
      let edited = source.replacingOccurrences(of: "[24,60]", with: bad)
      XCTAssertNotEqual(edited, source)
      XCTAssertThrowsError(try JSONDecoder().decode(DengUiScreen.self, from: Data(edited.utf8)))
    }
    let short = source.replacingOccurrences(of: "\"height\":144", with: "\"height\":48")
    for (key, bad) in [("\"size\":8", "\"size\":24"), ("\"opacity\":15", "\"opacity\":101"),
                       ("\"values\":[22", "\"values\":[2147483648")] {
      let edited = short.replacingOccurrences(of: key, with: bad)
      XCTAssertNotEqual(edited, short)
      XCTAssertThrowsError(try JSONDecoder().decode(DengUiScreen.self, from: Data(edited.utf8)))
    }
  }

  func testNavigationUsesTheMoonBitSectionExactlyOnce() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/driver/fixtures/navigation/__snapshot__/navigation.json")
    var page = try JSONDecoder().decode(DengUiScreen.self, from: Data(contentsOf: url))
    let nav = try XCTUnwrap(page.destinations)
    XCTAssertTrue(nav.rail)
    XCTAssertEqual(nav.spec.railWidth, 208)
    XCTAssertEqual(nav.spec.selected, "today")
    XCTAssertEqual(nav.buttons.map(\.id), ["today", "saved", "profile"])
    XCTAssertEqual(nav.buttons[1].icon?.sfSymbolName, "bookmark")
    func cards(_ screen: DengUiScreen) -> [String] {
      screen.groups(width: 816, scale: 1, reduceMotion: true).flatMap { $0.sections.map(\.id) }
    }
    XCTAssertEqual(cards(page), ["body"])
    page.navigation = .init(section: "routes", selected: "unknown", railWidth: 0)
    XCTAssertNil(page.destinations)
    XCTAssertEqual(cards(page), ["routes", "body"])
    page.navigation = .init(section: "routes", selected: "profile", railWidth: 0)
    XCTAssertEqual(page.destinations?.rail, false)
    XCTAssertEqual(cards(page), ["body"])
    page.navigation = nil
    XCTAssertEqual(cards(page), ["routes", "body"])
  }

  func testResponsiveGridMatchesMoonBit() throws {
    struct Sample: Decodable {
      let width: CGFloat
      let font_scale: CGFloat
      let reduce_motion: Bool
      let columns: Int
      let column_width: CGFloat
      let ms: Int
    }
    struct Fixture: Decodable {
      let page: DengUiScreen
      let cases: [Sample]
    }
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/__snapshot__/grid.json")
    let data = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    let style = try XCTUnwrap(data.page.style)
    XCTAssertFalse(data.cases.isEmpty)
    for item in data.cases {
      let groups = data.page.groups(width: item.width, scale: item.font_scale, reduceMotion: item.reduce_motion)
      XCTAssertEqual(groups.count, 2)
      let grid = try XCTUnwrap(groups.last)
      XCTAssertEqual(grid.columns, item.columns, "width \(item.width), scale \(item.font_scale)")
      XCTAssertEqual(grid.motion?.ms ?? 0, item.ms)
      let total = min(CGFloat(style.max_width), item.width) - CGFloat(style.inset * 2)
      let space = CGFloat(style.gap * (grid.columns - 1))
      XCTAssertEqual((total - space) / CGFloat(grid.columns), item.column_width, accuracy: 0.001)
    }
  }

  func testProgressMatchesMoonBitCountsAndRejectsInvalidRanges() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/driver/fixtures/progress/__snapshot__/progress.json")
    let page = try JSONDecoder().decode(DengUiScreen.self, from: Data(contentsOf: url))
    let items = page.sections[0].items
    XCTAssertEqual(items[0], .progress(id: "transfer", title: .literal("Photo upload"),
                                      label: .literal("25%"), completed: 1, total: 4))
    XCTAssertEqual(items[1], .progress(id: "queue", title: .literal("Library scan"),
                                      label: .literal("Preparing"), completed: nil, total: 100))
    for item in items.prefix(2) {
      let bytes = try JSONEncoder().encode(item)
      XCTAssertEqual(try JSONDecoder().decode(DengUiItem.self, from: bytes), item)
    }
    let data = try JSONEncoder().encode(items[0])
    var raw = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    for invalid: Any in [-1, 5, 1.5, "1"] {
      raw["completed"] = invalid
      let bytes = try JSONSerialization.data(withJSONObject: raw)
      XCTAssertThrowsError(try JSONDecoder().decode(DengUiItem.self, from: bytes))
    }
    raw["completed"] = nil
    let missing = try JSONSerialization.data(withJSONObject: raw)
    XCTAssertThrowsError(try JSONDecoder().decode(DengUiItem.self, from: missing))
  }

  func testModelSheetUsesTheCurrentDetailAndDismissesWithATypedEvent() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/driver/fixtures/__snapshot__/detail.json")
    var page = try JSONDecoder().decode(DengUiScreen.self, from: Data(contentsOf: url))
    XCTAssertEqual(page.requestedSheet, "detail-3")
    XCTAssertNil(page.inlineDetail)
    let splitURL = url.deletingLastPathComponent().appendingPathComponent("split.json")
    let split = try JSONDecoder().decode(DengUiScreen.self, from: Data(contentsOf: splitURL))
    XCTAssertEqual(split.inlineDetail, page.requestedSheet)
    XCTAssertEqual(split.presentation?.onDismiss, page.presentation?.onDismiss)
    XCTAssertEqual(split.sheetRows, page.sheetRows)
    XCTAssertEqual(page.sheetRows?["detail-3"], "lines")
    let event = try XCTUnwrap(page.dismissalEvent(for: "detail-3"))
    let wire = try JSONSerialization.jsonObject(with: Data(event.utf8)) as? NSDictionary
    XCTAssertEqual(wire, ["event": ["Close", 3]] as NSDictionary)
    XCTAssertNil(page.dismissalEvent(for: "detail-4"))
    page.presentation = .init(id: "detail-3", onDismiss: .object([:]))
    XCTAssertNil(page.requestedSheet)
  }

  func testMultilineEditsUseSeparateEventsAndValidatedLineBounds() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/driver/fixtures/navigation/__snapshot__/fields.json")
    let data = try Data(contentsOf: url)
    let page = try JSONDecoder().decode(DengUiScreen.self, from: data)
    let note = try XCTUnwrap(page.sections.last?.items.last)
    XCTAssertEqual(note.listIdentity, "text_area_note")
    guard case .textField("note", _, _, _, false, 2, 5, _, _, _, _, _) = note else { return XCTFail("Line bounds") }
    XCTAssertEqual(note.edit("山\r\n月🌙\r")?.eventJson, .object([
      "$dengui_input": .object(["id": .string("note"), "kind": .string("text_area"), "value": .string("山\n月🌙\n")])
    ]))
    let encoded = try JSONEncoder().encode(note)
    XCTAssertEqual(try JSONDecoder().decode(DengUiItem.self, from: encoded), note)
    var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    raw["disabled"] = true
    let locked = try JSONDecoder().decode(DengUiItem.self, from: JSONSerialization.data(withJSONObject: raw))
    XCTAssertNil(locked.edit("no"))
    for invalid in [1, 65, 3.5] {
      raw["max_lines"] = invalid
      let malformed = try JSONSerialization.data(withJSONObject: raw)
      XCTAssertThrowsError(try JSONDecoder().decode(DengUiItem.self, from: malformed))
    }
  }

  func testTextFieldsMatchMoonBitEvents() throws {
    struct Fixture: Decodable { let screen: DengUiScreen; let edit: JSONValue }
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/rows/__snapshot__/inventory.json")
    let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    let fields = fixture.screen.sections[0].items
    let query = try XCTUnwrap(fields.first { $0.listIdentity == "text_field_query" })
    let fixed = try XCTUnwrap(fields.first { $0.listIdentity == "text_field_fixed" })
    XCTAssertEqual(query.edit("月\r\n光🌙")?.eventJson, fixture.edit)
    XCTAssertNil(fixed.edit("change"))
    XCTAssertEqual(try JSONDecoder().decode(DengUiItem.self, from: JSONEncoder().encode(query)), query)
  }

  @MainActor
  func testReaderSubscriptionMatchesSnapshot() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../demos/reading/__snapshot__/journal.json")
    let fixture = try String(contentsOf: url, encoding: .utf8)
    let steps = (1...100).map { i in
      let screen = fixture.replacingOccurrences(of: "Reading journal", with: "Journal \(i)")
      return #"{"rev":\#(i),"changed":true,"slices":{"journal":\#(screen)},"effects":[],"pending_effects":0}"#
    }
    let subscribed = DengCore<JSONValue>(initial: .null)
    let snapshots = DengCore<JSONValue>(initial: .null)
    let box = subscribed.slice("journal", initial: DengUiScreen.empty)
    for step in steps.prefix(2) {
      subscribed.applyBridgeStepJSON(step)
      snapshots.applyStepJSON(step)
      XCTAssertEqual(subscribed.slices, snapshots.slices)
      XCTAssertEqual(box.value, snapshots.decodeSlice("journal", as: DengUiScreen.self))
    }
    XCTAssertEqual(box.value.title, .literal("Journal 2"))
    guard ProcessInfo.processInfo.environment["DENGUI_MEASURE_READER"] == "1" else { return }

    // Rotate the starting position, then compare the same steps with and
    // without the large-snapshot optimization. No bridge, UI or timed IO.
    var snapshot: DengUiScreen?
    func batch(_ observe: Bool, bridge: Bool) -> Double {
      let core = observe ? subscribed : snapshots
      let start = DispatchTime.now().uptimeNanoseconds
      for step in steps {
        if bridge { core.applyBridgeStepJSON(step) } else { core.applyStepJSON(step) }
        if !observe { snapshot = core.decodeSlice("journal", as: DengUiScreen.self) }
      }
      return Double(DispatchTime.now().uptimeNanoseconds - start) / Double(steps.count) / 1e6
    }
    for i in 0..<12 {
      var samples = [Double](repeating: 0, count: 4)
      for offset in 0..<4 {
        let j = (i + offset) % 4
        samples[j] = batch(j.isMultiple(of: 2), bridge: j >= 2)
      }
      XCTAssertEqual(subscribed.slices, snapshots.slices)
      XCTAssertEqual(snapshot, box.value)
      XCTAssertEqual(box.value.title, .literal("Journal 100"))
      print("Reader batch \(i) ms/update \(samples)")
    }
  }

  func testSectionChangesFollowMoonBitTimeline() throws {
    struct Sample: Decodable {
      let time: Double
      let ids, reveal: [String]
      let changed, animate: Bool
    }
    struct Timeline: Decodable {
      let motion: DengUiMotion
      let samples: [Sample]
    }
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/__snapshot__/row_motion.json")
    let timeline = try JSONDecoder().decode(Timeline.self, from: Data(contentsOf: url))
    let clock = DengRowChanges()
    var previous: [String]?
    for sample in timeline.samples {
      // SwiftUI transaction(value:) fires only for a change after mount.
      let changed = previous != nil && previous != sample.ids
      XCTAssertEqual(changed, sample.changed)
      let animate = changed && clock.shouldAnimate(sample.ids, motion: timeline.motion, now: sample.time)
      XCTAssertEqual(animate, sample.animate)
      XCTAssertEqual(animate ? sample.ids.filter { previous?.contains($0) != true } : [], sample.reveal)
      previous = sample.ids
    }
  }

  func testStructuralAnimationRestartsAfterQuietInterval() {
    let motion = DengUiMotion(ms: 180, curve: .EaseInOut, fade: true, rise: 0, scale: 97)
    let changes = DengRowChanges()
    XCTAssertTrue(changes.shouldAnimate(["one"], motion: motion, now: 0))
    XCTAssertFalse(changes.shouldAnimate(["two", "one"], motion: motion, now: 100))
    // Re-evaluating one transaction must neither restart it nor extend the burst.
    XCTAssertFalse(changes.shouldAnimate(["two", "one"], motion: motion, now: 190))
    XCTAssertTrue(changes.shouldAnimate(["one", "two"], motion: motion, now: 280))
    XCTAssertFalse(changes.shouldAnimate(["two"], motion: motion, now: 459))
    XCTAssertTrue(DengRowChanges().shouldAnimate(["two"], motion: motion, now: 460))
    XCTAssertFalse(changes.shouldAnimate(["two"], motion: nil, now: 461))
    XCTAssertTrue(changes.shouldAnimate(["one"], motion: motion, now: 462))
  }

  func testMoonBitMotionFrames() throws {
    struct Frame: Decodable { let opacity, offset_y, scale, progress: Double }
    struct Sample: Decodable { let elapsed: Double; let frame: Frame }
    struct Example: Decodable { let motion: DengUiMotion; let samples: [Sample]; let burst: Frame }
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/__snapshot__/motion.json")
    let cases = try JSONDecoder().decode([Example].self, from: Data(contentsOf: url))
    XCTAssertEqual(cases.count, 4)
    for example in cases {
      let motion = example.motion
      for sample in example.samples {
        let p = motion.shouldReveal(after: nil)
          ? motion.timing.value(at: sample.elapsed / Double(motion.ms)) : 1
        let frame = motion.transform(p)
        XCTAssertEqual(p, sample.frame.progress, accuracy: 0.001)
        XCTAssertEqual(frame.opacity, sample.frame.opacity, accuracy: 0.001)
        XCTAssertEqual(frame.y, sample.frame.offset_y, accuracy: 0.01)
        XCTAssertEqual(frame.scale, sample.frame.scale, accuracy: 0.001)
      }
      XCTAssertEqual(motion.shouldReveal(after: 100), example.burst.progress == 0)
      XCTAssertEqual(motion.shouldReveal(after: Double(motion.ms)), motion.ms > 0)
    }
  }

  @MainActor
  func testHistoryPageCache() async throws {
    struct Fixture: Decodable {
      let screen: DengUiScreen
      let source: DengRowDescriptor
    }
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../demos/reading/__snapshot__/history.json")
    let data = try Data(contentsOf: url)
    let fixture = try JSONDecoder().decode(Fixture.self, from: data)
    XCTAssertEqual(fixture.screen.sheetRows?["history"], "entries")
    XCTAssertNil(fixture.screen.rowSource)
    var screen = fixture.screen
    screen.rowSource = "catalog"
    let wire = try JSONEncoder().encode(screen)
    XCTAssertTrue(String(decoding: wire, as: UTF8.self).contains("\"row_source\":\"catalog\""))
    XCTAssertEqual(try JSONDecoder().decode(DengUiScreen.self, from: wire), screen)
    let root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    var page = try XCTUnwrap(root["page"] as? [String: Any])
    let source = fixture.source
    let cache = DengRowCache(key: "entries")
    var requests = 0
    func load(_ offset: Int, _ limit: Int, _ generation: Int) -> Data? {
      requests += 1
      return try? JSONSerialization.data(withJSONObject: page)
    }
    for i in 0..<16 {
      guard case .row(let id, _, _, _, _, _, _, _, let action?, _, _) = cache.row(i, in: source, load: load)
      else { return XCTFail("Missing row") }
      XCTAssertEqual(id, "entry-\(3000-i)")
      XCTAssertTrue(action.encodedEventString()?.contains("$dengui_row") == true)
    }
    XCTAssertNil(cache.row(-1, in: source, load: load))
    XCTAssertNil(cache.row(3000, in: source, load: load))
    XCTAssertEqual(requests, 1)
    XCTAssertNil(cache.row(16, in: source, load: load))
    let next = DengRowDescriptor(count: 3000, generation: 3)
    XCTAssertNil(cache.row(0, in: next, load: load))
    page["generation"] = 3
    // Outer metadata changed but the action references are stale.
    XCTAssertNil(cache.row(0, in: next, load: load))
    let rows = try XCTUnwrap(page["items"] as? [[String: Any]])
    let plain = rows.map { item in
      var copy = item
      copy["kind"] = "row"
      copy.removeValue(forKey: "action")
      return copy
    }
    page["items"] = plain
    XCTAssertNotNil(cache.row(0, in: next, load: load))
    XCTAssertEqual(requests, 5)
    page["offset"] = 2992
    XCTAssertNil(cache.row(2999, in: next, load: load))
    page["items"] = Array(plain.prefix(8))
    XCTAssertNotNil(cache.row(2999, in: next, load: load))
    page["items"] = Array(repeating: ["kind":"divider"], count: 16)
    page["offset"] = 16
    XCTAssertNil(cache.row(16, in: next, load: load))
    page["generation"] = 2
    page["offset"] = 0
    page["items"] = rows
    XCTAssertNil(DengRowCache(key: "different").row(0, in: source, load: load))
    page["items"] = Array(rows.reversed())
    XCTAssertNil(DengRowCache(key: "entries").row(0, in: source, load: load))
  }

  func testMoonBitJournalSnapshot() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../demos/reading/__snapshot__/journal.json")
    let screen = try JSONDecoder().decode(DengUiScreen.self, from: Data(contentsOf: root))
    XCTAssertEqual(screen.id, "journal")
    let style = try XCTUnwrap(screen.style)
    XCTAssertEqual(style.light.accent, 0x146253)
    XCTAssertEqual(style.motion_ms, 220)
    XCTAssertEqual(style.columns(width: 771, scale: 1), 1)
    XCTAssertEqual(style.columns(width: 772, scale: 1), 2)
    XCTAssertEqual(style.columns(width: 1024, scale: 1.5), 1)
    let wide = screen.groups(width: 1024, scale: 1, reduceMotion: false)
    XCTAssertEqual(wide.map(\.columns), [2, 1])
    XCTAssertEqual(wide.map { $0.sections.map(\.id) }, [["summary", "settings"], ["recent"]])
    XCTAssertEqual(wide.first?.motion?.rise, 6)
    XCTAssertEqual(wide.last?.motion?.scale, 97)
    XCTAssertEqual(wide.last?.motion?.curve, .EaseInOut)
    let compact = screen.groups(width: 1024, scale: 1.5, reduceMotion: true)
    XCTAssertEqual(compact.map(\.columns), [1, 1])
    XCTAssertTrue(compact.allSatisfy { $0.motion == nil })
    var invalid = screen
    invalid.layout = Array(screen.layout!.prefix(1))
    XCTAssertEqual(invalid.groups(width: 1024, scale: 1, reduceMotion: false)
      .flatMap { $0.sections.map(\.id) }, screen.sections.map(\.id))
    let items = screen.sections.flatMap(\.items)
    let options = items.compactMap { item -> [DengUiOption]? in
      guard case .picker("goal", _, _, _, let choices) = item else { return nil }
      return choices
    }
    let goal = try XCTUnwrap(options.first?.first?.action.encodedEventString())
    XCTAssertEqual(try JSONDecoder().decode(JSONValue.self, from: Data(goal.utf8)),
                   .object(["event": .array([.string("SetGoal"), .string("Twenty")])]))
    let sheet = try XCTUnwrap(screen.sheets.first)
    guard case .button(let reset) = sheet.sections.last?.items.last else {
      return XCTFail("Expected a reset button")
    }
    XCTAssertEqual(reset.action.eventJson, .object(["event": .string("Reset")]))
    XCTAssertEqual(reset.action.confirm?.destructive, true)
    XCTAssertTrue(reset.action.dismissSheet)
  }

  @MainActor
  func testConfirmationAppliesToAllControlsAndIsConsumedOnce() async {
    let plain = DengUiAction(eventJson: nil, openSheet: "details", dismissSheet: false, confirm: nil)
    let cfg = DengUiConfirm(title: .literal("Clear?"), body: nil, confirmLabel: .literal("Clear"),
                            cancelLabel: nil, destructive: true)
    let guarded = DengUiAction(eventJson: nil, openSheet: nil, dismissSheet: true, confirm: cfg)
    var gate = DengActionGate()
    XCTAssertEqual(gate.request(plain), plain)
    XCTAssertNil(gate.request(guarded))
    XCTAssertNil(gate.request(plain))
    XCTAssertEqual(gate.pending, guarded)
    gate.cancel()
    XCTAssertNil(gate.accept())
    XCTAssertNil(gate.request(guarded))
    XCTAssertEqual(gate.accept(), guarded)
    XCTAssertNil(gate.accept())
  }

  func testDecodesFullSemanticScreenWithConfirmAndSheet() throws {
    let raw = """
    {
      "id": "me_ui",
      "title": { "kind": "key", "key": "me.title", "args": {} },
      "title_mode": "large",
      "sections": [
        {
          "id": "account",
          "header": { "kind": "key", "key": "me.section_account", "args": {} },
          "footer": null,
          "items": [
            {
              "kind": "row",
              "id": "me_hero",
              "title": { "kind": "literal", "text": "Haolin" },
              "subtitle": { "kind": "literal", "text": "haolin@gmail.com" },
              "value": { "kind": "literal", "text": "#USER_HAOLIN" },
              "icon": "person",
              "tone": "default",
              "accessory": { "kind": "none" },
              "disabled": false,
              "action": null,
              "actions": []
            },
            {
              "kind": "row",
              "id": "diag",
              "title": { "kind": "key", "key": "me.diagnostics_cta", "args": {} },
              "subtitle": null,
              "value": { "kind": "key", "key": "me.local_store_ready", "args": { "version": "3" } },
              "icon": "wrench",
              "tone": "default",
              "accessory": { "kind": "chevron" },
              "disabled": false,
              "action": {
                "event_json": null,
                "open_sheet": "diagnostics",
                "dismiss_sheet": false,
                "confirm": null
              },
              "actions": []
            },
            {
              "kind": "button",
              "button": {
                "id": "sign_out",
                "label": { "kind": "key", "key": "me.sign_out", "args": {} },
                "icon": "sign_out",
                "role": "destructive",
                "disabled": false,
                "action": {
                  "event_json": { "type": "sign_out" },
                  "open_sheet": null,
                  "dismiss_sheet": false,
                  "confirm": {
                    "title": { "kind": "key", "key": "me.sign_out_confirm_title", "args": {} },
                    "body": { "kind": "key", "key": "me.sign_out_confirm_body", "args": {} },
                    "confirm_label": { "kind": "key", "key": "me.sign_out", "args": {} },
                    "cancel_label": { "kind": "key", "key": "app.cancel", "args": {} },
                    "destructive": true
                  }
                }
              }
            }
          ]
        }
      ],
      "sheets": [
        {
          "id": "diagnostics",
          "title": { "kind": "key", "key": "me.diagnostics_cta", "args": {} },
          "sections": [
            {
              "id": "diag_sec",
              "header": null,
              "footer": null,
              "items": [
                {
                  "kind": "row",
                  "id": "rt",
                  "title": { "kind": "key", "key": "me.label_realtime", "args": {} },
                  "subtitle": null,
                  "value": { "kind": "key", "key": "realtime.status_connected", "args": {} },
                  "icon": "shield",
                  "tone": "positive",
                  "accessory": { "kind": "none" },
                  "disabled": false,
                  "action": null,
                  "actions": []
                }
              ]
            }
          ]
        }
      ]
    }
    """
    let screen = try JSONDecoder().decode(DengUiScreen.self, from: Data(raw.utf8))
    XCTAssertEqual(screen.id, "me_ui")
    XCTAssertEqual(screen.titleMode, .large)
    XCTAssertEqual(screen.sheets.count, 1)

    let resolvedTitle = screen.title.resolve { key, args in
      if key == "me.local_store_ready" { return "v\(args["version"] ?? "")" }
      return "[\(key)]"
    }
    XCTAssertEqual(resolvedTitle, "[me.title]")
    XCTAssertEqual(DengUiIcon.signOut.sfSymbolName, "rectangle.portrait.and.arrow.right")

    if case .button(let signOutBtn) = screen.sections[0].items[2] {
      XCTAssertEqual(signOutBtn.role, .destructive)
      XCTAssertEqual(signOutBtn.action.confirm?.destructive, true)
      XCTAssertEqual(signOutBtn.action.encodedEventString(), "{\"type\":\"sign_out\"}")
    } else {
      XCTFail("Expected destructive sign_out button")
    }
  }

  func testUnifiedSvgAndAssetIconsDecodeValidateAndBuildPath() throws {
    let svgIcon = try JSONDecoder().decode(
      DengUiIcon.self,
      from: Data("\"svg:M3 13h4l3-7 4 14 3-7h4\"".utf8)
    )
    XCTAssertEqual(svgIcon, .svg("M3 13h4l3-7 4 14 3-7h4"))
    let encodedSvg = try JSONEncoder().encode(svgIcon)
    XCTAssertEqual(String(data: encodedSvg, encoding: .utf8), "\"svg:M3 13h4l3-7 4 14 3-7h4\"")

    let builtPath = DengSvgPathShape(pathData: "M3 13h4l3-7 4 14 3-7h4")
      .path(in: CGRect(x: 0, y: 0, width: 24, height: 24))
    XCTAssertFalse(builtPath.isEmpty)

    let assetIcon = try JSONDecoder().decode(
      DengUiIcon.self,
      from: Data("\"asset:icons/pulse.png\"".utf8)
    )
    XCTAssertEqual(assetIcon, .asset("icons/pulse.png"))

    for bad in ["\"unknown\"", "\"svg:\"", "\"svg:<script>\"", "\"svg:123\"", "\"asset:../bad.png\"", "\"asset:/abs.png\""] {
      XCTAssertThrowsError(try JSONDecoder().decode(DengUiIcon.self, from: Data(bad.utf8)))
    }
  }

  func testExpressiveControlsRefreshAndNodesDecodeAndEmitInputs() throws {
    let sliderJSON = """
    {"kind":"slider","id":"vol","title":{"kind":"literal","text":"Volume"},"value":0.5,"min":0,"max":1,"step":0.25,"label":null,"disabled":false}
    """
    let slider = try JSONDecoder().decode(DengUiItem.self, from: Data(sliderJSON.utf8))
    XCTAssertEqual(slider.listIdentity, "slider_vol")
    XCTAssertEqual(slider.sliderEdit(0.75)?.eventJson, .object([
      "$dengui_input": .object(["id": .string("vol"), "kind": .string("slider"), "value": .number(0.75)])
    ]))
    XCTAssertEqual(slider.sliderEdit(2.0)?.eventJson, .object([
      "$dengui_input": .object(["id": .string("vol"), "kind": .string("slider"), "value": .number(1.0)])
    ]))

    let dateJSON = """
    {"kind":"date_picker","id":"due","title":{"kind":"literal","text":"Due"},"value":"2026-12-16","mode":"date","min":"2026-01-01","max":"2027-01-01","disabled":false}
    """
    let picker = try JSONDecoder().decode(DengUiItem.self, from: Data(dateJSON.utf8))
    XCTAssertEqual(picker.listIdentity, "date_picker_due")
    XCTAssertEqual(picker.dateEdit("2026-12-25")?.eventJson, .object([
      "$dengui_input": .object(["id": .string("due"), "kind": .string("date"), "value": .string("2026-12-25")])
    ]))
    XCTAssertNil(picker.dateEdit("not-a-date"))

    let menuJSON = """
    {"kind":"menu","id":"more","title":{"kind":"literal","text":"More"},"icon":"sparkles","disabled":false,"actions":[{"id":"pin","label":{"kind":"literal","text":"Pin"},"icon":null,"role":"plain","disabled":false,"action":{"event_json":{"event":"Pin"},"open_sheet":null,"dismiss_sheet":false,"confirm":null}}]}
    """
    let menu = try JSONDecoder().decode(DengUiItem.self, from: Data(menuJSON.utf8))
    XCTAssertEqual(menu.listIdentity, "menu_more")

    let nodeJSON = """
    {"kind":"wrap","slot":-1,"children":[{"kind":"scroll","slot":-1,"children":[{"kind":"image","slot":0,"children":[],"gap":0,"run_gap":0,"align":"stretch","axis":"","below":0,"weight":2,"typography":null,"image":{"src":"https://example.com/cover.jpg","dark":"https://example.com/cover.jpg","fit":"cover","ratio":1.5},"control":null,"caption":null,"modifiers":[{"kind":"padding","top":4,"trailing":8,"bottom":4,"leading":8},{"kind":"clip_rounded","radius":12},{"kind":"shadow","elevation":2}]}],"gap":0,"run_gap":0,"align":"stretch","axis":"horizontal","below":0,"weight":1,"typography":null,"image":null,"control":null,"caption":null,"modifiers":[{"kind":"size","width":200}]}],"gap":8,"run_gap":12,"align":"center","axis":"","below":0,"weight":0,"typography":null,"image":null,"control":null,"caption":null}
    """
    let node = try JSONDecoder().decode(DengNode.self, from: Data(nodeJSON.utf8))
    let items: [DengUiItem] = [
      .row(id: "img", title: .literal("Cover"), subtitle: nil, value: nil, icon: nil, tone: .default)
    ]
    XCTAssertTrue(node.valid(for: items))
    XCTAssertEqual(node.run_gap, 12)
    XCTAssertEqual(node.children[0].axis, "horizontal")
    XCTAssertEqual(node.children[0].children[0].modifiers?.first(where: { $0.kind == "shadow" })?.elevation, 2)
    XCTAssertEqual(node.children[0].children[0].weight, 2)
  }

  private func makePatchTestScreenJSON(extra: Bool = false) -> JSONValue {
    var mainItems: [JSONValue] = [
      .object([
        "kind": .string("row"),
        "id": .string("status"),
        "title": .object(["kind": .string("literal"), "text": .string("Idle")]),
        "subtitle": .object(["kind": .string("literal"), "text": .string("Waiting")]),
        "value": .object(["kind": .string("literal"), "text": .string("0")]),
        "icon": .null,
        "tone": .string("default"),
        "accessory": .object(["kind": .string("none")]),
        "disabled": .bool(false),
        "action": .null,
        "actions": .array([]),
      ]),
      .object([
        "kind": .string("slider"),
        "id": .string("vol"),
        "title": .object(["kind": .string("literal"), "text": .string("Volume")]),
        "value": .number(0.25),
        "min": .number(0),
        "max": .number(1),
        "step": .number(0.05),
        "label": .object(["kind": .string("literal"), "text": .string("25%")]),
        "disabled": .bool(false),
      ]),
      .object([
        "kind": .string("text_field"),
        "id": .string("query"),
        "title": .object(["kind": .string("literal"), "text": .string("Search")]),
        "value": .string("ab"),
        "placeholder": .object(["kind": .string("literal"), "text": .string("")]),
        "disabled": .bool(false),
      ]),
      .object([
        "kind": .string("date_picker"),
        "id": .string("due"),
        "title": .object(["kind": .string("literal"), "text": .string("Due")]),
        "value": .string("2026-12-16"),
        "mode": .string("date"),
        "min": .null,
        "max": .null,
        "disabled": .bool(false),
      ]),
      .object([
        "kind": .string("toggle"),
        "id": .string("alerts"),
        "title": .object(["kind": .string("literal"), "text": .string("Alerts")]),
        "subtitle": .null,
        "checked": .bool(false),
        "action": .object([
          "event_json": .object(["event": .string("toggle")]),
          "open_sheet": .null,
          "dismiss_sheet": .bool(false),
          "confirm": .null,
        ]),
      ]),
      .object([
        "kind": .string("progress"),
        "id": .string("sync"),
        "title": .object(["kind": .string("literal"), "text": .string("Sync")]),
        "completed": .number(2),
        "total": .number(10),
        "label": .object(["kind": .string("literal"), "text": .string("20%")]),
      ]),
    ]
    if extra {
      mainItems.append(.object([
        "kind": .string("row"),
        "id": .string("extra"),
        "title": .object(["kind": .string("literal"), "text": .string("Extra")]),
        "subtitle": .null,
        "value": .null,
        "icon": .null,
        "tone": .string("default"),
        "accessory": .object(["kind": .string("none")]),
        "disabled": .bool(false),
        "action": .null,
        "actions": .array([]),
      ]))
    }
    return .object([
      "id": .string("home"),
      "title": .object(["kind": .string("literal"), "text": .string("Home")]),
      "title_mode": .string("large"),
      "sections": .array([
        .object([
          "id": .string("main"),
          "header": .null,
          "footer": .null,
          "items": .array(mainItems),
        ]),
      ]),
      "sheets": .array([]),
    ])
  }

  @MainActor
  func testScreenBoxValuesPatchDoesNotFireObjectWillChangeAndUpdatesSlots() {
    let box = DengScreenBox()
    var screenChanges = 0
    let cancellable = box.objectWillChange.sink { _ in
      screenChanges += 1
    }
    defer { cancellable.cancel() }

    box.apply(rawSlice: makePatchTestScreenJSON())
    XCTAssertEqual(screenChanges, 1)
    XCTAssertEqual(box.slots.titleCell.title, .literal("Home"))
    XCTAssertEqual(box.slots.cell(for: "vol").numberValue, 0.25)

    // Value-only patch updates leaf Observable cells without firing DengScreenBox.objectWillChange
    let patch: JSONValue = .object([
      "$values": .object([
        "$title": .string("Home *"),
        "status": .string("Done"),
        "status.$subtitle": .null,
        "status.$value": .string("2"),
        "vol": .number(0.75),
        "vol.$label": .null,
        "query": .string("xyz"),
        "due": .string("2026-12-20"),
        "alerts": .bool(true),
        "sync": .object(["completed": .number(5), "label": .string("50%")]),
      ]),
    ])
    box.apply(rawSlice: patch)

    XCTAssertEqual(screenChanges, 1)
    XCTAssertEqual(box.slots.titleCell.title, .literal("Home *"))
    XCTAssertEqual(box.slots.cell(for: "status").title, .literal("Done"))
    XCTAssertNil(box.slots.cell(for: "status").subtitle)
    XCTAssertEqual(box.slots.cell(for: "status").valueText, .literal("2"))
    XCTAssertEqual(box.slots.cell(for: "vol").numberValue, 0.75)
    XCTAssertNil(box.slots.cell(for: "vol").labelText)
    XCTAssertEqual(box.slots.cell(for: "query").stringValue, "xyz")
    XCTAssertEqual(box.slots.cell(for: "due").stringValue, "2026-12-20")
    XCTAssertEqual(box.slots.cell(for: "alerts").boolValue, true)
    XCTAssertEqual(box.slots.cell(for: "sync").progressCompleted, 5)
    XCTAssertEqual(box.slots.cell(for: "sync").progressLabel, .literal("50%"))
    XCTAssertEqual(box.currentScreen.title, .literal("Home *"))

    // Structural change fires objectWillChange and updates screen
    box.apply(rawSlice: makePatchTestScreenJSON(extra: true))
    XCTAssertEqual(screenChanges, 2)
    XCTAssertEqual(box.screen.sections[0].items.count, 7)
  }

  @MainActor
  func testUnsyncedSlotCellPreservesFallbackWhilePatchedNullClearsIt() {
    let box = DengScreenBox()
    box.apply(rawSlice: makePatchTestScreenJSON())

    // Synced screen rows/controls record explicit slot presence.
    let syncedRow = box.slots.cell(for: "status")
    XCTAssertTrue(syncedRow.hasSubtitle)
    XCTAssertTrue(syncedRow.hasValueText)
    XCTAssertEqual(syncedRow.subtitle, .literal("Waiting"))
    XCTAssertEqual(syncedRow.valueText, .literal("0"))
    XCTAssertTrue(box.slots.cell(for: "vol").hasLabelText)
    XCTAssertTrue(box.slots.cell(for: "sync").hasProgressCompleted)

    // Unsynced IDs (e.g. paged rows like entry-2997) must leave has* false so fallback text renders.
    let pagedCell = box.slots.cell(for: "entry-2997")
    XCTAssertFalse(pagedCell.hasSubtitle)
    XCTAssertFalse(pagedCell.hasValueText)
    XCTAssertFalse(pagedCell.hasLabelText)
    XCTAssertFalse(pagedCell.hasProgressCompleted)

    // Explicit null $values patches keep has* true so cleared optional fields override fallbacks.
    box.apply(rawSlice: .object([
      "$values": .object([
        "status.$subtitle": .null,
        "status.$value": .null,
        "vol.$label": .null,
        "sync": .object(["completed": .null, "label": .string("Preparing")]),
      ]),
    ]))
    XCTAssertTrue(syncedRow.hasSubtitle)
    XCTAssertNil(syncedRow.subtitle)
    XCTAssertTrue(syncedRow.hasValueText)
    XCTAssertNil(syncedRow.valueText)
    XCTAssertTrue(box.slots.cell(for: "vol").hasLabelText)
    XCTAssertNil(box.slots.cell(for: "vol").labelText)
    XCTAssertTrue(box.slots.cell(for: "sync").hasProgressCompleted)
    XCTAssertNil(box.slots.cell(for: "sync").progressCompleted)

    box.slots.reset()
    XCTAssertFalse(syncedRow.hasSubtitle)
    XCTAssertFalse(syncedRow.hasValueText)
    XCTAssertFalse(box.slots.cell(for: "vol").hasLabelText)
    XCTAssertFalse(box.slots.cell(for: "sync").hasProgressCompleted)
  }

  func testApplyingValuesPatchUpdatesAllSlotTypes() throws {
    let data = try JSONEncoder().encode(makePatchTestScreenJSON())
    let base = try JSONDecoder().decode(DengUiScreen.self, from: data)
    let patched = base.applyingValuesPatch([
      "$title": .object(["kind": .string("key"), "key": .string("nav.home"), "args": .object([:])]),
      "status": .string("Running"),
      "status.$subtitle": .string("Step 2"),
      "status.$value": .null,
      "vol": .number(0.9),
      "vol.$label": .string("90%"),
      "query": .string("abc"),
      "due": .string("2026-12-31"),
      "alerts": .bool(true),
      "sync": .object(["completed": .number(8), "label": .string("80%")]),
    ])
    XCTAssertEqual(patched.title, .key("nav.home", [:]))
    XCTAssertEqual(
      patched.sections[0].items[0],
      .row(id: "status", title: .literal("Running"), subtitle: .literal("Step 2"), value: nil, icon: nil, tone: .default)
    )
    if case .slider(_, _, let val, _, _, _, let lbl, _) = patched.sections[0].items[1] {
      XCTAssertEqual(val, 0.9)
      XCTAssertEqual(lbl, .literal("90%"))
    } else {
      XCTFail("expected slider")
    }
    if case .textField(_, _, let val, _, _, _, _, _, _, _, _, _) = patched.sections[0].items[2] {
      XCTAssertEqual(val, "abc")
    } else {
      XCTFail("expected textField")
    }
    if case .datePicker(_, _, let val, _, _, _, _) = patched.sections[0].items[3] {
      XCTAssertEqual(val, "2026-12-31")
    } else {
      XCTFail("expected datePicker")
    }
    if case .toggle(_, _, _, let checked, _) = patched.sections[0].items[4] {
      XCTAssertTrue(checked)
    } else {
      XCTFail("expected toggle")
    }
    if case .progress(_, _, let lbl, let completed, _) = patched.sections[0].items[5] {
      XCTAssertEqual(completed, 8)
      XCTAssertEqual(lbl, .literal("80%"))
    } else {
      XCTFail("expected progress")
    }
  }

  @MainActor
  func testSliderThrottleCoalesces120HzAndFlushesFinalValue() async {
    var clock: TimeInterval = 0
    var sent: [(TimeInterval, Double)] = []
    let throttle = DengSliderThrottle(intervalSeconds: 0.032, now: { clock }) { value in
      sent.append((clock, value))
    }

    throttle.onInput(0.1)
    XCTAssertEqual(sent.map(\.1), [0.1])

    clock = 0.008
    throttle.onInput(0.2)
    clock = 0.016
    throttle.onInput(0.3)
    clock = 0.024
    throttle.onInput(0.4)
    XCTAssertEqual(sent.count, 1)

    clock = 0.040
    let deadline = Date().addingTimeInterval(2.0)
    while sent.count < 2 && Date() < deadline {
      try? await Task.sleep(nanoseconds: 10_000_000)
    }
    XCTAssertEqual(sent.map(\.1), [0.1, 0.4])

    throttle.onInput(0.5)
    throttle.flush(0.95)
    XCTAssertEqual(sent.last?.1, 0.95)
  }

  private struct TelemetrySlice: Decodable, Equatable, Sendable {
    let fps: Int
  }

  @MainActor
  func testDengCoreCustomViewSliceSubscribesIndependently() throws {
    let core = DengCore<JSONValue>(initial: .null)
    let box = DengScreenBox()
    core.observeScreen(key: "main", owner: box) { [weak box] raw in
      box?.apply(rawSlice: raw)
    }
    let telemetry = core.slice("telemetry", initial: TelemetrySlice(fps: 0))

    var screenChanges = 0
    let cancellable = box.objectWillChange.sink { _ in screenChanges += 1 }
    defer { cancellable.cancel() }

    let fullData = try JSONEncoder().encode(makePatchTestScreenJSON())
    let fullStr = String(data: fullData, encoding: .utf8)!
    core.applyStepJSON("""
    {"rev":1,"view_model":{},"changed":true,"pending_effects":0,"changed_slices":["main","telemetry"],"slices":{"main":\(fullStr),"telemetry":{"fps":60}},"effects":[]}
    """)
    XCTAssertEqual(screenChanges, 1)
    XCTAssertEqual(telemetry.value, TelemetrySlice(fps: 60))

    // Telemetry-only step does not touch main screen box
    core.applyStepJSON("""
    {"rev":2,"changed":false,"pending_effects":0,"changed_slices":["telemetry"],"slices":{"telemetry":{"fps":120}},"effects":[]}
    """)
    XCTAssertEqual(screenChanges, 1)
    XCTAssertEqual(telemetry.value, TelemetrySlice(fps: 120))

    // $values step on main merges into core.slices["main"] for late observers while keeping screenChanges == 1
    var during: SliceBox<DengUiScreen>?
    let revision = core.$rev.dropFirst().sink { _ in
      during = core.slice("main", initial: DengUiScreen.empty)
      XCTAssertEqual(during?.value.title, .literal("Home *"))
    }
    defer { revision.cancel() }
    core.applyStepJSON("""
    {"rev":3,"changed":false,"pending_effects":0,"changed_slices":["main"],"slices":{"main":{"$values":{"$title":"Home *","vol":0.8}}},"effects":[]}
    """)
    XCTAssertEqual(screenChanges, 1)
    XCTAssertEqual(box.slots.titleCell.title, .literal("Home *"))
    let lateMain = core.slice("main", initial: DengUiScreen.empty)
    XCTAssertEqual(lateMain.value.title, .literal("Home *"))
  }

  func testCompositionDecodesAndValidatesGradientsAndMaterials() throws {
    let validJSON = """
    {"kind":"column","slot":-1,"children":[{"kind":"text","slot":0,"children":[],"gap":0,"run_gap":0,"align":"stretch","axis":"","below":0,"weight":0,"typography":{"size":24,"weight":700,"line_height":1.3,"tracking":0,"color":null,"gradient":{"kind":"radial","angle":0,"cx":30,"cy":40,"stops":[{"position":0,"paint":{"light":16777215,"dark":15793151,"opacity":100}},{"position":100,"paint":{"light":8246268,"dark":3714559,"opacity":100}}]},"heading":2},"modifiers":[{"kind":"material","material":"thin"}]}],"gap":8,"run_gap":0,"align":"stretch","axis":"","below":0,"weight":0,"typography":null,"image":null,"control":null,"caption":null,"modifiers":[{"kind":"padding","top":12,"trailing":16,"bottom":12,"leading":16},{"kind":"clip_rounded","radius":16},{"kind":"shadow","elevation":2},{"kind":"material","material":"regular"},{"kind":"gradient","gradient":{"kind":"linear","angle":135,"cx":50,"cy":50,"stops":[{"position":0,"paint":{"light":1013614,"dark":1265226,"opacity":92}},{"position":100,"paint":{"light":1920728,"dark":1981066,"opacity":88}}]}}]}
    """
    let node = try JSONDecoder().decode(DengNode.self, from: Data(validJSON.utf8))
    let items: [DengUiItem] = [
      .row(id: "hero", title: .literal("Studio"), subtitle: nil, value: nil, icon: nil, tone: .default),
    ]
    XCTAssertTrue(node.valid(for: items))
    XCTAssertEqual(node.modifiers?.first(where: { $0.kind == "material" })?.material, "regular")
    XCTAssertEqual(node.modifiers?.first(where: { $0.kind == "gradient" })?.gradient?.kind, "linear")
    XCTAssertEqual(node.modifiers?.first(where: { $0.kind == "gradient" })?.gradient?.angle, 135)
    XCTAssertEqual(node.children[0].modifiers?.first(where: { $0.kind == "material" })?.material, "thin")
    XCTAssertEqual(node.children[0].typography?.gradient?.kind, "radial")

    let invalidMaterialJSON = validJSON.replacingOccurrences(of: "\"regular\"", with: "\"frosted\"")
    let badMaterial = try JSONDecoder().decode(DengNode.self, from: Data(invalidMaterialJSON.utf8))
    XCTAssertFalse(badMaterial.valid(for: items))

    let singleStopJSON = """
    {"kind":"column","slot":-1,"children":[],"gap":0,"run_gap":0,"align":"stretch","axis":"","below":0,"weight":0,"modifiers":[{"kind":"gradient","gradient":{"kind":"linear","angle":90,"cx":50,"cy":50,"stops":[{"position":0,"paint":{"light":0,"dark":0,"opacity":100}}]}}]}
    """
    let singleStop = try JSONDecoder().decode(DengNode.self, from: Data(singleStopJSON.utf8))
    XCTAssertFalse(singleStop.valid(for: []))
  }

  func testCustomSlotAndToastDecodeValidateAndSurviveValuesPatch() throws {
    let customJSON = """
    {"kind":"custom","slot":0,"children":[],"gap":0,"run_gap":0,"align":"stretch","axis":"","below":0,"weight":0,"custom":{"id":"waveform","slice":"telemetry","ratio":1.8},"modifiers":[{"kind":"clip_rounded","radius":12}]}
    """
    let customNode = try JSONDecoder().decode(DengNode.self, from: Data(customJSON.utf8))
    let items: [DengUiItem] = [
      .row(id: "waveform", title: .literal("Waveform fallback"), subtitle: nil, value: nil, icon: nil, tone: .default),
    ]
    XCTAssertTrue(customNode.valid(for: items))
    XCTAssertEqual(customNode.custom?.id, "waveform")
    XCTAssertEqual(customNode.custom?.slice, "telemetry")
    XCTAssertEqual(customNode.custom?.ratio, 1.8)

    let badCustom = try JSONDecoder().decode(
      DengNode.self,
      from: Data(customJSON.replacingOccurrences(of: "\"waveform\"", with: "\"bad/id\"").utf8)
    )
    XCTAssertFalse(badCustom.valid(for: items))

    let screenJSON = """
    {
      "id": "home",
      "title": {"kind": "literal", "text": "Home"},
      "title_mode": "large",
      "sections": [],
      "sheets": [],
      "toast": {
        "id": "t-1",
        "message": {"kind": "literal", "text": "Saved preset"},
        "tone": "positive",
        "duration_ms": 2500,
        "action": {
          "id": "undo",
          "label": {"kind": "literal", "text": "Undo"},
          "icon": null,
          "role": "secondary",
          "disabled": false,
          "action": {"event_json": {"event": "Undo"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null}
        },
        "on_dismiss": {"event_json": {"event": "DismissToast"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null}
      }
    }
    """
    let screen = try JSONDecoder().decode(DengUiScreen.self, from: Data(screenJSON.utf8))
    XCTAssertEqual(screen.toast?.id, "t-1")
    XCTAssertEqual(screen.toast?.tone, .positive)
    XCTAssertEqual(screen.toast?.durationMs, 2500)
    XCTAssertEqual(screen.toast?.action?.id, "undo")
    let patched = screen.applyingValuesPatch(["$title": .string("Home *")])
    XCTAssertEqual(patched.toast?.id, "t-1")
    XCTAssertEqual(patched.title, .literal("Home *"))
  }

  @MainActor
  func testSearchFocusAndShortcutsDecodeValidateAndDeduplicate() throws {
    let screenJSON = """
    {
      "id": "studio",
      "title": {"kind": "literal", "text": "Studio"},
      "title_mode": "large",
      "sections": [],
      "sheets": [],
      "search": {
        "id": "channel-search",
        "value": "gpu",
        "placeholder": {"kind": "literal", "text": "Search channels"},
        "disabled": false,
        "on_submit": {"event_json": {"event": "SubmitSearch"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null}
      },
      "focus": {
        "id": "channel-search",
        "seq": 1
      },
      "shortcuts": [
        {
          "id": "sc-search",
          "key": "k",
          "modifiers": ["primary"],
          "label": {"kind": "literal", "text": "Focus Search"},
          "action": {"event_json": {"event": "FocusSearch"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null},
          "allow_in_input": true
        },
        {
          "id": "sc-slash",
          "key": "slash",
          "modifiers": ["shift"],
          "label": null,
          "action": {"event_json": {"event": "QuickFind"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null},
          "allow_in_input": false
        }
      ]
    }
    """
    let screen = try JSONDecoder().decode(DengUiScreen.self, from: Data(screenJSON.utf8))
    XCTAssertEqual(screen.search?.id, "channel-search")
    XCTAssertEqual(screen.search?.value, "gpu")
    XCTAssertEqual(screen.focus, DengUiFocus(id: "channel-search", seq: 1))
    XCTAssertEqual(screen.shortcuts.count, 2)
    XCTAssertEqual(screen.shortcuts[0].modifiers, [.primary])
    XCTAssertEqual(screen.shortcuts[1].key, "slash")

    // $values patch preserves search, focus, and shortcuts.
    let patched = screen.applyingValuesPatch(["$title": .string("Studio *")])
    XCTAssertEqual(patched.search, screen.search)
    XCTAssertEqual(patched.focus, screen.focus)
    XCTAssertEqual(patched.shortcuts, screen.shortcuts)

    // DengUiSearch.edit accepts single-line and rejects multiline.
    let editAct = screen.search?.edit("audio")
    XCTAssertNotNil(editAct)
    XCTAssertNil(screen.search?.edit("line1\nline2"))

    // Reject invalid search, focus, and shortcuts payloads.
    XCTAssertThrowsError(
      try JSONDecoder().decode(DengUiSearch.self, from: Data("""
      {"id":"$bad","value":"","placeholder":null,"disabled":false,"on_submit":null}
      """.utf8))
    )
    XCTAssertThrowsError(
      try JSONDecoder().decode(DengUiFocus.self, from: Data("""
      {"id":"f","seq":0}
      """.utf8))
    )
    XCTAssertThrowsError(
      try JSONDecoder().decode(DengUiShortcut.self, from: Data("""
      {"id":"sc","key":"f13","modifiers":["primary"],"label":null,"action":{"event_json":{"event":"X"},"open_sheet":null,"dismiss_sheet":false,"confirm":null},"allow_in_input":false}
      """.utf8))
    )
    XCTAssertThrowsError(
      try JSONDecoder().decode(DengUiShortcut.self, from: Data("""
      {"id":"sc","key":"k","modifiers":["primary","primary"],"label":null,"action":{"event_json":{"event":"X"},"open_sheet":null,"dismiss_sheet":false,"confirm":null},"allow_in_input":false}
      """.utf8))
    )

    // DengFocusRelay triggers once per (id, seq), skips re-renders, and re-triggers on incremented seq.
    let relay = DengFocusRelay()
    relay.request(DengUiFocus(id: "channel-search", seq: 1))
    XCTAssertTrue(relay.consumeIfMatching("channel-search"))
    XCTAssertFalse(relay.consumeIfMatching("channel-search"))
    relay.request(DengUiFocus(id: "channel-search", seq: 1))
    XCTAssertFalse(relay.consumeIfMatching("channel-search"))
    relay.request(DengUiFocus(id: "channel-search", seq: 2))
    XCTAssertTrue(relay.consumeIfMatching("channel-search"))
    XCTAssertFalse(relay.isAnyInputFocused)
    relay.setFocused("channel-search", true)
    XCTAssertTrue(relay.isAnyInputFocused)
    relay.setFocused("channel-search", false)
    XCTAssertFalse(relay.isAnyInputFocused)
  }

  @MainActor func testEnhancedTextFieldAndSearchPickerDecodeValidateAndPatchSlots() throws {
    let raw = """
    {
      "id": "signup",
      "title": {"kind": "literal", "text": "Sign up"},
      "title_mode": "large",
      "sections": [
        {
          "id": "account",
          "header": null,
          "footer": null,
          "items": [
            {
              "kind": "text_field",
              "id": "email",
              "title": {"kind": "literal", "text": "Email"},
              "value": "bad",
              "placeholder": {"kind": "literal", "text": "you@example.com"},
              "disabled": false,
              "keyboard": "email",
              "submit_label": "next",
              "on_submit": {"event_json": {"event": "FocusPassword"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null},
              "error": {"kind": "literal", "text": "Invalid email"}
            },
            {
              "kind": "text_field",
              "id": "password",
              "title": {"kind": "literal", "text": "Password"},
              "value": "pw",
              "placeholder": null,
              "disabled": false,
              "secure": true,
              "submit_label": "go"
            },
            {
              "kind": "text_area",
              "id": "bio",
              "title": {"kind": "literal", "text": "Bio"},
              "value": "a\\nb",
              "placeholder": null,
              "disabled": false,
              "min_lines": 2,
              "max_lines": 4,
              "error": {"kind": "literal", "text": "Too long"}
            },
            {
              "kind": "search_picker",
              "id": "country",
              "title": {"kind": "literal", "text": "Country"},
              "selected": "fr",
              "placeholder": {"kind": "literal", "text": "Search countries"},
              "clearable": true,
              "disabled": false,
              "options": [
                {"value": "cn", "label": {"kind": "literal", "text": "China"}, "detail": {"kind": "literal", "text": "+86"}},
                {"value": "fr", "label": {"kind": "literal", "text": "France"}, "detail": {"kind": "literal", "text": "+33"}},
                {"value": "jp", "label": {"kind": "literal", "text": "Japan"}, "detail": {"kind": "literal", "text": "+81"}, "icon": "globe"}
              ]
            }
          ]
        }
      ],
      "sheets": []
    }
    """
    let screen = try JSONDecoder().decode(DengUiScreen.self, from: Data(raw.utf8))
    let roundTripped = try JSONDecoder().decode(DengUiScreen.self, from: JSONEncoder().encode(screen))
    XCTAssertEqual(screen, roundTripped)

    guard case .searchPicker(_, _, let sel, let opts, _, true, false) = screen.sections[0].items[3] else {
      return XCTFail("Expected searchPicker")
    }
    XCTAssertEqual(sel, "fr")
    XCTAssertEqual(opts.count, 3)
    XCTAssertNotNil(screen.sections[0].items[3].choiceEdit("jp"))
    XCTAssertNotNil(screen.sections[0].items[3].choiceEdit(""))
    XCTAssertNil(screen.sections[0].items[3].choiceEdit("zz"))

    let baseJSON = try JSONDecoder().decode(JSONValue.self, from: Data(raw.utf8))
    var merged = baseJSON
    var expected = screen
    let patches: [[String: JSONValue]] = [
      ["email.$error": .null, "country": .string("jp")],
      ["email.$error": .string("Taken"), "country": .null],
    ]
    for patch in patches {
      merged = DengCore<JSONValue>.applyingValuesPatchJSON(patch, to: merged)
      expected = expected.applyingValuesPatch(patch)
      let decoded = try JSONDecoder().decode(DengUiScreen.self, from: JSONEncoder().encode(merged))
      XCTAssertEqual(decoded, expected)
    }

    let box = DengScreenBox(initial: screen)
    var fired = false
    let cancellable = box.objectWillChange.sink { _ in fired = true }
    defer { cancellable.cancel() }

    box.apply(rawSlice: .object([
      "$values": .object([
        "email": .string("a@b.co"),
        "email.$error": .null,
        "country": .string("jp")
      ])
    ]))
    XCTAssertFalse(fired)
    XCTAssertEqual(box.slots.cell(for: "email").stringValue, "a@b.co")
    XCTAssertTrue(box.slots.cell(for: "email").hasErrorText)
    XCTAssertNil(box.slots.cell(for: "email").errorText)
    XCTAssertEqual(box.slots.cell(for: "country").choiceValue, "jp")

    box.apply(rawSlice: .object([
      "$values": .object([
        "email.$error": .string("Taken"),
        "country": .null
      ])
    ]))
    XCTAssertFalse(fired)
    XCTAssertEqual(box.slots.cell(for: "email").errorText, .literal("Taken"))
    XCTAssertTrue(box.slots.cell(for: "country").hasChoiceValue)
    XCTAssertNil(box.slots.cell(for: "country").choiceValue)

    // Reject empty options, duplicate values, and unknown selected value.
    XCTAssertThrowsError(
      try JSONDecoder().decode(DengUiItem.self, from: Data("""
      {"kind":"search_picker","id":"p","title":{"kind":"literal","text":"P"},"selected":null,"options":[]}
      """.utf8))
    )
    XCTAssertThrowsError(
      try JSONDecoder().decode(DengUiItem.self, from: Data("""
      {"kind":"search_picker","id":"p","title":{"kind":"literal","text":"P"},"selected":null,"options":[
        {"value":"a","label":{"kind":"literal","text":"A"}},
        {"value":"a","label":{"kind":"literal","text":"B"}}
      ]}
      """.utf8))
    )
    XCTAssertThrowsError(
      try JSONDecoder().decode(DengUiItem.self, from: Data("""
      {"kind":"search_picker","id":"p","title":{"kind":"literal","text":"P"},"selected":"missing","options":[
        {"value":"a","label":{"kind":"literal","text":"A"}}
      ]}
      """.utf8))
    )
  }

  func testStickyHeadersReorderableSectionsAndDataTable() throws {
    let raw = """
    {
      "id": "ops",
      "title": {"kind": "literal", "text": "Ops"},
      "title_mode": "large",
      "sections": [
        {
          "id": "tasks",
          "header": {"kind": "literal", "text": "Queue"},
          "footer": null,
          "sticky_header": true,
          "reorderable": true,
          "items": [
            {"kind":"row","id":"t1","title":{"kind":"literal","text":"First"},"subtitle":null,"value":null,"icon":null,"tone":"default","accessory":{"kind":"none"},"disabled":false,"action":null,"actions":[]},
            {"kind":"row","id":"t2","title":{"kind":"literal","text":"Second"},"subtitle":null,"value":null,"icon":null,"tone":"default","accessory":{"kind":"none"},"disabled":false,"action":null,"actions":[]}
          ]
        },
        {
          "id": "tbl",
          "header": {"kind": "literal", "text": "Services"},
          "footer": null,
          "sticky_header": true,
          "items": [
            {
              "kind": "table",
              "id": "metrics",
              "title": {"kind": "literal", "text": "Latency"},
              "columns": [
                {"id": "name", "title": {"kind": "literal", "text": "Service"}, "sortable": true, "width": 160},
                {"id": "ms", "title": {"kind": "literal", "text": "p95"}, "align": "end", "sortable": true}
              ],
              "rows": [
                {"id": "svc-api", "cells": [{"kind": "literal", "text": "API"}, {"kind": "literal", "text": "18"}], "action": {"event_json": {"event": "OpenApi"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null}},
                {"id": "svc-worker", "cells": [{"kind": "literal", "text": "Worker"}, {"kind": "literal", "text": "42"}]}
              ],
              "sort": {"column": "ms", "direction": "asc"},
              "striped": true
            }
          ]
        }
      ],
      "sheets": []
    }
    """
    let screen = try JSONDecoder().decode(DengUiScreen.self, from: Data(raw.utf8))
    let roundTripped = try JSONDecoder().decode(DengUiScreen.self, from: JSONEncoder().encode(screen))
    XCTAssertEqual(screen, roundTripped)

    let reorderSec = screen.sections[0]
    XCTAssertTrue(reorderSec.isStickyHeader)
    XCTAssertTrue(reorderSec.isReorderable)
    XCTAssertEqual(reorderSec.moveAction(from: "t1", to: "t2"), reorderSec.reorderAction(["t2", "t1"]))
    XCTAssertNil(reorderSec.moveAction(from: "t1", to: "t1"))
    XCTAssertNil(reorderSec.moveAction(from: "unknown", to: "t2"))
    XCTAssertNotNil(reorderSec.reorderAction(["t2", "t1"]))
    XCTAssertNil(reorderSec.reorderAction(["t1", "t1"]))
    XCTAssertNil(reorderSec.reorderAction(["t1"]))

    let patched = screen.applyingValuesPatch(["$title": .string("Ops *")])
    XCTAssertTrue(patched.sections[0].isStickyHeader)
    XCTAssertTrue(patched.sections[0].isReorderable)

    let tableItem = screen.sections[1].items[0]
    XCTAssertNotNil(tableItem.sortEdit(column: "name", direction: .desc))
    XCTAssertNil(tableItem.sortEdit(column: "missing", direction: .asc))

    // Reject invalid width, cell mismatch, and unsortable sort column.
    XCTAssertThrowsError(
      try JSONDecoder().decode(DengUiItem.self, from: Data("""
      {"kind":"table","id":"t","title":{"kind":"literal","text":"T"},"columns":[{"id":"c","title":{"kind":"literal","text":"C"},"width":10}],"rows":[]}
      """.utf8))
    )
    XCTAssertThrowsError(
      try JSONDecoder().decode(DengUiItem.self, from: Data("""
      {"kind":"table","id":"t","title":{"kind":"literal","text":"T"},"columns":[{"id":"c1","title":{"kind":"literal","text":"C1"}},{"id":"c2","title":{"kind":"literal","text":"C2"}}],"rows":[{"id":"r","cells":[{"kind":"literal","text":"Only"}]}]}
      """.utf8))
    )
    XCTAssertThrowsError(
      try JSONDecoder().decode(DengUiItem.self, from: Data("""
      {"kind":"table","id":"t","title":{"kind":"literal","text":"T"},"columns":[{"id":"c1","title":{"kind":"literal","text":"C1"}}],"rows":[],"sort":{"column":"c1","direction":"asc"}}
      """.utf8))
    )
  }

  func testPhaseC1ModifiersValidationAndPassiveGating() throws {
    let validActive = """
    {
      "kind": "column",
      "slot": -1,
      "gap": 8,
      "run_gap": 0,
      "align": "stretch",
      "axis": "",
      "below": 0,
      "weight": 0,
      "children": [],
      "modifiers": [
        {
          "kind": "context_menu",
          "actions": [
            {
              "id": "ctx_pin",
              "label": {"kind": "literal", "text": "Pin"},
              "role": "secondary",
              "disabled": false,
              "action": {"event_json": {"event": "Pin"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null}
            }
          ]
        },
        {
          "kind": "swipe_actions",
          "leading_actions": [
            {
              "id": "sw_star",
              "label": {"kind": "literal", "text": "Star"},
              "role": "primary",
              "disabled": false,
              "action": {"event_json": {"event": "Star"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null}
            }
          ],
          "trailing_actions": [
            {
              "id": "sw_del",
              "label": {"kind": "literal", "text": "Delete"},
              "role": "destructive",
              "disabled": false,
              "action": {"event_json": {"event": "Delete"}, "open_sheet": null, "dismiss_sheet": false, "confirm": null}
            }
          ]
        },
        {"kind": "animate", "ms": 220, "curve": "ease_out"},
        {"kind": "transition", "fade": true, "x": 0, "y": 12, "factor": 0.96, "ms": 0, "curve": "spring", "stiffness": 300.0, "damping": 24.0},
        {"kind": "matched_id", "id": "hero_card", "group": "feed"}
      ]
    }
    """
    let activeNode = try JSONDecoder().decode(DengNode.self, from: Data(validActive.utf8))
    XCTAssertTrue(activeNode.valid(for: []))
    XCTAssertFalse(activeNode.validPassive)

    let validPassive = """
    {
      "kind": "column",
      "slot": -1,
      "gap": 4,
      "run_gap": 0,
      "align": "stretch",
      "axis": "",
      "below": 0,
      "weight": 0,
      "children": [],
      "modifiers": [
        {"kind": "animate", "ms": 0, "curve": "spring", "stiffness": 280.0, "damping": 22.0},
        {"kind": "transition", "fade": true, "x": 0, "y": 8, "factor": 1.0, "ms": 180, "curve": "ease_in_out"},
        {"kind": "matched_id", "id": "avatar", "group": "profile"}
      ]
    }
    """
    let passiveNode = try JSONDecoder().decode(DengNode.self, from: Data(validPassive.utf8))
    XCTAssertTrue(passiveNode.validPassive)
  }

  func testPhaseC2OverlaysPlacementAndDragDrop() throws {
    let raw = """
    {
      "id": "board",
      "title": {"kind": "literal", "text": "Board"},
      "title_mode": "large",
      "sections": [],
      "sheets": [
        {
          "id": "editor",
          "title": {"kind": "literal", "text": "Editor"},
          "sections": []
        }
      ],
      "presentation": {
        "id": "editor",
        "on_dismiss": {"event": "CloseEditor"},
        "placement": "fullscreen"
      },
      "nav_stack": {
        "entries": [
          {
            "id": "root",
            "title": {"kind": "literal", "text": "Projects"},
            "sections": []
          },
          {
            "id": "detail",
            "title": {"kind": "literal", "text": "Sprint 4"},
            "sections": []
          }
        ],
        "on_pop": {
          "event_json": {"event": "Pop"},
          "open_sheet": null,
          "dismiss_sheet": false,
          "confirm": null
        }
      },
      "popover": {
        "id": "filter_pop",
        "anchor_id": "filter_btn",
        "edge": "bottom",
        "sections": [],
        "on_dismiss": {
          "event_json": {"event": "DismissFilter"},
          "open_sheet": null,
          "dismiss_sheet": false,
          "confirm": null
        }
      }
    }
    """
    let screen = try JSONDecoder().decode(DengUiScreen.self, from: Data(raw.utf8))
    let roundTripped = try JSONDecoder().decode(DengUiScreen.self, from: JSONEncoder().encode(screen))
    XCTAssertEqual(screen, roundTripped)
    XCTAssertEqual(screen.presentation?.placement, "fullscreen")
    XCTAssertEqual(screen.navStack?.entries.map(\.id), ["root", "detail"])
    XCTAssertEqual(screen.navStack?.onPop.eventJson, .object(["event": .string("Pop")]))
    XCTAssertEqual(screen.popover?.id, "filter_pop")
    XCTAssertEqual(screen.popover?.anchorId, "filter_btn")
    XCTAssertEqual(screen.popover?.edge, "bottom")

    let patched = screen.applyingValuesPatch(["$title": .string("Board *")])
    XCTAssertEqual(patched.title, .literal("Board *"))
    XCTAssertEqual(patched.navStack, screen.navStack)
    XCTAssertEqual(patched.popover, screen.popover)
    XCTAssertEqual(patched.presentation?.placement, "fullscreen")

    let dndJSON = """
    {
      "kind": "row",
      "slot": -1,
      "gap": 8,
      "run_gap": 0,
      "align": "stretch",
      "axis": "",
      "below": 0,
      "weight": 0,
      "children": [
        {
          "kind": "column",
          "slot": -1,
          "gap": 4,
          "run_gap": 0,
          "align": "stretch",
          "axis": "",
          "below": 0,
          "weight": 0,
          "children": [],
          "modifiers": [
            {"kind": "draggable", "id": "card_1", "drag_type": "task", "payload": "t-101"}
          ]
        },
        {
          "kind": "column",
          "slot": -1,
          "gap": 4,
          "run_gap": 0,
          "align": "stretch",
          "axis": "",
          "below": 0,
          "weight": 0,
          "children": [],
          "modifiers": [
            {"kind": "drop_target", "id": "col_done", "accepts": ["task"]}
          ]
        }
      ]
    }
    """
    let dndNode = try JSONDecoder().decode(DengNode.self, from: Data(dndJSON.utf8))
    XCTAssertTrue(dndNode.valid(for: []))
    XCTAssertFalse(dndNode.validPassive)
    XCTAssertEqual(dndNode.children[0].modifiers?.first?.drag_type, "task")
    XCTAssertEqual(dndNode.children[0].modifiers?.first?.payload, "t-101")
    XCTAssertEqual(dndNode.children[1].modifiers?.first?.accepts, ["task"])
  }

  func testPhaseDHostBindAndEffectModifiers() throws {
    let phaseDJSON = """
    {
      "kind": "column",
      "slot": -1,
      "gap": 8,
      "run_gap": 0,
      "align": "stretch",
      "axis": "",
      "below": 0,
      "weight": 0,
      "children": [],
      "modifiers": [
        {
          "kind": "host_bind",
          "bindings": [
            {
              "source": {"kind": "scroll", "id": "feed", "channel": "offset_y"},
              "expr": {"kind": "clamp", "scale": -0.5, "offset": 100.0, "min": 0.0, "max": 100.0},
              "target": "offset_y"
            },
            {
              "source": {"kind": "interaction", "id": "hero", "channel": "hovered"},
              "expr": {"kind": "interpolate", "stops": [[0.0, 1.0], [1.0, 1.08]]},
              "target": "scale"
            }
          ]
        },
        {
          "kind": "effect",
          "id": "glass_blur",
          "uniforms": [
            {"name": "u_blur", "kind": "float", "value": 8.0},
            {"name": "u_center", "kind": "vec2", "x": 0.5, "y": 0.5},
            {"name": "u_tint", "kind": "color", "paint": {"light": 16777215, "dark": 0, "opacity": 40}}
          ],
          "bindings": [
            {
              "source": {"kind": "scroll", "id": "feed", "channel": "progress"},
              "expr": {"kind": "spring", "scale": 12.0, "offset": 2.0, "stiffness": 220.0, "damping": 24.0},
              "target": "uniform:u_blur"
            }
          ]
        }
      ]
    }
    """
    let node = try JSONDecoder().decode(DengNode.self, from: Data(phaseDJSON.utf8))
    XCTAssertTrue(node.valid(for: []))
    XCTAssertTrue(node.validPassive)
    let mods = try XCTUnwrap(node.modifiers)
    XCTAssertEqual(mods.count, 2)
    XCTAssertEqual(mods[0].kind, "host_bind")
    let clampExpr = try XCTUnwrap(mods[0].bindings?[0].expr)
    XCTAssertEqual(clampExpr.evaluate(50.0), 75.0, accuracy: 0.001)
    XCTAssertEqual(clampExpr.evaluate(400.0), 0.0, accuracy: 0.001)
    let interpExpr = try XCTUnwrap(mods[0].bindings?[1].expr)
    XCTAssertEqual(interpExpr.evaluate(0.5), 1.04, accuracy: 0.001)
    let springExpr = try XCTUnwrap(mods[1].bindings?[0].expr)
    XCTAssertEqual(springExpr.evaluate(0.5), 8.0, accuracy: 0.001)

    let badJSON = """
    {
      "kind": "column",
      "slot": -1,
      "gap": 0,
      "run_gap": 0,
      "align": "stretch",
      "axis": "",
      "below": 0,
      "weight": 0,
      "children": [],
      "modifiers": [
        {
          "kind": "effect",
          "id": "dup_test",
          "uniforms": [
            {"name": "u_a", "kind": "float", "value": 1.0},
            {"name": "u_a", "kind": "float", "value": 2.0}
          ]
        }
      ]
    }
    """
    let badNode = try JSONDecoder().decode(DengNode.self, from: Data(badJSON.utf8))
    XCTAssertFalse(badNode.valid(for: []))
  }

  func testPopoverAutoFlipAndViewportClamp() {
    let container = CGSize(width: 400, height: 800)
    let popSize = CGSize(width: 240, height: 200)
    let bottomAnchor = CGRect(x: 40, y: 720, width: 120, height: 44)
    let flippedUp = DengPopoverLayout.resolve(
      preferredEdge: "bottom", anchor: bottomAnchor, containerSize: container, popoverSize: popSize
    )
    XCTAssertEqual(flippedUp.edge, "top")
    XCTAssertEqual(flippedUp.origin.y, 720 - 200 - 8, accuracy: 0.5)

    let topAnchor = CGRect(x: 40, y: 20, width: 120, height: 44)
    let flippedDown = DengPopoverLayout.resolve(
      preferredEdge: "top", anchor: topAnchor, containerSize: container, popoverSize: popSize
    )
    XCTAssertEqual(flippedDown.edge, "bottom")
    XCTAssertEqual(flippedDown.origin.y, 20 + 44 + 8, accuracy: 0.5)

    let rightAnchor = CGRect(x: 320, y: 300, width: 60, height: 44)
    let flippedLeft = DengPopoverLayout.resolve(
      preferredEdge: "trailing", anchor: rightAnchor, containerSize: container, popoverSize: popSize
    )
    XCTAssertEqual(flippedLeft.edge, "leading")
    XCTAssertGreaterThanOrEqual(flippedLeft.origin.x, 12)
    XCTAssertLessThanOrEqual(flippedLeft.origin.x + popSize.width, container.width - 12)

    XCTAssertEqual(DengPopoverLayout.arrowEdge(for: "bottom"), .top)
    XCTAssertEqual(DengPopoverLayout.arrowEdge(for: "top"), .bottom)
    XCTAssertEqual(DengPopoverLayout.arrowEdge(for: "leading"), .trailing)
    XCTAssertEqual(DengPopoverLayout.arrowEdge(for: "trailing"), .leading)
  }

  @MainActor
  func testHostVarResolutionAndBuiltInShaderPresets() {
    let store = DengHostVarStore()
    store.set("scroll:main:progress", 0.75)
    let scrollSrc = DengHostVarSource(kind: "scroll", id: "demo", channel: "progress")
    let geomSrc = DengHostVarSource(kind: "geometry", id: "hero", channel: "width")
    let clockSrc = DengHostVarSource(kind: "clock", id: "anim", channel: "elapsed_sec")
    let pressSrc = DengHostVarSource(kind: "interaction", id: "btn", channel: "pressed")
    let frame = CGRect(x: 10, y: 20, width: 320, height: 140)

    XCTAssertEqual(resolveDengHostVar(scrollSrc, hovered: false, pressed: false, focused: false, frame: frame, elapsedSec: 2.5, store: store), 0.75, accuracy: 0.001)
    XCTAssertEqual(resolveDengHostVar(geomSrc, hovered: false, pressed: false, focused: false, frame: frame, elapsedSec: 2.5, store: store), 320.0, accuracy: 0.001)
    XCTAssertEqual(resolveDengHostVar(clockSrc, hovered: false, pressed: false, focused: false, frame: frame, elapsedSec: 2.5, store: store), 2.5, accuracy: 0.001)
    XCTAssertEqual(resolveDengHostVar(pressSrc, hovered: false, pressed: true, focused: false, frame: frame, elapsedSec: 2.5, store: store), 1.0, accuracy: 0.001)

    XCTAssertTrue(DengBuiltInShaderModifier.supports("liquid_aurora"))
    XCTAssertTrue(DengBuiltInShaderModifier.supports("prism_grid"))
    XCTAssertFalse(DengBuiltInShaderModifier.supports("unknown_fx"))
  }

  func testScrollSnapSafeAreaHoverStyleAndAccessibilityDecodeAndValidate() throws {
    let validJSON = """
    {
      "kind": "scroll",
      "slot": -1,
      "gap": 0,
      "run_gap": 0,
      "align": "stretch",
      "axis": "horizontal",
      "snap": "page",
      "below": 0,
      "weight": 0,
      "children": [
        {
          "kind": "row",
          "slot": -1,
          "gap": 8,
          "run_gap": 0,
          "align": "center",
          "axis": "",
          "below": 0,
          "weight": 0,
          "children": [],
          "modifiers": [
            { "kind": "safe_area_inset", "safe_top": true, "safe_bottom": true },
            { "kind": "hover_style", "paint": { "light": 15790320, "dark": 2105376, "opacity": 100 }, "factor": 1.04, "alpha": 0.9 },
            { "kind": "accessibility", "label": { "kind": "literal", "text": "Featured cards" }, "hint": { "kind": "literal", "text": "Swipe horizontally" }, "role": "summary" }
          ]
        }
      ]
    }
    """
    let node = try JSONDecoder().decode(DengNode.self, from: Data(validJSON.utf8))
    XCTAssertEqual(node.snap, "page")
    XCTAssertTrue(node.valid(for: []))
    XCTAssertTrue(node.validPassive)
    XCTAssertEqual(node.children.first?.modifiers?.count, 3)

    let badSnapJSON = """
    {
      "kind": "row",
      "slot": -1,
      "gap": 0,
      "run_gap": 0,
      "align": "stretch",
      "axis": "",
      "snap": "page",
      "below": 0,
      "weight": 0,
      "children": []
    }
    """
    let badSnap = try JSONDecoder().decode(DengNode.self, from: Data(badSnapJSON.utf8))
    XCTAssertFalse(badSnap.valid(for: []))

    let badSafeAreaJSON = """
    {
      "kind": "column",
      "slot": -1,
      "gap": 0,
      "run_gap": 0,
      "align": "stretch",
      "axis": "",
      "below": 0,
      "weight": 0,
      "children": [],
      "modifiers": [
        { "kind": "safe_area_inset", "safe_top": false }
      ]
    }
    """
    let badSafeArea = try JSONDecoder().decode(DengNode.self, from: Data(badSafeAreaJSON.utf8))
    XCTAssertFalse(badSafeArea.valid(for: []))

    let badRoleJSON = """
    {
      "kind": "column",
      "slot": -1,
      "gap": 0,
      "run_gap": 0,
      "align": "stretch",
      "axis": "",
      "below": 0,
      "weight": 0,
      "children": [],
      "modifiers": [
        { "kind": "accessibility", "role": "invalid_role" }
      ]
    }
    """
    let badRole = try JSONDecoder().decode(DengNode.self, from: Data(badRoleJSON.utf8))
    XCTAssertFalse(badRole.valid(for: []))

    let interactiveCellJSON = """
    {
      "kind": "text",
      "slot": -1,
      "gap": 0,
      "run_gap": 0,
      "align": "start",
      "axis": "",
      "below": 0,
      "weight": 0,
      "caption": { "kind": "literal", "text": "Retry" },
      "typography": { "size": 12, "weight": 600, "line_height": 1.2, "tracking": 0, "heading": 0 },
      "children": [],
      "modifiers": [
        { "kind": "on_tap", "id": "cell_retry", "action": { "event_json": { "type": "retry" }, "dismiss_sheet": false } }
      ]
    }
    """
    let interactiveCell = try JSONDecoder().decode(DengNode.self, from: Data(interactiveCellJSON.utf8))
    XCTAssertFalse(interactiveCell.validPassive)
    XCTAssertTrue(interactiveCell.validInteractiveSlot)
  }
}

