import XCTest

final class DetailUITests: XCTestCase {
  @MainActor
  func testNativeSheetAndPagedAction() {
    continueAfterFailure = false
    let app = XCUIApplication(bundleIdentifier: "org.dengui.preview.pdetail")
    app.launch()
    defer { app.terminate() }
    let first = app.buttons["message-3"].firstMatch
    XCTAssertTrue(first.waitForExistence(timeout: 10))
    first.tap()
    XCTAssertTrue(app.staticTexts["Part 1 of message 4"].firstMatch.waitForExistence(timeout: 5))
    app.buttons["Done"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Closed 1"].firstMatch.waitForExistence(timeout: 5))
    app.buttons["message-1"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Part 1 of message 2"].firstMatch.waitForExistence(timeout: 5))
    app.buttons["save"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Saved 1"].firstMatch.waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Closed 1"].firstMatch.exists)
    XCTAssertTrue(first.waitForExistence(timeout: 5))
    first.tap()
    XCTAssertTrue(app.staticTexts["Part 1 of message 4"].firstMatch.waitForExistence(timeout: 5))
    let bar = app.navigationBars.firstMatch
    let start = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
    let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9))
    start.press(forDuration: 0.1, thenDragTo: end)
    XCTAssertTrue(bar.waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Closed 2"].firstMatch.waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Saved 1"].firstMatch.exists)
    XCTAssertTrue(first.isHittable)
  }
}
