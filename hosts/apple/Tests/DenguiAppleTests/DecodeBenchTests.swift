import Foundation
import XCTest
@testable import DenguiApple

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

    core.applyStepJSON(fullStepJSON)
    XCTAssertEqual(box.currentScreen.sections.first?.items.count, 500)

    let fullIters = 20
    let fullStart = CFAbsoluteTimeGetCurrent()
    for i in 0..<fullIters {
      let step = makeStepJSON(rev: 2 + i, sliceJSON: screenJSON)
      core.applyStepJSON(step)
    }
    let fullAvgMs = ((CFAbsoluteTimeGetCurrent() - fullStart) * 1000.0) / Double(fullIters)

    let patchIters = 100
    let jsonPatchStart = CFAbsoluteTimeGetCurrent()
    for i in 0..<patchIters {
      let v = Double((i % 100) + 1)
      let patchSlice = "{\"$values\":{\"volume\":\(v),\"volume.$label\":\"\(Int(v))%\"}}"
      core.applyStepJSON(makeStepJSON(rev: 100 + i, sliceJSON: patchSlice))
    }
    let jsonPatchAvgMs = ((CFAbsoluteTimeGetCurrent() - jsonPatchStart) * 1000.0) / Double(patchIters)
    XCTAssertEqual(box.slots.cell(for: "volume").numberValue, 100.0)

    print(
      String(
        format: "[bench:apple] full_500_json_ms=%.3f values_patch_json_ms=%.3f",
        fullAvgMs, jsonPatchAvgMs
      )
    )
  }
}
