import Foundation
import SwiftUI

enum FaceMotion {
  static let tau = Double.pi * 2

  static func expressionOf(_ id: String) -> AvatarTables.Expression {
    AvatarTables.expressions.first { $0.id == id } ?? AvatarTables.expressions[0]
  }

  static func modeFor(_ id: String) -> EyeMode {
    abs(expressionOf(id).bend ?? 0) >= AvatarTables.geometry.arcBend ? .arc : .capsule
  }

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

  struct EyeParams: Equatable, Sendable {
    var cx: Double
    var cy: Double
    var halfW: Double
    var halfH: Double
    var halfH0: Double
    var open: Double
    var dot: Double
    var rx: Double
    var line: Double
    var bend: Double
    var squint: Double
    var mode: EyeMode
  }

  struct MotionFrame: Equatable, Sendable {
    var blink: Double
    var breath: Double
    var gazeX: Double
    var gazeY: Double

    static let still = MotionFrame(blink: 0, breath: 0, gazeX: 0, gazeY: 0)
  }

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
    let gzx = (gx + frame.gazeX) * hw0 * 1.6
    let gzy = (gy + frame.gazeY) * hh0 * 0.9
    let cy = vars.eyeY + eyeY + frame.breath + gzy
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
      mode: dot > 0.55 ? .capsule : mode
    )
  }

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

  static func breathAt(_ t: Double) -> Double {
    sin((t / AvatarTables.motion.breathPeriodS) * tau) * AvatarTables.motion.breathAmplitude
  }

  static func gazeAt(_ t: Double) -> (x: Double, y: Double) {
    (
      x: sin((t / AvatarTables.motion.gazeXPeriodS) * tau) * AvatarTables.motion.gazeXAmplitude,
      y: cos((t / AvatarTables.motion.gazeYPeriodS) * tau) * AvatarTables.motion.gazeYAmplitude
    )
  }

  private static func blinkHash(_ raw: UInt32) -> (Int) -> Double {
    { n in
      var x = raw ^ UInt32(truncatingIfNeeded: n)
      x = (x ^ (x >> 15)) &* 2246822519
      x = (x ^ (x >> 13)) &* 3266489917
      return Double(x ^ (x >> 16)) / 4294967296
    }
  }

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

  static func cubicBezier(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> @Sendable (Double) -> Double {
    let ax = 3 * x1 - 3 * x2 + 1
    let bx = 3 * x2 - 6 * x1
    let cx = 3 * x1
    let ay = 3 * y1 - 3 * y2 + 1
    let by = 3 * y2 - 6 * y1
    let cy = 3 * y1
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

  static var morphTimingCurve: Animation {
    let e = AvatarTables.motion.morphEase
    return .timingCurve(e[0], e[1], e[2], e[3], duration: Double(AvatarTables.motion.morphMs) / 1000)
  }

  static var switchWaitLimitS: Double { AvatarTables.motion.crossShapeMaxWaitS }

  struct MorphSample: Equatable, Sendable {
    var applied: String
    var target: String
    var k: Double
    var mode: EyeMode
    var waitBlink: Bool
  }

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

  static let morphEase: @Sendable (Double) -> Double = {
    let e = AvatarTables.motion.morphEase
    return cubicBezier(e[0], e[1], e[2], e[3])
  }()

  static func insetAt(_ size: Double) -> Double {
    let g = AvatarTables.geometry
    if size <= Double(g.insetSmallMax) { return 1 }
    if size >= Double(g.insetLargeMin) { return g.faceInset }
    let span = Double(g.insetLargeMin - g.insetSmallMax)
    return 1 - (1 - g.faceInset) * ((size - Double(g.insetSmallMax)) / span)
  }

  static func pxScale(_ size: Double) -> Double {
    100 / (size * insetAt(size))
  }

  static func arcDepth(_ bend: Double) -> Double {
    let g = AvatarTables.geometry
    return min(g.arcDepthMax, max(g.arcDepthMin, g.arcDepthBase + g.arcDepthGain * bend))
  }

  static func wireWidth(_ halfMin: Double, _ line: Double, _ px: Double) -> Double {
    if line <= 0 { return 0 }
    let g = AvatarTables.geometry
    let nominal = line * px
    let cap = 2 * halfMin * (1 - g.wireHoleRatio)
    return max(min(nominal, cap), g.wireMinPx * px)
  }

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
    let t = wireWidth(min(hw, hh), p.line, px)
    return corner + (t > 0.02 && t < 2 * min(hw, hh) ? t / 2 : 0)
  }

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

enum EyeMode: String, Equatable, Sendable {
  case capsule
  case arc
}
