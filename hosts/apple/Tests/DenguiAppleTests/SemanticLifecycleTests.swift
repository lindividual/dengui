import Foundation
import XCTest
@testable import DenguiApple

@MainActor
private final class Inventory: DengRowProvider {
  let core = DengCore<JSONValue>(initial: .null)
  weak var lastBox: SliceBox<DengRowDescriptor>?
  var requests: [Int] = []
  var page: [String: Any] = [:]
  var limits: [Int] = []

  func update(_ version: Int) {
    core.applyStepJSON(#"{"rev":\#(version),"changed":true,"effects":[],"pending_effects":0,"slices":{"stock":{"count":1,"generation":\#(version)}}}"#)
  }

  func descriptor(_ key: String) -> SliceBox<DengRowDescriptor> {
    let box = core.descriptor(key)
    lastBox = box
    return box
  }

  func readRows(_ key: String, offset: Int, limit: Int, generation: Int) -> Data? {
    requests.append(generation)
    if key == "rows", let items = page["items"] as? [[String: Any]] {
      limits.append(limit)
      var result = page
      result["items"] = Array(items.dropFirst(offset).prefix(limit))
      result["offset"] = offset
      return try? JSONSerialization.data(withJSONObject: result)
    }
    guard key == "stock", offset == 0, limit == 1 else { return nil }
    return Data(#"{"ok":true,"offset":0,"total":1,"generation":\#(generation),"items":[{"kind":"row","id":"part-\#(generation)","title":{"kind":"literal","text":"Part"}}]}"#.utf8)
  }
}

final class SemanticLifecycleTests: XCTestCase {
  @MainActor
  func testPagedActionRechecksOneLiveRowBeforeConfirming() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/rows/__snapshot__/inventory.json")
    let data = try Data(contentsOf: url)
    let fixture = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let provider = Inventory()
    provider.page = try XCTUnwrap(fixture["page"] as? [String: Any])
    provider.core.applyStepJSON(#"{"rev":1,"changed":true,"effects":[],"pending_effects":0,"slices":{"rows":{"count":2,"generation":1}}}"#)
    let source = DengPagedSource(key: "rows", provider: provider)
    let descriptor = source.descriptor
    guard case .row(_, _, _, _, _, .destructive, _, false, let action?, _, _) =
      source.row(0, in: descriptor) else { return XCTFail("Missing inventory row") }
    XCTAssertEqual(action.confirm?.confirmLabel, .literal("Remove"))
    let target = DengPendingRow(rows: source, descriptor: descriptor, index: 0)
    var gate = DengActionGate()
    XCTAssertNil(gate.request(action, row: target))
    gate.cancel()
    XCTAssertNil(gate.accept())
    XCTAssertEqual(provider.limits, [2])
    XCTAssertNil(gate.request(action, row: target))
    XCTAssertEqual(gate.accept(), action)
    XCTAssertNil(gate.accept())
    XCTAssertEqual(provider.limits, [2, 1])
    var items = try XCTUnwrap(provider.page["items"] as? [[String: Any]])
    let original = try XCTUnwrap(items[0]["action"] as? [String: Any])
    let cfg = try XCTUnwrap(original["confirm"] as? [String: Any])
    for change in [NSNull(), cfg.merging(["destructive": false]) { _, v in v },
                   cfg.merging(["confirm_label": ["kind": "literal", "text": " "]]) { _, v in v },
                   cfg.merging(["confirm_label": ["kind": "literal", "text": "Archive"]]) { _, v in v }] as [Any] {
      var modified = original
      modified["confirm"] = change
      items[0]["action"] = modified
      provider.page["items"] = items
      XCTAssertNil(gate.request(action, row: target))
      XCTAssertNil(gate.accept())
    }
    items[0]["action"] = original
    items[0]["disabled"] = true
    provider.page["items"] = items
    XCTAssertNil(gate.request(action, row: target))
    XCTAssertNil(gate.accept())
    let reads = provider.requests.count
    XCTAssertNil(gate.request(action, row: target))
    provider.core.applyStepJSON(#"{"rev":2,"changed":true,"effects":[],"pending_effects":0,"slices":{"rows":{"count":2,"generation":2}}}"#)
    XCTAssertNil(gate.accept())
    XCTAssertNil(gate.request(action, row: target))
    source.close()
    XCTAssertNil(gate.accept())
    XCTAssertEqual(provider.requests.count, reads)
  }

  @MainActor
  func testRetainedCellCannotLoadOrActivateAfterDismissal() {
    let provider = Inventory()
    provider.update(1)
    let first = DengPagedSource(key: "stock", provider: provider)
    let v1 = first.descriptor
    XCTAssertNotNil(provider.lastBox)
    XCTAssertEqual(first.row(0, in: v1)?.listIdentity, "row_part-1")
    XCTAssertNotNil(first.row(0, in: v1))
    XCTAssertEqual(provider.requests, [1])
    provider.update(2)
    let v2 = first.descriptor
    XCTAssertFalse(first.isCurrent(v1))
    XCTAssertNil(first.row(0, in: v1))
    XCTAssertEqual(first.row(0, in: v2)?.listIdentity, "row_part-2")
    first.close()
    first.close()
    XCTAssertNil(provider.lastBox)
    XCTAssertFalse(first.isCurrent(v2))
    XCTAssertNil(first.row(0, in: v2))
    provider.update(3)
    XCTAssertEqual(first.descriptor, v2)
    let next = DengPagedSource(key: "stock", provider: provider)
    XCTAssertNil(first.row(0, in: next.descriptor))
    XCTAssertEqual(next.row(0, in: next.descriptor)?.listIdentity, "row_part-3")
    XCTAssertEqual(provider.requests, [1, 2, 3])
  }

  @MainActor
  func testClosingOnePresentationPreservesAnotherOnTheSameKey() {
    let provider = Inventory()
    provider.update(1)
    let a = DengPagedSource(key: "stock", provider: provider)
    let b = DengPagedSource(key: "stock", provider: provider)
    a.close()
    provider.update(2)
    XCTAssertEqual(a.descriptor.generation, 1)
    XCTAssertEqual(b.descriptor.generation, 2)
    XCTAssertEqual(b.row(0, in: b.descriptor)?.listIdentity, "row_part-2")
    XCTAssertEqual(provider.requests, [2])
  }

  func testRowReuseTracksTranslatedTextActionsAndHostAvatars() throws {
    let action = DengUiAction(eventJson: .string("restock"), openSheet: nil, dismissSheet: false, confirm: nil)
    let label = DengUiText.literal("Stock")
    let key = DengUiText.key("stock", [:])
    let literal = DengUiItem.toggle(id: "t", title: label, subtitle: nil, checked: false, action: action)
    let english = { (name: String, _: [String: String]) in name == "stock" ? "Stock" : "Retry" }
    let chinese = { (name: String, _: [String: String]) in name == "stock" ? "库存" : "重试" }
    XCTAssertEqual(DengRowInput(literal, resolve: english), DengRowInput(literal, resolve: chinese))
    let localized = DengUiItem.picker(id: "p", title: label, style: .menu, selected: "1",
      options: [DengUiOption(value: "1", label: key, action: action)])
    let translated = try XCTUnwrap(DengRowInput(localized, resolve: chinese))
    XCTAssertEqual(translated.resolve("stock", [:]), "库存")
    XCTAssertNotEqual(DengRowInput(localized, resolve: english), translated)
    let changed = DengUiAction(eventJson: .string("return"), openSheet: nil, dismissSheet: false, confirm: nil)
    let updated = DengUiItem.toggle(id: "t", title: label, subtitle: nil, checked: false, action: changed)
    XCTAssertNotEqual(DengRowInput(literal, resolve: english), DengRowInput(updated, resolve: english))
    let banner = DengUiItem.banner(DengUiBanner(id: "b", text: label, tone: .warning,
      icon: nil, retryAction: action, retryLabel: nil))
    XCTAssertEqual(DengRowInput(banner, resolve: chinese)?.resolve("app.retry", [:]), "重试")
  }

  func testDistinctArgumentsAndBadgesParticipateInRowEquality() throws {
    let item = DengUiItem.row(id: "parts", title: .key("name", ["id":"a"]),
      subtitle: .key("name", ["id":"b"]), value: nil, icon: nil, tone: .default,
      accessory: .badge(.key("count", [:])), disabled: false,
      action: DengUiAction(eventJson: nil, openSheet: "stock", dismissSheet: false, confirm: nil),
      actions: [])
    let first = try XCTUnwrap(DengRowInput(item) { _, args in args["id"] ?? "1" })
    XCTAssertEqual(first.resolve("name", ["id":"a"]), "a")
    XCTAssertEqual(first.resolve("name", ["id":"b"]), "b")
    XCTAssertEqual(first.resolve("count", [:]), "1")
    XCTAssertNotEqual(first, DengRowInput(item) { _, args in args["id"] ?? "2" })
  }
}
