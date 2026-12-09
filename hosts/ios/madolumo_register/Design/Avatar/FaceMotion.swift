import Foundation
import SwiftUI

/// 头像动效：眨眼日历 + 神态形变状态机 + 帧几何 + 帧几何的换算工具。
///
/// 三端读同一份表（docs/avatar.md §7），这里只做「什么时候到哪」的调度——
/// 调度不退化成数据（§7 末段：不进表的是各端的时钟、离屏、Reduce Motion）。
/// 一条不变量贯穿本文件：**形状与参数在同一帧换，而那一帧是眨眼缩成的圆点帧**
///（§6）——所以神态形变不是交叉淡入，跨形状的切换也不能先跳到目标参数。
///
/// 与 web 的 `App/web/src/avatar/motion.ts` 逐字段同源；分帧向量（2592 条）对拍
/// 是两端不分叉的唯一保证（§7 末段、§11 iOS 行）。
enum FaceMotion {
  static let tau = Double.pi * 2

  // MARK: - 神态

  /// 按 id 取神态；未知 id 回落到 neutre（与 core 的 `expr_of` 同语义）。
  static func expressionOf(_ id: String) -> AvatarTables.Expression {
    AvatarTables.expressions.first { $0.id == id } ?? AvatarTables.expressions[0]
  }

  /// 该神态画成哪种轮廓（只看共享 bend，单眼 bend 不改形态，与 core 的 `mode_for` 一致）。
  static func modeFor(_ id: String) -> EyeMode {
    abs(expressionOf(id).bend ?? 0) >= AvatarTables.geometry.arcBend ? .arc : .capsule
  }

  /// 一个通道的取值：这只眼的覆盖 > 神态共享值 > 默认值（稀疏覆盖，§5）。
  private enum TweakKey {
    case eh, ew, eyeY, squint, bend, gx, gy

    func value(_ t: AvatarTables.EyeTweak?) -> Double? {
      guard let t else { return nil }
      switch self {
      case .eh: return t.eh
      case .ew: return t.ew
      case .eyeY: return t.eyeY
      case .squint: return t.squint
      case .bend: return t.bend
      case .gx: return t.gx
      case .gy: return t.gy
      }
    }

    func value(_ e: AvatarTables.Expression) -> Double? {
      switch self {
      case .eh: return e.eh
      case .ew: return e.ew
      case .eyeY: return e.eyeY
      case .squint: return e.squint
      case .bend: return e.bend
      case .gx: return e.gx
      case .gy: return e.gy
      }
    }

    var defaultValue: Double {
      let d = AvatarTables.defaults
      switch self {
      case .eh: return d.eh ?? 1
      case .ew: return d.ew ?? 1
      case .eyeY: return d.eyeY ?? 0
      case .squint: return d.squint ?? 0
      case .bend: return d.bend ?? 0
      case .gx: return d.gx ?? 0
      case .gy: return d.gy ?? 0
      }
    }
  }

  private static func channel(
    _ tweak: AvatarTables.EyeTweak?,
    _ ex: AvatarTables.Expression,
    _ key: TweakKey
  ) -> Double {
    if let v = key.value(tweak) { return v }
    if let v = key.value(ex) { return v }
    return key.defaultValue
  }

  // MARK: - 一只眼睛的几何

  /// 一只眼睛的几何。字段与 core 的 `EyeGeom` 对齐，渲染器只读它。
  ///
  /// 竖向：长轴在垂直方向，elong=1 是正圆。眨眼 = 缩成一颗圆点（不是压成一条缝）：
  /// 圆点在两种形状模式里长得一样，所以跨形状的切换放在这一帧做，突变永远看不见（§6）。
  struct EyeParams: Equatable, Sendable {
    var cx: Double
    var cy: Double
    var halfW: Double
    var halfH: Double
    var halfH0: Double
    var open: Double
    /// 圆点化程度 0..1：1 = 已经缩成圆点。
    var dot: Double
    var rx: Double
    var line: Double
    var bend: Double
    var squint: Double
    var mode: EyeMode
  }

  /// 动效的四个通道在某时刻的取值。
  struct MotionFrame: Equatable, Sendable {
    var blink: Double
    var breath: Double
    var gazeX: Double
    var gazeY: Double

    /// 静止帧（frozen / Reduce Motion 用）。
    static let still = MotionFrame(blink: 0, breath: 0, gazeX: 0, gazeY: 0)
  }

