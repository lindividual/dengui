import CoreGraphics
import Foundation

private var failures = 0

private func fail(_ message: String) {
  failures += 1
  fputs("vector path test failed: \(message)\n", stderr)
}

private func expect(_ condition: Bool, _ message: String) {
  if !condition { fail(message) }
}

private func expectPoint(_ point: CGPoint, _ x: Double, _ y: Double, _ message: String) {
  expect(abs(point.x - x) < 0.0001 && abs(point.y - y) < 0.0001,
         "\(message): expected (\(x), \(y)), got (\(point.x), \(point.y))")
}

private func expectMove(_ data: String, _ x: Double, _ y: Double) {
  let verbs = parseVectorVerbs(data)
  guard verbs.count >= 1, case .move(let point) = verbs[0] else {
    fail("\(data): expected initial move verb, got \(verbs.count) verbs")
    return
  }
  expectPoint(point, x, y, data)
}

@main
struct VectorPathTests {
  static func main() {
    // SVG number grammar regression cases: signs and a second decimal point
    // can implicitly separate adjacent numbers, while exponent signs remain
    // inside the current number.
    expectMove("M1.99.9", 1.99, 0.9)
    expectMove("M.9 1", 0.9, 1.0)
    expectMove("M10-5", 10.0, -5.0)
    expectMove("M10+5", 10.0, 5.0)
    expectMove("M1e-3 2", 0.001, 2.0)
    expectMove("M1e3-4", 1000.0, -4.0)

    // A compact path of the shape commonly shipped in Material Symbols:
    // implicit signs, compact decimals, relative commands and close verbs
    // must not disappear or be misparsed.
    let compact = "M12 2L2 7v10l10 5 10-5V7L12 2zm0 2.18l7.38 3.69L12 11.56 4.62 7.87 12 4.18z"
    expect(parseVectorVerbs(compact).count > 8, "compact material-style path should parse multiple verbs")

    // Aspect-fit scaling: a square 24 viewport inside a 48x24 target uses
    // scale 1 and centers the 24x24 drawing horizontally instead of stretching.
    let square = "M0 0h24v24h-24z"
    let target = CGRect(x: 10, y: 20, width: 48, height: 24)
    let swiftUIBounds = VectorShape(pathData: square, viewport: 24).path(in: target).boundingRect
    expect(abs(swiftUIBounds.minX - 22) < 0.001, "SwiftUI aspect-fit minX should center content")
    expect(abs(swiftUIBounds.minY - 20) < 0.001, "SwiftUI aspect-fit minY")
    expect(abs(swiftUIBounds.width - 24) < 0.001, "SwiftUI aspect-fit width")
    expect(abs(swiftUIBounds.height - 24) < 0.001, "SwiftUI aspect-fit height")

    #if os(macOS)
    let appKitBounds = vectorBezierPath(square, viewport: 24, in: target).bounds
    expect(abs(appKitBounds.minX - 22) < 0.001, "AppKit aspect-fit minX should match SwiftUI")
    expect(abs(appKitBounds.minY - 20) < 0.001, "AppKit aspect-fit minY should match SwiftUI")
    expect(abs(appKitBounds.width - 24) < 0.001, "AppKit aspect-fit width should match SwiftUI")
    expect(abs(appKitBounds.height - 24) < 0.001, "AppKit aspect-fit height should match SwiftUI")
    #endif

    // Rectangular viewBox assets use the shorter target axis for uniform
    // scale and center the unused axis. A 65x29 logo in a 130x58 target is
    // exactly 2x; extra target height centers the painted 58pt band.
    let wide = "M0 0h65v29h-65z"
    let exactWideTarget = CGRect(x: 10, y: 20, width: 130, height: 58)
    let wideBounds = VectorShape(pathData: wide, viewportWidth: 65, viewportHeight: 29)
      .path(in: exactWideTarget).boundingRect
    expect(abs(wideBounds.minX - 10) < 0.001, "rectangular vector exact-fit minX")
    expect(abs(wideBounds.minY - 20) < 0.001, "rectangular vector exact-fit minY")
    expect(abs(wideBounds.width - 130) < 0.001, "rectangular vector exact-fit width")
    expect(abs(wideBounds.height - 58) < 0.001, "rectangular vector exact-fit height")

    let tallTarget = CGRect(x: 0, y: 0, width: 130, height: 100)
    let centeredWideBounds = VectorShape(pathData: wide, viewportWidth: 65, viewportHeight: 29)
      .path(in: tallTarget).boundingRect
    expect(abs(centeredWideBounds.minY - 21) < 0.001, "rectangular vector should center vertically")
    expect(abs(centeredWideBounds.width - 130) < 0.001, "rectangular vector should use width scale")
    expect(abs(centeredWideBounds.height - 58) < 0.001, "rectangular vector height should scale uniformly")

    #if os(macOS)
    let appKitWideBounds = vectorBezierPath(
      wide,
      viewportWidth: 65,
      viewportHeight: 29,
      in: tallTarget
    ).bounds
    expect(abs(appKitWideBounds.minY - centeredWideBounds.minY) < 0.001, "AppKit rectangular minY should match SwiftUI")
    expect(abs(appKitWideBounds.width - centeredWideBounds.width) < 0.001, "AppKit rectangular width should match SwiftUI")
    #endif

    if failures > 0 {
      fputs("\(failures) vector path test(s) failed\n", stderr)
      Foundation.exit(1)
    }
    print("vector path tests passed")
  }
}
