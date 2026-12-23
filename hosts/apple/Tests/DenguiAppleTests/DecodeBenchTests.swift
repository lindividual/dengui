import Foundation
import XCTest
@testable import DenguiApple

/// Microbenchmark suite for Apple host decode and `$values` patch hot paths.
/// Run with: `swift test --package-path hosts/apple --filter DecodeBenchTests`
final class DecodeBenchTests: XCTestCase {
  private struct BenchVM: Decodable, Equatable, Sendable {
    let step: Int
  }

  private func makeScreenJSON(itemCount: Int) -> String {
    var items: [String] = []
    items.reserveCapacity(itemCount)
    items.append(
      """
      {"kind":"slider","id":"volume","title":{"kind":"literal","text":"Volume"},"value":25.0,"min":0.0,"max":100.0,"step":1.0,"label":{"kind":"literal","text":"25%"},"disabled":false}
      """
    )
    for i in 1..<itemCount {
      items.append(
        """
        {"kind":"row","id":"row_\(i)","title":{"kind":"literal","text":"Order #\(i)"},"subtitle":{"kind":"literal","text":"Desk \(i % 8)"},"value":{"kind":"literal","text":"$\(100 + i)"},"tone":"default","accessory":{"kind":"none"},"disabled":false,"actions":[]}
        """
      )
    }
    let section0 = "{\"id\":\"orders\",\"items\":[\(items.joined(separator: ","))]}"
    let section1 = """
    {"id":"untouched","items":[{"kind":"row","id":"version","title":{"kind":"literal","text":"Version"},"value":{"kind":"literal","text":"1.0.0"},"tone":"default","accessory":{"kind":"none"},"disabled":false,"actions":[]}]}
    """
    return """
    {"id":"bench-orders","title":{"kind":"literal","text":"Orders"},"title_mode":"large","sections":[\(section0),\(section1)],"sheets":[]}
    """
  }

  private func makeStepJSON(rev: Int, sliceJSON: String) -> String {
    """
    {"version":2,"ok":true,"rev":\(rev),"changed":true,"view_model":{"step":\(rev)},"effects":[],"pending_effects":0,"sub_ops":[],"active_subscriptions":0,"changed_slices":["main"],"slices":{"main":\(sliceJSON)}}
    """
  }

  private func makeBinaryStepFrame(rev: Int32, sliceKey: String, sliceJSON: String) -> Data {
    var out = Data([0x44, 0x47, 0x57, 0x31, 1, 1, 3, 0]) // DGW1 v1 StepReply OK|CHANGED
    func appendLE(_ v: Int32) {
      var le = v.littleEndian
      withUnsafeBytes(of: &le) { out.append(contentsOf: $0) }
    }
    func appendU16LE(_ v: UInt16) {
      var le = v.littleEndian
      withUnsafeBytes(of: &le) { out.append(contentsOf: $0) }
    }
    // TAG_REV = 0x01
    out.append(0x01)
    appendLE(4)
    appendLE(rev)
    // TAG_SLICE_ENTRY = 0x05
    let keyBytes = Data(sliceKey.utf8)
    let valBytes = Data(sliceJSON.utf8)
    out.append(0x05)
    appendLE(Int32(2 + keyBytes.count + valBytes.count))
    appendU16LE(UInt16(keyBytes.count))
    out.append(keyBytes)
    out.append(valBytes)
    return out
  }

  @MainActor
  func testDecodeAndValuesPatchMicrobenchmarks() {
    let screenJSON = makeScreenJSON(itemCount: 500)
    let fullStepJSON = makeStepJSON(rev: 1, sliceJSON: screenJSON)

    let core = DengCore<BenchVM>(initial: BenchVM(step: 0))
    let box = DengScreenBox()
    core.observeScreen(
      key: "main",
      owner: box,
      as: DengUiScreen.self,
      applyDecoded: { [weak box] screen in box?.apply(decoded: screen) },
      applyRaw: { [weak box] raw in box?.apply(rawSlice: raw) }
    )

    // Warmup + measure 500-item full screen decode (single-pass)
    core.applyBridgeStepJSON(fullStepJSON)
    XCTAssertEqual(box.currentScreen.sections.first?.items.count, 500)

    let fullIters = 20
    let fullStart = CFAbsoluteTimeGetCurrent()
    for i in 0..<fullIters {
      let step = makeStepJSON(rev: 2 + i, sliceJSON: screenJSON)
      core.applyBridgeStepJSON(step)
    }
    let fullAvgMs = ((CFAbsoluteTimeGetCurrent() - fullStart) * 1000.0) / Double(fullIters)

    // Measure JSON $values leaf patch on 500-item screen
    let patchIters = 100
    let jsonPatchStart = CFAbsoluteTimeGetCurrent()
    for i in 0..<patchIters {
      let v = Double((i % 100) + 1)
      let patchSlice = "{\"$values\":{\"volume\":\(v),\"volume.$label\":\"\(Int(v))%\"}}"
      core.applyBridgeStepJSON(makeStepJSON(rev: 100 + i, sliceJSON: patchSlice))
    }
    let jsonPatchAvgMs = ((CFAbsoluteTimeGetCurrent() - jsonPatchStart) * 1000.0) / Double(patchIters)
    XCTAssertEqual(box.slots.cell(for: "volume").numberValue, 100.0)

    // Measure DGW1 binary $values leaf patch on 500-item screen
    let binPatchStart = CFAbsoluteTimeGetCurrent()
    for i in 0..<patchIters {
      let v = Double((i % 100) + 1)
      let patchSlice = "{\"$values\":{\"volume\":\(v),\"volume.$label\":\"\(Int(v))%\"}}"
      let frame = makeBinaryStepFrame(rev: Int32(300 + i), sliceKey: "main", sliceJSON: patchSlice)
      core.applyBinaryStep(frame)
    }
    let binPatchAvgMs = ((CFAbsoluteTimeGetCurrent() - binPatchStart) * 1000.0) / Double(patchIters)
    XCTAssertEqual(box.slots.cell(for: "volume").numberValue, 100.0)

    print(
      String(
        format: "[bench:apple] full_500_json_ms=%.3f values_patch_json_ms=%.3f values_patch_dgw1_ms=%.3f",
        fullAvgMs, jsonPatchAvgMs, binPatchAvgMs
      )
    )
  }
}
