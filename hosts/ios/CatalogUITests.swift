import XCTest

final class CatalogUITests: XCTestCase {
  @MainActor
  func testPageSelectionAndReorder() {
    continueAfterFailure = false
    let app = XCUIApplication(bundleIdentifier: "org.dengui.preview.pcatalog")
    app.launch()
    defer {
      XCUIDevice.shared.orientation = .portrait
      app.terminate()
    }
    let first = app.buttons["order-0"].firstMatch
    XCTAssertTrue(first.waitForExistence(timeout: 10))
    XCTAssertGreaterThanOrEqual(first.frame.height, 52)
    first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
    XCTAssertTrue(app.staticTexts["#1"].firstMatch.waitForExistence(timeout: 5))
    app.buttons["reverse"].firstMatch.tap()
    let last = app.buttons["order-999999"].firstMatch
    XCTAssertTrue(last.waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["#1"].firstMatch.exists)
    last.tap()
    XCTAssertTrue(app.staticTexts["#1000000"].firstMatch.waitForExistence(timeout: 5))
    app.buttons["size"].firstMatch.tap()
    XCTAssertTrue(app.buttons["order-9999"].firstMatch.waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["None"].firstMatch.exists)
    XCUIDevice.shared.orientation = .landscapeLeft
    let size = app.buttons["size"].firstMatch
    let reverse = app.buttons["reverse"].firstMatch
    XCTAssertTrue(size.waitForExistence(timeout: 5))
    XCTAssertGreaterThan(app.frame.width, app.frame.height)
    let usable = app.frame.width - 2 * (size.frame.minX - 32)
    if usable >= 772 {
      XCTAssertGreaterThan(reverse.frame.minX, size.frame.maxX)
    } else {
      XCTAssertEqual(reverse.frame.minX, size.frame.minX, accuracy: 1)
      XCTAssertGreaterThan(reverse.frame.minY, size.frame.maxY)
    }
    app.swipeUp()
    XCTAssertFalse(size.isHittable)
  }
}
