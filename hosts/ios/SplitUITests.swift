import XCTest

final class SplitUITests: XCTestCase {
  @MainActor
  private func record(_ name: String) {
    let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    image.name = name
    image.lifetime = .keepAlways
    add(image)
  }

  @MainActor
  func testSelectionSurvivesRotationAndPageStaysInteractive() {
    continueAfterFailure = false
    let device = XCUIDevice.shared
    let original = device.orientation
    let app = XCUIApplication(bundleIdentifier: "org.dengui.preview.pdetail")
    device.orientation = .portrait
    app.launch()
    defer {
      app.terminate()
      device.orientation = original
    }
    let first = app.buttons["message-3"].firstMatch
    let other = app.buttons["message-1"].firstMatch
    let save = app.buttons["save"].firstMatch
    let fourth = app.staticTexts["Part 1 of message 4"].firstMatch
    let second = app.staticTexts["Part 1 of message 2"].firstMatch
    XCTAssertTrue(first.waitForExistence(timeout: 10))
    XCTAssertLessThan(app.frame.width, 804)
    first.tap()
    XCTAssertTrue(fourth.waitForExistence(timeout: 5))
    XCTAssertTrue(app.navigationBars.firstMatch.exists)
    record("compact")
    device.orientation = .landscapeLeft
    XCTAssertTrue(other.wait(for: \.isHittable, toEqual: true, timeout: 8))
    XCTAssertTrue(save.wait(for: \.isHittable, toEqual: true, timeout: 5))
    XCTAssertGreaterThanOrEqual(app.frame.width, 804)
    XCTAssertTrue(fourth.exists)
    XCTAssertTrue(first.isSelected)
    XCTAssertFalse(other.isSelected)
    XCTAssertLessThan(other.frame.maxX, save.frame.minX)
    XCTAssertTrue(app.staticTexts["Closed 0"].firstMatch.exists)
    other.tap()
    XCTAssertTrue(second.waitForExistence(timeout: 5))
    XCTAssertTrue(other.isSelected)
    XCTAssertFalse(first.isSelected)
    XCTAssertFalse(fourth.exists)
    record("split")
    device.orientation = .portrait
    XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 8))
    XCTAssertTrue(second.exists)
    save.tap()
    XCTAssertTrue(app.staticTexts["Saved 1"].firstMatch.waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Closed 0"].firstMatch.exists)
    device.orientation = .landscapeLeft
    XCTAssertTrue(first.wait(for: \.isHittable, toEqual: true, timeout: 5))
    first.tap()
    XCTAssertTrue(fourth.waitForExistence(timeout: 5))
    app.buttons["Done"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Closed 1"].firstMatch.waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Saved 1"].firstMatch.exists)
  }
}