  /// side: -1 左 / +1 右；mode 是神态该用的轮廓。blink/breath/gaze 是这一帧的取值。
  static func eyeParams(
    _ vars: FaceVars,
    mood: String,
    side: Int,
    mode: EyeMode,
    frame: MotionFrame,
    px: Double
  ) -> EyeParams {
    let ex = expressionOf(mood)
    let tweak = side < 0 ? ex.eyeL : ex.eyeR
    let eh = channel(tweak, ex, .eh)
    let ew = channel(tweak, ex, .ew)
    let eyeY = channel(tweak, ex, .eyeY)
    let squint = channel(tweak, ex, .squint)
    let bend = channel(tweak, ex, .bend)
    let gx = channel(tweak, ex, .gx)
    let gy = channel(tweak, ex, .gy)

    let base = AvatarTables.geometry.eyeBase * vars.scale
    let ar = vars.elong.squareRoot()
    let hw0 = (base / ar) * ew
    let hh0 = base * ar
    let open = max(0.1, eh * (1 - frame.blink * 0.9))
    var dot = min(1, max(0, (frame.blink - 0.15) / 0.85))
    dot = dot * dot * (3 - 2 * dot)
    let rDot = max(min(hw0, hh0) * 0.62, 1)
    let halfW = hw0 * (1 - dot) + rDot * dot
    let halfH = hh0 * open * (1 - dot) + rDot * dot
    // 没有瞳孔，「往哪看」就靠整只眼睛平移（§5）。
    let gzx = (gx + frame.gazeX) * hw0 * 1.6
    let gzy = (gy + frame.gazeY) * hh0 * 0.9
    let cy = vars.eyeY + eyeY + frame.breath + gzy
    // 间距按没眨眼时的眼宽算，眨眼时眼睛不会往中间跑。
    // 小尺寸上两只眼睛会粘在一起，所以内距（屏幕像素）给一条下限——与 core 的
    // eye_geometry 同一行公式，比例眼距只在眼睛够大时才说了算。
    let innerGap = max(2 * hw0 * vars.gap, AvatarTables.geometry.gapMinPx * px)
    return EyeParams(
      cx: hw0 + innerGap / 2 + gzx,
      cy: cy,
      halfW: halfW,
      halfH: halfH,
      halfH0: hh0,
      open: open,
      dot: dot,
      rx: min(halfW, halfH),
      line: vars.line,
      bend: bend,
      squint: squint,
      // 缩成圆点时两种轮廓本来就同形，直接按胶囊画（§6）。
      mode: dot > 0.55 ? .capsule : mode
    )
  }

  /// 参数插值：神态形变是同一只眼的参数在插值，不是两张图交叉淡入（§6）。
  static func lerpParams(_ a: EyeParams, _ b: EyeParams, _ k: Double) -> EyeParams {
    func mix(_ x: Double, _ y: Double) -> Double { x + (y - x) * k }
    return EyeParams(
      cx: mix(a.cx, b.cx),
      cy: mix(a.cy, b.cy),
      halfW: mix(a.halfW, b.halfW),
      halfH: mix(a.halfH, b.halfH),
      halfH0: mix(a.halfH0, b.halfH0),
      open: mix(a.open, b.open),
      dot: mix(a.dot, b.dot),
      rx: mix(a.rx, b.rx),
      line: mix(a.line, b.line),
      bend: mix(a.bend, b.bend),
      squint: mix(a.squint, b.squint),
      mode: b.mode
    )
  }

  // MARK: - 呼吸与视线漂移

  /// 呼吸：部件纵向正弦位移；只动部件不动轮廓（§6）。
  static func breathAt(_ t: Double) -> Double {
    sin((t / AvatarTables.motion.breathPeriodS) * tau) * AvatarTables.motion.breathAmplitude
  }

  /// 视线漂移：两个不同周期的正弦，不走同一个周期才不像机械摆动（§6）。
  static func gazeAt(_ t: Double) -> (x: Double, y: Double) {
    (
      x: sin((t / AvatarTables.motion.gazeXPeriodS) * tau) * AvatarTables.motion.gazeXAmplitude,
      y: cos((t / AvatarTables.motion.gazeYPeriodS) * tau) * AvatarTables.motion.gazeYAmplitude
    )
  }

  // MARK: - 眨眼日历

  /// 与 web 同源的三十二位混合：把 raw 与序号打散成 0..1 的相位 / 概率。
  ///
  /// 乘法的溢出是**约定**（JS 的 `Math.imul` 就是取低 32 位），所以这里用
  /// `&*` 回绕而不是报错——换成普通 `*` 会因溢出直接 trap。
  private static func blinkHash(_ raw: UInt32) -> (Int) -> Double {
    { n in
      var x = raw ^ UInt32(truncatingIfNeeded: n)
      x = (x ^ (x >> 15)) &* 2246822519
      x = (x ^ (x >> 13)) &* 3266489917
      return Double(x ^ (x >> 16)) / 4294967296
    }
  }

