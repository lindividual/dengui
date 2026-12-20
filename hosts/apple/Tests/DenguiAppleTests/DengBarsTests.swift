import SwiftUI
import XCTest
@testable import DenguiApple

final class DengBarsTests: XCTestCase {
  private func selection() throws -> DengUiScreen {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../ui/__snapshot__/floating_bars.json")
    return try JSONDecoder().decode(DengUiScreen.self, from: Data(contentsOf: url))
  }

  func testTransparencyAlwaysWinsOverMaterial() {
    XCTAssertTrue(DengBarMaterial.automatic.usesGlass(available: true, reduceTransparency: false))
    XCTAssertFalse(DengBarMaterial.automatic.usesGlass(available: false, reduceTransparency: false))
    XCTAssertFalse(DengBarMaterial.automatic.usesGlass(available: true, reduceTransparency: true))
    XCTAssertFalse(DengBarMaterial.solid.usesGlass(available: true, reduceTransparency: false))
  }

  @MainActor
  func testCommandsStayInOnePlaceAndUseTheNormalConfirmationGate() throws {
    let page = try selection()
    let bars = try XCTUnwrap(page.barPlacement)
    XCTAssertEqual(bars.navigation?.spec.selected, "two")
    XCTAssertEqual(bars.toolbar?.id, "tools")
    XCTAssertEqual(bars.commands.map(\.id), ["copy", "move"])
    XCTAssertTrue(bars.commands[0].disabled)
    var gate = DengActionGate()
    XCTAssertNil(gate.request(bars.commands[1].action))
    XCTAssertNotNil(gate.pending?.confirm)
    XCTAssertEqual(page.groups(width: 320, scale: 2, reduceMotion: true).map(\.id), ["messages"])
    #if os(macOS)
    let _ = NSApplication.shared
    let view = DengSemanticScreenView(screen: page, resolveText: { key, _ in key },
      dispatchJSON: { _ in XCTFail("layout must not dispatch") })
    let styled = view
      .dengBarMaterial(.solid)
      .dengBarMaterial(
        .automatic, surface: .white, outline: .gray,
        shadow: .drop(color: .black.opacity(0.12), radius: 12, y: 8))
    let host = NSHostingView(rootView: styled.frame(width: 320, height: 540))
    host.layoutSubtreeIfNeeded()
    XCTAssertEqual(host.fittingSize.width, 320, accuracy: 1)
    #endif
  }

  func testBadHintCannotHideAnotherSection() throws {
    var page = try selection()
    page.floatingBars = .init(navigation: "routes", toolbar: "messages")
    XCTAssertNil(page.barPlacement)
    XCTAssertEqual(page.groups(width: 400, scale: 1, reduceMotion: false).map(\.id), ["tools", "messages"])
    page.floatingBars = .init(navigation: "missing", toolbar: "tools")
    XCTAssertNil(page.barPlacement)
    page.floatingBars = nil
    XCTAssertEqual(page.destinations?.spec.selected, "two")
  }
}
