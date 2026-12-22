import XCTest

final class Checks: XCTestCase {
  func testLab() {
    let app = XCUIApplication(bundleIdentifier: "org.dengui.gesturelab")
    app.launch()
    sleep(2)
    func pt(_ x: Double, _ y: Double) -> XCUICoordinate {
      app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }
    var expected = [
      "#1   Page refresh", "#1   Page refresh", "#1   Page refresh", "#1   Button", "#2   Drag",
      "#3   Feed refresh", "#4   Canvas", "#5   Pinch", "#6   Rotate",
    ]
    func report() {
      sleep(1)
      print("LAB", app.staticTexts.allElementsBoundByIndex.map { $0.label }.prefix(5))
      XCTAssertTrue(app.staticTexts[expected.removeFirst()].exists)
    }
    pt(0.5, 0.20).press(forDuration: 0.05, thenDragTo: pt(0.5, 0.78))
    report()
    pt(0.5, 0.62).press(forDuration: 0.05, thenDragTo: pt(0.5, 0.34))
    report()
    pt(0.5, 0.45).press(forDuration: 0.05, thenDragTo: pt(0.5, 0.56))
    report()
    app.terminate()
    app.launch()
    sleep(1)
    pt(0.5, 0.395).tap()
    report()
    pt(0.8, 0.395).press(forDuration: 0.05, thenDragTo: pt(0.2, 0.395))
    report()
    pt(0.5, 0.51).press(forDuration: 0.05, thenDragTo: pt(0.5, 0.9))
    report()
    pt(0.85, 0.50).press(forDuration: 0.05, thenDragTo: pt(0.1, 0.50))
    report()
    app.staticTexts["Pinch + rotate"].pinch(withScale: 2, velocity: 1)
    report()
    app.staticTexts["Pinch + rotate"].rotate(CGFloat.pi / 3, withVelocity: 1)
    report()
  }
}
