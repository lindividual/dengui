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

  private func makeDgw2ScreenFrame(rev: Int32, itemCount: Int) -> Data {
    var strings: [String] = []
    var strIdx: [String: Int] = [:]
    func intern(_ s: String) -> Int {
      if let idx = strIdx[s] { return idx }
      let idx = strings.count
      strings.append(s)
      strIdx[s] = idx
      return idx
    }
    func writeVarint(_ out: inout [UInt8], _ value: Int) {
      var v = UInt32(bitPattern: Int32(value))
      while v >= 0x80 {
        out.append(UInt8((v & 0x7F) | 0x80))
        v >>= 7
      }
      out.append(UInt8(v))
    }
    func writeI32(_ out: inout [UInt8], _ value: Int32) {
      let le = value.littleEndian
      withUnsafeBytes(of: le) { out.append(contentsOf: $0) }
    }
    func writeU16(_ out: inout [UInt8], _ value: UInt16) {
      let le = value.littleEndian
      withUnsafeBytes(of: le) { out.append(contentsOf: $0) }
    }
    func writeF64(_ out: inout [UInt8], _ value: Double) {
      let le = value.bitPattern.littleEndian
      withUnsafeBytes(of: le) { out.append(contentsOf: $0) }
    }
    func writeTLV(_ out: inout [UInt8], tag: UInt8, payload: [UInt8]) {
      out.append(tag)
      writeI32(&out, Int32(payload.count))
      out.append(contentsOf: payload)
    }

    var body: [UInt8] = []
    writeVarint(&body, intern("main"))
    writeVarint(&body, intern("bench-orders"))
    body.append(0); writeVarint(&body, intern("Orders"))
    body.append(0) // Large
    writeU16(&body, 0) // flags
    writeVarint(&body, 2) // 2 sections
    // section 0
    writeVarint(&body, intern("orders")); body.append(0)
    writeVarint(&body, itemCount)
    body.append(1); body.append(1) // slider with label
    writeVarint(&body, intern("volume"))
    body.append(0); writeVarint(&body, intern("Volume"))
    writeF64(&body, 25.0); writeF64(&body, 0.0); writeF64(&body, 100.0); writeF64(&body, 1.0)
    body.append(0); writeVarint(&body, intern("25%"))
    for i in 1..<itemCount {
      body.append(0); body.append(3) // row with subtitle + value
      writeVarint(&body, intern("row_\(i)"))
      body.append(0); writeVarint(&body, intern("Order #\(i)"))
      body.append(0) // tone default
      body.append(0); writeVarint(&body, intern("Desk \(i % 8)"))
      body.append(0); writeVarint(&body, intern("$\(100 + i)"))
    }
    // section 1
    writeVarint(&body, intern("untouched")); body.append(0)
    writeVarint(&body, 1)
    body.append(0); body.append(2) // row with value
    writeVarint(&body, intern("version"))
    body.append(0); writeVarint(&body, intern("Version"))
    body.append(0) // tone default
    body.append(0); writeVarint(&body, intern("1.0.0"))
    writeVarint(&body, 0) // 0 sheets

    var strTbl: [UInt8] = []
    writeVarint(&strTbl, strings.count)
    for s in strings {
      let b = Array(s.utf8)
      writeVarint(&strTbl, b.count)
      strTbl.append(contentsOf: b)
    }

    var out: [UInt8] = [0x44, 0x47, 0x57, 0x32, 2, 1, 3, 0] // DGW2 v2 StepReply OK|CHANGED
    writeTLV(&out, tag: 0x0A, payload: strTbl)
    var revBuf: [UInt8] = []; writeI32(&revBuf, rev)
    writeTLV(&out, tag: 0x01, payload: revBuf)
    writeTLV(&out, tag: 0x0C, payload: body)
    return Data(out)
  }

  private func makeDgw2PatchFrame(rev: Int32, volume: Double, label: String) -> Data {
    var out: [UInt8] = [0x44, 0x47, 0x57, 0x32, 2, 1, 3, 0]
    func writeVarint(_ buf: inout [UInt8], _ value: Int) {
      var v = UInt32(bitPattern: Int32(value))
      while v >= 0x80 {
        buf.append(UInt8((v & 0x7F) | 0x80))
        v >>= 7
      }
      buf.append(UInt8(v))
    }
    func writeI32(_ buf: inout [UInt8], _ value: Int32) {
      let le = value.littleEndian
      withUnsafeBytes(of: le) { buf.append(contentsOf: $0) }
    }
    func writeF64(_ buf: inout [UInt8], _ value: Double) {
      let le = value.bitPattern.littleEndian
      withUnsafeBytes(of: le) { buf.append(contentsOf: $0) }
    }
    func writeTLV(tag: UInt8, payload: [UInt8]) {
      out.append(tag)
      writeI32(&out, Int32(payload.count))
      out.append(contentsOf: payload)
    }
    var strTbl: [UInt8] = []
    let strs = ["main", "volume", label]
    writeVarint(&strTbl, strs.count)
    for s in strs {
      let b = Array(s.utf8)
      writeVarint(&strTbl, b.count)
      strTbl.append(contentsOf: b)
    }
    writeTLV(tag: 0x0A, payload: strTbl)
    var revBuf: [UInt8] = []; writeI32(&revBuf, rev)
    writeTLV(tag: 0x01, payload: revBuf)
    var body: [UInt8] = []
    writeVarint(&body, 0) // "main"
    writeVarint(&body, 2) // 2 ops
    body.append(0x08); writeVarint(&body, 1); writeF64(&body, volume) // slotNumber("volume")
    body.append(0x09); writeVarint(&body, 1); body.append(1); body.append(0); writeVarint(&body, 2) // slotLabelText("volume", label)
    writeTLV(tag: 0x0D, payload: body)
    return Data(out)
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
      applyRaw: { [weak box] raw in box?.apply(rawSlice: raw) },
      applyBinaryPatch: { [weak box] patch in box?.apply(binaryPatch: patch) }
    )

    // Warmup + measure 500-item full screen decode (single-pass JSON)
    core.applyBridgeStepJSON(fullStepJSON)
    XCTAssertEqual(box.currentScreen.sections.first?.items.count, 500)

    let fullIters = 20
    let fullStart = CFAbsoluteTimeGetCurrent()
    for i in 0..<fullIters {
      let step = makeStepJSON(rev: 2 + i, sliceJSON: screenJSON)
      core.applyBridgeStepJSON(step)
    }
    let fullAvgMs = ((CFAbsoluteTimeGetCurrent() - fullStart) * 1000.0) / Double(fullIters)

    // Measure 500-item full screen decode (zero-JSON DGW2)
    let dgw2Frames = (0..<fullIters).map { i in makeDgw2ScreenFrame(rev: Int32(50 + i), itemCount: 500) }
    core.applyBinaryStep(dgw2Frames[0])
    XCTAssertEqual(box.currentScreen.sections.first?.items.count, 500)
    let dgw2FullStart = CFAbsoluteTimeGetCurrent()
    for i in 0..<fullIters {
      core.applyBinaryStep(dgw2Frames[i])
    }
    let dgw2FullAvgMs = ((CFAbsoluteTimeGetCurrent() - dgw2FullStart) * 1000.0) / Double(fullIters)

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

    // Measure DGW2 zero-JSON $values leaf patch on 500-item screen
    let dgw2PatchFrames = (0..<patchIters).map { i in
      let v = Double((i % 100) + 1)
      return makeDgw2PatchFrame(rev: Int32(500 + i), volume: v, label: "\(Int(v))%")
    }
    let dgw2PatchStart = CFAbsoluteTimeGetCurrent()
    for i in 0..<patchIters {
      core.applyBinaryStep(dgw2PatchFrames[i])
    }
    let dgw2PatchAvgMs = ((CFAbsoluteTimeGetCurrent() - dgw2PatchStart) * 1000.0) / Double(patchIters)
    XCTAssertEqual(box.slots.cell(for: "volume").numberValue, 100.0)

    print(
      String(
        format: "[bench:apple] full_500_json_ms=%.3f full_500_dgw2_ms=%.3f values_patch_json_ms=%.3f values_patch_dgw1_ms=%.3f values_patch_dgw2_ms=%.3f",
        fullAvgMs, dgw2FullAvgMs, jsonPatchAvgMs, binPatchAvgMs, dgw2PatchAvgMs
      )
    )
  }
}
