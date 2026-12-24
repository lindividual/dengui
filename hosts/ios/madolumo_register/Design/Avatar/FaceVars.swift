import Foundation

struct FaceVars: Equatable, Sendable {
  let raw: UInt32
  let scale: Double
  let elong: Double
  let gap: Double
  let eyeY: Double
  let line: Double
  let style: Int
  let stops: Int
  let hue: Int
  let dLevel: Int
  let dDir: Int

  private static let bitFieldByName: [String: AvatarTables.BitField] = {
    var table: [String: AvatarTables.BitField] = [:]
    for field in AvatarTables.bitFields {
      table[field.name] = field
    }
    return table
  }()

  private static func slice(_ raw: UInt32, _ name: String) -> Int {
    guard let field = bitFieldByName[name], field.bits < 32 else { return 0 }
    let mask = (UInt32(1) << UInt32(field.bits)) - 1
    return Int((raw >> UInt32(field.lo)) & mask)
  }

  static func decode(_ face: String?) -> FaceVars? {
    guard let face, face.count == 9, face.first == "1" else { return nil }
    let hex = face.dropFirst()
    guard hex.allSatisfy({ ch in
      ch.isASCII && (ch.isNumber || ("a"..."f").contains(ch))
    }), let raw = UInt32(hex, radix: 16) else { return nil }

    let g = AvatarTables.geometry
    let scale = g.scaleMin + (g.scaleMax - g.scaleMin) * Double(slice(raw, "scale")) / 15
    let elong = g.elongMin + (Double(slice(raw, "elong")) / 31) * (g.elongMax - g.elongMin)
    let gap = g.gapMin + ((g.gapMax - g.gapMin) * Double(slice(raw, "gap"))) / 15
    let eyeY = g.eyeYMin + ((g.eyeYMax - g.eyeYMin) * Double(slice(raw, "eyeY"))) / 15
    let lineIndex = AvatarTables.weights.line[slice(raw, "line")]
    let hueIndex = AvatarTables.weights.hue[slice(raw, "hue")]
    let dLevel = slice(raw, "dLevel")
    return FaceVars(
      raw: raw,
      scale: scale,
      elong: elong,
      gap: gap,
      eyeY: eyeY,
      line: g.lines[lineIndex],
      style: slice(raw, "style"),
      stops: dLevel < AvatarTables.threeBelowLevel ? 3 : 2,
      hue: hueIndex,
      dLevel: dLevel,
      dDir: slice(raw, "dDir") == 1 ? 1 : -1
    )
  }

  static func faceOf(_ raw: UInt32) -> String {
    AvatarTables.faceVersion + String(format: "%08x", raw)
  }
}

extension FaceVars {
  static let neutralHue: Int = max(0, AvatarTables.palette.firstIndex { $0.id == "gris" } ?? 0)

  static let neutral = FaceVars(
    raw: 0,
    scale: (AvatarTables.geometry.scaleMin + AvatarTables.geometry.scaleMax) / 2,
    elong: AvatarTables.geometry.elongMin,
    gap: (AvatarTables.geometry.gapMin + AvatarTables.geometry.gapMax) / 2,
    eyeY: (AvatarTables.geometry.eyeYMin + AvatarTables.geometry.eyeYMax) / 2,
    line: 0,
    style: 0,
    stops: 2,
    hue: neutralHue,
    dLevel: 0,
    dDir: 1
  )

  static func resolve(_ face: String?) -> FaceVars {
    decode(face) ?? neutral
  }
}