  /// 一个 face 的眨眼时刻序列（前 count 次）。相位与间隔都由 raw 派生，
  /// 所以一屏头像不同时眨（§6）；连眨概率、间隔范围、相位跨度全部取自动效表（§7）。
  static func blinkTimes(_ raw: UInt32, count: Int = 64) -> [Double] {
    let hash = blinkHash(raw)
    let motion = AvatarTables.motion
    let span = motion.blinkIntervalMaxS - motion.blinkIntervalMinS
    var times: [Double] = []
    var t = hash(1) * motion.blinkPhaseSpanS
    for i in 0..<count {
      times.append(t)
      t += motion.blinkIntervalMinS + span * hash(i + 2)
      if hash(i + 40) < motion.doubleBlinkProb { t += motion.doubleBlinkGapS }
    }
    return times
  }

  /// 单次眨眼的归一化幅度：闭（blinkCloseMs）→ 持（blinkHoldMs）→ 睁（blinkOpenMs）。
  /// 闭比睁快（§6）——反过来像机械。两段都取自表。
  static func blinkValueAt(_ times: [Double], _ t: Double) -> Double {
    let motion = AvatarTables.motion
    let close = Double(motion.blinkCloseMs) / 1000
    let hold = Double(motion.blinkHoldMs) / 1000
    let open = Double(motion.blinkOpenMs) / 1000
    let total = close + hold + open
    var value = 0.0
    for at in times {
      let dt = t - at
      if dt < 0 || dt >= total { continue }
      value = dt < close ? dt / close : (dt < close + hold ? 1 : 1 - (dt - close - hold) / open)
    }
    return value
  }

  /// 按需延展、按需修剪的眨眼日历。时间是单调推进的，所以每帧只看眼前这一小段——
  /// 预生成一张无限表要么算不完，要么把内存耗在几小时后才会用到的事件上。
  final class BlinkCalendar {
    let raw: UInt32
    private let hash: (Int) -> Double
    private var times: [Double]
    private var intervals = 0

    init(raw: UInt32) {
      self.raw = raw
      self.hash = FaceMotion.blinkHash(raw)
      self.times = [hash(1) * AvatarTables.motion.blinkPhaseSpanS]
    }

    func valueAt(_ t: Double) -> Double {
      extendTo(t)
      return FaceMotion.blinkValueAt(times, t)
    }

    private func extendTo(_ t: Double) {
      let motion = AvatarTables.motion
      let span = motion.blinkIntervalMaxS - motion.blinkIntervalMinS
      while (times.last ?? 0) < t + 0.5 {
        var next = (times.last ?? 0) + motion.blinkIntervalMinS + span * hash(intervals + 2)
        if hash(intervals + 40) < motion.doubleBlinkProb { next += motion.doubleBlinkGapS }
        intervals += 1
        times.append(next)
      }
      while times.count > 1 && (times.first ?? 0) < t - 0.5 { times.removeFirst() }
    }
  }

  // MARK: - 神态形变状态机

