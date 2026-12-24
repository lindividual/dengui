import XCTest

final class NavigationUITests: XCTestCase {
  @MainActor
  func testTypingAcrossDestinationsAndRotation() {
    continueAfterFailure = false
    let device = XCUIDevice.shared
    let original = device.orientation
    let app = XCUIApplication(bundleIdentifier: "org.dengui.preview.pnavigation")
    device.orientation = .portrait
    app.launch()
    defer {
      app.terminate()
      device.orientation = original
    }
    let profile = app.buttons["profile"].firstMatch
    XCTAssertTrue(profile.waitForExistence(timeout: 10))
    profile.tap()
    let name = app.textFields["name"].firstMatch
    let note = app.textViews["note"].firstMatch
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    XCTAssertEqual(name.label, "Display name")
    XCTAssertEqual(note.label, "Bio")
    XCTAssertGreaterThanOrEqual(name.frame.height, 44)
    let initial = note.frame.height
    XCTAssertGreaterThanOrEqual(initial, 55)
    name.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.06)).tap()
    name.typeText("314")
    XCTAssertEqual(name.value as? String, "314")
    note.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.94)).tap()
    let lines = "1\n2\n3\n4\n5\n6\n7"
    note.typeText(lines)
    XCTAssertEqual(note.value as? String, lines)
    XCTAssertGreaterThan(note.frame.height, initial)
    let height = note.frame.height
    note.typeText("\n8")
    XCTAssertEqual(note.frame.height, height, accuracy: 1)
    app.buttons["saved"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["No saved stories"].firstMatch.waitForExistence(timeout: 5))
    profile.tap()
    XCTAssertTrue(note.waitForExistence(timeout: 5))
    XCTAssertEqual(name.value as? String, "314")
    XCTAssertEqual(note.value as? String, lines + "\n8")
    device.orientation = .landscapeLeft
    XCTAssertTrue(note.wait(for: \.isHittable, toEqual: true, timeout: 8))
    XCTAssertGreaterThan(app.frame.width, app.frame.height)
    if app.frame.width >= 1024 {
      XCTAssertLessThan(profile.frame.maxX, name.frame.minX)
    }
    XCTAssertEqual(note.value as? String, lines + "\n8")
  }
}
