import XCTest
import UIKit

final class CaptureUITests: XCTestCase {
  struct Request: Decodable {
    let bundle: String
    let taps: [String]
    let locale: String
    let rtl: Bool
    let font_scale: Double?
    let reduce_motion: Bool
  }

  @MainActor
  func testCapture() async throws {
    continueAfterFailure = false
    let bundle = Bundle(for: Self.self)
    let options = try XCTUnwrap(bundle.url(forResource: "request", withExtension: "json"))
    let request = try JSONDecoder().decode(Request.self, from: Data(contentsOf: options))
    let app = XCUIApplication(bundleIdentifier: request.bundle)
    app.launchEnvironment["DENGUI_CAPTURE_LOCALE"] = request.locale
    app.launchEnvironment["DENGUI_CAPTURE_RTL"] = request.rtl ? "1" : "0"
    app.launchEnvironment["DENGUI_CAPTURE_REDUCE_MOTION"] = request.reduce_motion ? "1" : "0"
    if let scale = request.font_scale {
      app.launchEnvironment["DENGUI_CAPTURE_FONT_SCALE"] = String(scale)
    }
    app.launch()
    defer { app.terminate() }
    XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))

    let prefix = "dengui:", input = "dengui-input:"
    let controls = app.descendants(matching: .any).matching(
      NSPredicate(format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@", prefix, input)
    )
    for id in request.taps {
      let target = controls.matching(NSPredicate(format: "identifier == %@", prefix + id))
      let matches = target.allElementsBoundByIndex.filter { $0.isHittable }
      guard matches.count == 1, matches[0].isEnabled else {
        continueAfterFailure = true
        XCTFail("Expected one visible, enabled control with ID \(id)")
        return
      }
      matches[0].tap()
    }

    XCTAssertEqual(app.state, .runningForeground)
    let window = app.frame
    func visibleFrames() -> [[String: Any]] {
      var frames: [[String: Any]] = []
      for element in controls.allElementsBoundByIndex where element.isHittable {
        let rect = window.intersection(element.frame)
        let tag = element.identifier
        guard !rect.isEmpty, tag.hasPrefix(prefix) || tag.hasPrefix(input) else { continue }
        frames.append([
          "id": String(tag.dropFirst(tag.hasPrefix(prefix) ? prefix.count : input.count)),
          "x": rect.minX - window.minX, "y": rect.minY - window.minY,
          "width": rect.width, "height": rect.height, "enabled": element.isEnabled
        ])
      }
      return frames
    }
    var frames = visibleFrames()
    var stable = false
    for _ in 0..<6 {
      try await Task.sleep(for: .milliseconds(120))
      let next = visibleFrames()
      if NSArray(array: frames).isEqual(to: next) {
        stable = true
        break
      }
      frames = next
    }
    XCTAssertTrue(stable, "Control frames are still moving")
    XCTAssertEqual(app.state, .runningForeground)
    let image = XCUIScreen.main.screenshot().image
    XCTAssertEqual(app.state, .runningForeground)
    let scale = image.size.width * image.scale / window.width
    XCTAssertEqual(window.minX, 0, accuracy: 1)
    XCTAssertEqual(window.minY, 0, accuracy: 1)
    XCTAssertEqual(image.size.height * image.scale, window.height * scale, accuracy: 1)
    let format = UIGraphicsImageRendererFormat()
    format.scale = scale
    format.opaque = true
    let png = UIGraphicsImageRenderer(size: window.size, format: format).pngData { _ in
      image.draw(in: CGRect(origin: .zero, size: window.size))
    }
    let report: [String: Any] = [
      "ok": true, "kind": "simulator", "controls": frames,
      "width": window.width,
      "height": window.height, "scale": scale
    ]
    for (type, name, bytes) in [
      ("public.png", "dengui-window", png),
      ("public.json", "dengui-report", try JSONSerialization.data(withJSONObject: report))
    ] {
      let item = XCTAttachment(uniformTypeIdentifier: type, name: name, payload: bytes, userInfo: nil)
      item.lifetime = .keepAlways
      add(item)
    }
  }
}