  /// 三次贝塞尔缓动（控制点取自表）。曲线不进表，三端手感就会慢慢漂（§7）。
  ///
  /// 与 web 同一段牛顿迭代：控制点的 x 单调，这组曲线在 0 处斜率不为零，
  /// 8 次足够收敛到 1e-7。**不换成 SVG 的 SMIL / CSS easing 名字**——那些是
  /// 另一套参数化，同一个「缓出」两端会差几帧。
  static func cubicBezier(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> @Sendable (Double) -> Double {
    let ax = 3 * x1 - 3 * x2 + 1
    let bx = 3 * x2 - 6 * x1
    let cx = 3 * x1
    let ay = 3 * y1 - 3 * y2 + 1
    let by = 3 * y2 - 6 * y1
    let cy = 3 * y1
    // `@Sendable`：这些局部函数被下面那个 `@Sendable` 闭包捕获，标上才算并发安全。
    @Sendable func sampleX(_ s: Double) -> Double { ((ax * s + bx) * s + cx) * s }
    @Sendable func sampleY(_ s: Double) -> Double { ((ay * s + by) * s + cy) * s }
    @Sendable func slopeX(_ s: Double) -> Double { (3 * ax * s + 2 * bx) * s + cx }
    return { x in
      if x <= 0 { return 0 }
      if x >= 1 { return 1 }
      var s = x
      for _ in 0..<8 {
        let dx = sampleX(s) - x
        if abs(dx) < 1e-7 { break }
        let slope = slopeX(s)
        if abs(slope) < 1e-7 { break }
        s -= dx / slope
      }
      s = min(1, max(0, s))
      return sampleY(s)
    }
  }

  /// 表里的贝塞尔控制点映射成 SwiftUI 的原生缓动（§7、plan 4.2）。
  ///
  /// 渲染器内部的形变采样走 `cubicBezier`（分帧对拍要能拿到确定值），
  /// 而由 SwiftUI 自己插值的属性（揭晓的淡入）用这条——同一条曲线，两种驱动方式。
  static var morphTimingCurve: Animation {
    let e = AvatarTables.motion.morphEase
    return .timingCurve(e[0], e[1], e[2], e[3], duration: Double(AvatarTables.motion.morphMs) / 1000)
  }

  /// 等形状等太久就别等了：形状不能让人等（§6）。
  static var switchWaitLimitS: Double { AvatarTables.motion.crossShapeMaxWaitS }

  /// 形变采样：渲染器据此决定画哪两个神态、插值到几分、用哪种轮廓。
  struct MorphSample: Equatable, Sendable {
    /// 当前正在画的神态。等换形期间它停在**旧**神态上。
    var applied: String
    /// 正在趋近的神态。
    var target: String
    /// 参数插值系数 0..1（已过缓动）。形状与参数同帧换时 k=1。
    var k: Double
    var mode: EyeMode
    /// true = 正在等一次眨眼来换形状（此时参数必须停在 applied 上）。
    var waitBlink: Bool
  }

  /// 神态形变状态机。
  ///
  /// 同形状：450ms 参数插值（时长与控制点取自表）。
  /// 跨形状：等眨眼缩成圆点的那一帧再换形状与参数；等超过 crossShapeMaxWaitS 直接换。
  /// **等换形期间 applied 不动、k=0、mode 不变**——形状还是旧的（弧眼）、
  /// 参数先跳到目标（比如生气的 bend=0），画出来就是一条不闭合的浅弧（§6）。
  final class MoodMorph {
    private(set) var applied: String
    private(set) var target: String
    private(set) var mode: EyeMode
    private var blend = 1.0
    private var blendStart = 0.0
    private(set) var waitBlink = false
    private var sinceTarget = 0.0

    init(mood: String) {
      applied = mood
      target = mood
      mode = FaceMotion.modeFor(mood)
    }

    /// mood 变了。reduceMotion 下不走插值也不等眨眼——神态直接换帧（§6）。
    func request(_ mood: String, reduceMotion: Bool, t: Double) {
      if mood == target { return }
      target = mood
      sinceTarget = t
      if reduceMotion {
        applyTarget()
        return
      }
      if FaceMotion.modeFor(mood) != mode {
        waitBlink = true
        blend = 1
        return
      }
      blend = 0
      blendStart = t
    }

    /// 推进状态机并给出这一帧该画的参数。
    func sample(t: Double, blink: Double, reduceMotion: Bool) -> MorphSample {
      let motion = AvatarTables.motion
      if reduceMotion {
        applyTarget()
      } else {
        if waitBlink && blink > motion.crossShapeBlink { applyTarget() }
        if waitBlink && t - sinceTarget > FaceMotion.switchWaitLimitS { applyTarget() }
        if !waitBlink && blend < 1 {
          blend = min(1, (t - blendStart) / (Double(motion.morphMs) / 1000))
          if blend >= 1 { applied = target }
        }
      }
      let k = waitBlink ? 0 : (blend < 1 ? FaceMotion.morphEase(blend) : 1)
      return MorphSample(applied: applied, target: target, k: k, mode: mode, waitBlink: waitBlink)
    }

    private func applyTarget() {
      applied = target
      mode = FaceMotion.modeFor(target)
      blend = 1
      waitBlink = false
    }
  }

  /// 形变缓动函数（控制点取自表）。只算一次。
  ///
  /// `@Sendable`：它只捕获表中的常量，标上才允许作为全局 `let` 存在
  ///（Swift 6 里非 Sendable 的函数类型不能是 static let）。
  static let morphEase: @Sendable (Double) -> Double = {
    let e = AvatarTables.motion.morphEase
    return cubicBezier(e[0], e[1], e[2], e[3])
  }()

  // MARK: - 尺寸换算

  /// A · 脸占槽位的比例，按尺寸给。小档不留白、大档留 14%（§1 与 plan §4.2 A）。
  /// 判据：留白只改脸与槽位的比例，不改脸内部任何比例。
  static func insetAt(_ size: Double) -> Double {
    let g = AvatarTables.geometry
    if size <= Double(g.insetSmallMax) { return 1 }
    if size >= Double(g.insetLargeMin) { return g.faceInset }
    let span = Double(g.insetLargeMin - g.insetSmallMax)
    return 1 - (1 - g.faceInset) * ((size - Double(g.insetSmallMax)) / span)
  }

  /// 一个屏幕像素等于多少 viewBox 单位。脸只占槽位的 inset，
  /// 换算要按「脸的屏幕尺寸」算，否则描边会在屏幕上变细、下限也就不成立了。
  static func pxScale(_ size: Double) -> Double {
    100 / (size * insetAt(size))
  }

  /// 弧眼的高度比例：base + gain*bend，钳到 [min, max]——四个数都在表里，
  /// 三端写死一个就会漂。下限从 0.35 抬到 0.62，浅弯不再读成断线。
  static func arcDepth(_ bend: Double) -> Double {
    let g = AvatarTables.geometry
    return min(g.arcDepthMax, max(g.arcDepthMin, g.arcDepthBase + g.arcDepthGain * bend))
  }

  /// 线框眼的有效框厚（viewBox 单位）：先把名义框厚（屏幕像素定档）压到
  /// 「孔至少占眼睛短边的 wireHoleRatio」，再抬到 wireMinPx 个屏幕像素。
  /// 小尺寸的框因此可以更细，但不会消失。实心眼（line=0）返回 0。
  static func wireWidth(_ halfMin: Double, _ line: Double, _ px: Double) -> Double {
    if line <= 0 { return 0 }
    let g = AvatarTables.geometry
    let nominal = line * px
    let cap = 2 * halfMin * (1 - g.wireHoleRatio)
    return max(min(nominal, cap), g.wireMinPx * px)
  }

  /// 一只眼的描边宽度（viewBox 单位），与 core 的 `stroke_width` 逐字段一致。
  static func strokeWidth(_ p: EyeParams, _ px: Double) -> Double {
    let hw = max(p.halfW, 0.7)
    let hh = max(p.halfH, 0.7)
    if p.mode == .arc {
      let t = p.line > 0 ? p.line * px : 0
      let base = t > 0.02 ? max(t, px) : min(hw, hh) * 0.62
      return max(base, AvatarTables.geometry.strokeFloorPx * px)
    }
    return wireWidth(min(hw, hh), p.line, px)
  }

  /// 一只眼睛离自己中心最远的点：按真实轮廓 + 半个描边算，不拿外接方框吓自己。
  static func eyeReach(_ p: EyeParams, _ px: Double) -> Double {
    let hw = max(p.halfW, 0.7)
    let hh = max(p.halfH, 0.7)
    if p.mode == .arc {
      let capH = hh * arcDepth(p.bend)
      let r2 = min(hw, capH)
      let bot = -hh + 2 * capH
      let dx = max(0, hw - r2)
      let dy = max(0, hh - r2)
      let corner = (dx * dx + dy * dy).squareRoot() + r2
      return max(corner, (hw * hw + bot * bot).squareRoot()) + strokeWidth(p, px) / 2
    }
    let rx = min(p.rx, hw, hh)
    let dx = max(0, hw - rx)
    let dy = max(0, hh - rx)
    let corner = (dx * dx + dy * dy).squareRoot() + rx
    // 实心眼整块填墨，不外扩；线框眼描边骑在轮廓上，外扩半个**有效**框厚。
    let t = wireWidth(min(hw, hh), p.line, px)
    return corner + (t > 0.02 && t < 2 * min(hw, hh) ? t / 2 : 0)
  }

  /// 同一个身份 × 神态，capsule 与 arc 两种轮廓各算一遍最远点取最大。
  /// 安全区上界必须 ≤ safetyRadius（§1），这是那道门的可执行判据。
  static func safeRadius(_ vars: FaceVars, mood: String, size: Double) -> Double {
    let px = pxScale(size)
    var result = 0.0
    for mode in [EyeMode.capsule, .arc] {
      for side in [-1, 1] {
        let p = eyeParams(vars, mood: mood, side: side, mode: mode, frame: .still, px: px)
        let d = (p.cx * p.cx + (p.cy - 50) * (p.cy - 50)).squareRoot()
        let r = d + eyeReach(p, px)
        if r > result { result = r }
      }
    }
    return result
  }
}

/// 眼睛轮廓族。跨形状的切换只允许发生在圆点帧。
enum EyeMode: String, Equatable, Sendable {
  case capsule
  case arc
}
