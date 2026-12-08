import Foundation

/// face 串 -> 身份变量（位切片 + 查表）。
///
/// 变量不是另算的：32 位值每一位都直接喂给某个可见变量，所以随机度不打折，
/// 也不需要 PRNG 或哈希（docs/avatar.md §2）。位段布局的正本是
/// `packages/core/avatar/decode.mbt` 与生成物 `AvatarTables.bitFields`——
/// 两边同源，改布局就升 face 版本位（§4）。
///
/// **与 web 的 `App/web/src/avatar/face.ts` 必须同结果**：这里只做「取位段 + 查表」，
/// 一个字段都不自己推；解码漂了要靠生成物里的 24 条黄金向量当场发现（§8、§11）。
/// 位段表按名字索引一次，之后每字段只查表，不再自己抄 lo / bits：抄一份就会与
/// core 漂开，而漂开的后果要等某张脸画错才发现。
struct FaceVars: Equatable, Sendable {
  /// 低 32 位的那个随机值本身。
  let raw: UInt32
  /// 眼睛基准半宽的倍率（§2「眼睛默认要够大」）。
  let scale: Double
  /// 竖向长宽比：1 = 正圆，越大越是竖胶囊。
  let elong: Double
  /// 眼距 = 眼宽的倍数（不给绝对值，见 §2）。
  let gap: Double
  /// 眼睛中心的纵向基准位（viewBox 单位）。
  let eyeY: Double
  /// 线框厚度，屏幕像素档；0 = 实心（§2）。
  let line: Double
  /// 底色处理下标，对应 `AvatarTables.styles`。
  let style: Int
  /// 色标数 2 / 3；由 Δ 档派生，不占位段（§2）。
  let stops: Int
  /// 色板下标。
  let hue: Int
  /// 该色 Δ 可用窗口里的第几档。
  let dLevel: Int
  /// 两色渐变的第二色方向 ±1。
  let dDir: Int

  /// 按名字索引的位段表。只建一次——生成物不变，运行时不必每字段线性找。
  private static let bitFieldByName: [String: AvatarTables.BitField] = {
    var table: [String: AvatarTables.BitField] = [:]
    for field in AvatarTables.bitFields {
      table[field.name] = field
    }
    return table
  }()

  /// 取 32 位值里从第 lo 位起、宽 n 位的无符号整数。
  private static func slice(_ raw: UInt32, _ name: String) -> Int {
    guard let field = bitFieldByName[name], field.bits < 32 else { return 0 }
    let mask = (UInt32(1) << UInt32(field.bits)) - 1
    return Int((raw >> UInt32(field.lo)) & mask)
  }

  /// face -> 变量。格式不对返回 nil——调用方按「数据损坏」处理：
  /// 画中性占位脸并记日志，**不按 id 兜底推导**（那等于把随机身份偷偷变回
  /// 确定性身份，两套语义比一张灰脸更糟，docs/avatar.md §3）。
  ///
  /// 校验与 `facePattern` 同义：版本位 `1` + 8 位小写十六进制。
  /// 只收小写——与 web 的 `FACE_RE` 同结果；生成端恒小写（§4）。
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

  /// 32 位值 -> face 串（版本位 + 小写 8 位 hex，补零）。与 core 的 `face_of` 同结果。
  static func faceOf(_ raw: UInt32) -> String {
    AvatarTables.faceVersion + String(format: "%08x", raw)
  }
}

extension FaceVars {
  /// 灰底（gris）在色板里的下标。取表而不是写死 10：色板顺序是表的事。
  static let neutralHue: Int = max(0, AvatarTables.palette.firstIndex { $0.id == "gris" } ?? 0)

  /// 缺 face 时的中性占位脸（docs/avatar.md §3）：灰底、默认眼形、无瞳孔。
  ///
  /// 直接写常量而不是 decode 一个固定串——占位脸不能随表一起漂：安全区一改，
  /// 一个「随机」串解出来的大小也跟着变；而它本来就该是「一张灰脸」，
  /// 不属于任何一次抽签。各量取列的中点，保证落在安全区里且读起来不偏不倚。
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

  /// 调用方入口：解不出来就用中性占位脸。
  ///
  /// 日志留给调用方（`FaceView`）——它才知道自己拿到的是「服务端没给」还是
  /// 「串坏了」；`decode` 是纯函数，不偷偷 side effect。
  static func resolve(_ face: String?) -> FaceVars {
    decode(face) ?? neutral
  }
}
