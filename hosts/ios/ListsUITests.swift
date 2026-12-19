import XCTest

@MainActor
final class ListsUITests: XCTestCase {
  func testListGestures() {
    continueAfterFailure = false
    let app = XCUIApplication(bundleIdentifier: "org.dengui.preview.plists")
    app.launch()
    defer { app.terminate() }
    XCTAssertTrue(app.staticTexts["Queue"].firstMatch.waitForExistence(timeout: 10))
    func point(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
      app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }
    func record(_ name: String) {
      let image = XCTAttachment(screenshot: app.screenshot())
      image.name = name
      image.lifetime = .keepAlways
      add(image)
    }
    func text(_ label: String) -> XCUIElement { app.staticTexts[label].firstMatch }
    func move(_ id: String, to target: String) {
      let handle = app.images["reorder-" + id].firstMatch
      XCTAssertTrue(handle.waitForExistence(timeout: 3))
      let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      let end = app.images["reorder-" + target].firstMatch
        .coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      start.press(forDuration: 0.5, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.25)
    }
    func checkOrder(_ names: [String]) {
      let positions = names.map { text($0).frame.midY }
      XCTAssertEqual(positions.sorted(), positions)
      XCTAssertEqual(Set(positions).count, names.count)
    }
    record("start")
    move("Plan", to: "Review")
    record("moved")
    checkOrder(["Build", "Review", "Plan", "Ship"])
    move("Ship", to: "Build")
    checkOrder(["Ship", "Build", "Review", "Plan"])
    let sort = app.buttons["Latency"].firstMatch
    XCTAssertGreaterThanOrEqual(sort.frame.height, 44)
    sort.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.25)).tap()
    XCTAssertLessThan(text("Node 24").frame.minY, text("Node 23").frame.minY)
    text("Node 24").tap()
    XCTAssertTrue(text("Selected Node 24").waitForExistence(timeout: 3))
    record("sorted")
    sort.tap()
    XCTAssertLessThan(text("Node 1").frame.minY, text("Node 2").frame.minY)
    XCTAssertGreaterThan(text("Location").frame.minX, app.frame.width)
    point(0.84, 0.75).press(forDuration: 0.1, thenDragTo: point(0.1, 0.75))
    XCTAssertTrue(text("Location").isHittable)
    text("Region 2").tap()
    XCTAssertTrue(text("Selected Node 2").waitForExistence(timeout: 3))
    record("wide")
    var pinned: CGFloat = 0
    for i in 1...6 {
      point(0.42, 0.81).press(forDuration: 0.1, thenDragTo: point(0.42, 0.43),
                              withVelocity: .slow, thenHoldForDuration: 0.35)
      record("scroll-\(i)")
      if i == 1 {
        pinned = text("Queue").frame.midY
        XCTAssertGreaterThan(pinned, 0)
        XCTAssertLessThan(pinned, 110)
      }
      if i == 2 || i == 3 {
        XCTAssertEqual(text("Selected Node 2").frame.midY, pinned, accuracy: 2)
      }
    }
    XCTAssertTrue(text("Log 17").isHittable)
    XCTAssertFalse(text("Selected Node 2").isHittable)
    let anchor = text("Log 13")
    XCTAssertTrue(anchor.isHittable)
    let offset = anchor.frame.midY
    let edit = app.buttons["edit"].firstMatch
    XCTAssertEqual(edit.frame.height, 52, accuracy: 1, "Primary glass button outer height")
    edit.tap()
    let picker = app.buttons["country"].firstMatch
    XCTAssertTrue(picker.wait(for: \.isHittable, toEqual: true, timeout: 5))
    picker.tap()
    let search = app.textFields["Find country"].firstMatch
    XCTAssertTrue(search.waitForExistence(timeout: 5))
    search.tap()
    search.typeText("jap")
    XCTAssertFalse(app.buttons["France"].firstMatch.exists)
    app.buttons["Japan"].firstMatch.tap()

    let code = app.textFields["code"].firstMatch
    XCTAssertTrue(code.wait(for: \.isHittable, toEqual: true, timeout: 5))
    code.tap()
    code.typeText("42\n")
    XCTAssertTrue(text("Enter three digits").waitForExistence(timeout: 3))
    record("invalid")
    code.tap()
    code.typeText("7")
    XCTAssertFalse(text("Enter three digits").exists)
    code.typeText("\n")
    XCTAssertTrue(text("Saved 427 jp").waitForExistence(timeout: 3))
    record("saved")

    let back = app.buttons["back"].firstMatch
    XCTAssertEqual(back.label, "Return to log")
    XCTAssertEqual(back.frame.height, 52, accuracy: 1, "Custom-label glass button outer height")
    back.tap()
    XCTAssertTrue(anchor.wait(for: \.isHittable, toEqual: true, timeout: 5))
    XCTAssertEqual(anchor.frame.midY, offset, accuracy: 3)
    XCTAssertTrue(text("Log 17").isHittable)
    XCTAssertFalse(text("Queue").isHittable)
    record("restored")
    edit.tap()
    XCTAssertTrue(text("Saved 427 jp").waitForExistence(timeout: 5))
    XCTAssertEqual(code.value as? String, "427")
  }
}
