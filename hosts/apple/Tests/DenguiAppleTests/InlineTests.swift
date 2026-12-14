import Foundation
import SwiftUI
import XCTest
@testable import DenguiApple

final class InlineTests: XCTestCase {
  func testCardPairUsesTheVisibleParentAndItsLiveReturnFrame() {
    func frame(_ ids: [Int], _ card: String? = nil, tab: Int = 0, visible: Bool = true) -> DengRouteFrame {
      DengRouteFrame(DengRoutePath(version: 4, tab: tab, path: ids,
        retained: ids, presented: false), allowsExit: visible, card: card)
    }
    let parent = frame([1])
    let detail = frame([1, 4], "coffee")
    let a = CGRect(x: 16, y: 64, width: 280, height: 100)
    let b = a.offsetBy(dx: 0, dy: 90)
    let view = CGRect(x: 0, y: 0, width: 360, height: 600)
    func resolve(_ old: DengRouteFrame, _ next: DengRouteFrame, _ start: CGRect = a) -> CGRect? {
      next.cardRect(from: old, previous: ["coffee": start], current: ["coffee": b], viewport: view)
    }
    XCTAssertEqual(resolve(parent, detail), a)
    XCTAssertEqual(resolve(detail, parent), b)
    XCTAssertNil(resolve(parent, frame([1, 4], "other")))
    XCTAssertNil(resolve(parent, frame([1, 4], "coffee", tab: 1)))
    XCTAssertNil(resolve(parent, frame([1, 4], "coffee", visible: false)))
    XCTAssertNil(resolve(parent, frame([1, 4, 7], "coffee")))
    XCTAssertNil(resolve(parent, detail, .null))
    XCTAssertNil(resolve(parent, detail, a.offsetBy(dx: 0, dy: 650)))
  }

  func testGlobalMotionDefaultsAndBounds() {
    let custom = DengMotionTheme(["card_ms": 460, "press_percent": 1, "corner": 400,
                                  "release_ms": -10, "parallax_percent": 24])
    XCTAssertEqual(custom.card, 0.46)
    XCTAssertEqual(custom.pressScale, 0.9)
    XCTAssertEqual(custom.corner, 64)
    XCTAssertEqual(custom.release, 0.08)
    XCTAssertEqual(custom.parallax, 0.24)
    XCTAssertEqual(DengMotionTheme().card, 0.42)
  }

  func testPairedRouteDirectionsUseIdentityRatherThanRevisions() {
    func frame(_ ids: [Int], tab: Int = 0, step: Int = 0, sheet: Bool = false) -> DengRouteFrame {
      DengRouteFrame(DengRoutePath(version: 7, tab: tab, path: ids,
        retained: ids, presented: sheet), step: step, allowsExit: true)
    }
    let page = frame([1, 4])
    XCTAssertEqual(page.movement(from: frame([1])), .push)
    XCTAssertEqual(page.movement(from: frame([1, 4, 5, 6])), .pop)
    XCTAssertEqual(page.movement(from: frame([1, 3])), .push)
    XCTAssertEqual(page.movement(from: frame([1, 4], step: 1)), .pop)
    XCTAssertEqual(frame([2], tab: 1).movement(from: page), .tab(1))
    XCTAssertEqual(page.movement(from: frame([2], tab: 1)), .tab(-1))
    XCTAssertNil(page.movement(from: frame([])))
    XCTAssertNil(page.movement(from: frame([1, 4], sheet: true)))
    XCTAssertFalse(frame([1], sheet: true).allowsExit)
  }

  @MainActor
  func testRouteBindingAcceptsOnlyShorterPrefixesAndFencesDismissal() throws {
    let stack = DengRoutePath(version: 7, tab: 0, path: [1, 4, 7], retained: [1, 4, 7], presented: false)
    var events = [Int]()
    let path = stack.binding { events += [$0, $1] }
    XCTAssertEqual(path.wrappedValue, [4, 7])
    path.wrappedValue = [2]
    path.wrappedValue = [4, 7, 8]
    path.wrappedValue = [4]
    path.wrappedValue = []
    XCTAssertEqual(events, [4, 7, 1, 7])
    let popup = DengRoutePath(version: 8, tab: 0, path: [1, 4], retained: [1, 4], presented: true)
    XCTAssertNil(popup.popTarget(for: []))
    popup.presentation { events.append($0) }.wrappedValue = false
    XCTAssertEqual(events.last, 8)
  }

  func testLeadingSwipeRejectsVerticalAndCancelledDrags() {
    XCTAssertFalse(DengBackSwipe.commits(width: 390, dx: 10, dy: 0, predicted: 500))
    XCTAssertFalse(DengBackSwipe.commits(width: 390, dx: 150, dy: 140, predicted: 300))
    XCTAssertFalse(DengBackSwipe.commits(width: 390, dx: -170, dy: 4, predicted: -200))
    XCTAssertTrue(DengBackSwipe.commits(width: 390, dx: 54, dy: 10, predicted: 260))
    XCTAssertTrue(DengBackSwipe.commits(width: 390, dx: 140, dy: 10, predicted: 145))
  }

  @MainActor
  func testEmbeddedMotionPolicyAndBounds() {
    var environment = EnvironmentValues()
    environment.dengMotionEnabled = false
    XCTAssertFalse(environment.dengMotionEnabled)
    environment.dengMotionEnabled = true
    XCTAssertEqual(environment.dengMotionEnabled, !environment.accessibilityReduceMotion)
    XCTAssertEqual(DengPressStyle(scale: .nan).scale, 1)
    XCTAssertEqual(DengPressStyle(scale: -1).scale, 0.9)
    XCTAssertEqual(DengPressStyle(scale: 1.1).scale, 1)
    XCTAssertGreaterThan(DengArrival.detail.start.x, 0)
    XCTAssertLessThan(DengArrival.returning.start.x, 0)
    XCTAssertEqual(DengArrival.reply.start.scale, 1)
    let viewport = CGRect(x: 0, y: 0, width: 390, height: 600)
    let card = CGRect(x: 16, y: 80, width: 358, height: 100)
    let expand = DengArrival.expand(from: card)
    XCTAssertEqual(expand.aperture(in: viewport, amount: 1), card)
    XCTAssertEqual(expand.aperture(in: viewport, amount: 0), viewport)
    XCTAssertEqual(expand.aperture(in: viewport, amount: 0.5).minY, 40)
    XCTAssertEqual(DengArrival.expand(from: .null).aperture(in: viewport, amount: 1), viewport)
  }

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
