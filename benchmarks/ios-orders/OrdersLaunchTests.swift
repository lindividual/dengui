import XCTest

final class OrdersLaunchTests: XCTestCase {
  private let dengui = "org.dengui.preview.pcatalog"
  private let nsh = "org.dengui.peer.orders"

  @MainActor
  func test00ValidateApps() {
    continueAfterFailure = false
    XCUIDevice.shared.orientation = .portrait
    for id in [dengui, nsh] {
      let app = XCUIApplication(bundleIdentifier: id)
      app.launch()
      defer { app.terminate() }
      let controls = app.descendants(matching: .any)
      let first = controls["order-0"].firstMatch
      XCTAssertTrue(first.waitForExistence(timeout: 8))
      XCTAssertTrue(first.isHittable)
      XCTAssertTrue(first.label.contains("$10.00"))
      XCTAssertTrue(controls["1,000,000"].firstMatch.exists)
      XCTAssertTrue(controls["None"].firstMatch.exists)
      let second = controls["order-1"].firstMatch
      XCTAssertTrue(second.isHittable)
      XCTAssertTrue(second.label.contains("$89.19"))
      XCTAssertEqual(first.frame.height, 52, accuracy: 1)
      XCTAssertEqual(second.frame.minY - first.frame.minY, 72, accuracy: 1)
      first.tap()
      XCTAssertTrue(controls["#1"].firstMatch.waitForExistence(timeout: 3))
      controls["reverse"].firstMatch.tap()
      let last = controls["order-999999"].firstMatch
      XCTAssertTrue(last.waitForExistence(timeout: 3))
      XCTAssertTrue(last.label.contains("$4930.81"))
      XCTAssertTrue(controls["#1"].firstMatch.exists)
      last.tap()
      XCTAssertTrue(controls["#1000000"].firstMatch.waitForExistence(timeout: 3))
      controls["size"].firstMatch.tap()
      XCTAssertTrue(controls["order-9999"].firstMatch.waitForExistence(timeout: 3))
      XCTAssertTrue(controls["order-9999"].firstMatch.label.contains("$1830.81"))
      XCTAssertTrue(controls["None"].firstMatch.exists)
      app.swipeUp()
      let size = controls["size"].firstMatch
      XCTAssertFalse(size.exists && size.isHittable)
    }
  }

  @MainActor
  private func launchBlock(_ id: String) {
    continueAfterFailure = false
    let app = XCUIApplication(bundleIdentifier: id)
    defer { app.terminate() }
    let options = XCTMeasureOptions()
    options.iterationCount = 5
    let metrics = [
      XCTApplicationLaunchMetric(),
      XCTApplicationLaunchMetric(waitUntilResponsive: true),
    ]
    measure(metrics: metrics, options: options) {
      app.launch()
      let first = app.descendants(matching: .any)["order-0"].firstMatch
      XCTAssertTrue(first.waitForExistence(timeout: 5))
      XCTAssertTrue(first.isHittable)
      XCTAssertTrue(first.label.contains("$10.00"))
      XCTAssertTrue(app.descendants(matching: .any)["1,000,000"].firstMatch.exists)
    }
  }

  @MainActor func test01Dengui() { launchBlock(dengui) }
  @MainActor func test02NSH() { launchBlock(nsh) }
  @MainActor func test03NSH() { launchBlock(nsh) }
  @MainActor func test04Dengui() { launchBlock(dengui) }
  @MainActor func test05NSH() { launchBlock(nsh) }
  @MainActor func test06Dengui() { launchBlock(dengui) }
  @MainActor func test07Dengui() { launchBlock(dengui) }
  @MainActor func test08NSH() { launchBlock(nsh) }
}
