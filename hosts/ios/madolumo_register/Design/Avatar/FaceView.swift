import SwiftUI
import os

struct FaceView: View {
  enum Kind: Equatable, Sendable {
    case person
    case agent
  }

  var face: String?
  var mood: String = "neutre"
  var size: CGFloat
  var kind: Kind = .person
  var frozen: Bool = false
  var reveal: Double? = nil

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @State private var birth = Date()
  @State private var driver = FaceMotionDriver()

  private static let logger = Logger(subsystem: "com.madolumo.app", category: "avatar")

  var body: some View {
    let vars = FaceVars.resolve(face)
    let animates = !frozen && !reduceMotion
    TimelineView(.animation(minimumInterval: animates ? 1.0 / 60.0 : nil, paused: !animates)) { timeline in
      let t = timeline.date.timeIntervalSince(birth)
      let frame = driver.frame(
        vars: vars,
        mood: mood,
        reduceMotion: reduceMotion,
        frozen: frozen,
        t: t,
        reveal: reveal,
        size: Double(size)
      )
      Canvas(opaque: false, rendersAsynchronously: false) { context, canvasSize in
        Self.draw(context: &context, canvasSize: canvasSize, vars: vars, frame: frame, kind: kind)
      }
    }
    .frame(width: size, height: size)
    .onChange(of: face, initial: true) { _, newValue in
      if newValue != nil, FaceVars.decode(newValue) == nil {
        Self.logger.warning("face 缺失或格式非法，改用中性占位脸：\(newValue ?? "nil", privacy: .public)")
      }
    }
  }

  private static func draw(
    context: inout GraphicsContext,
    canvasSize: CGSize,
    vars: FaceVars,
    frame: FaceFrame,
    kind: Kind
  ) {
    let size = Double(min(canvasSize.width, canvasSize.height))
    guard size > 0 else { return }
    let inset = FaceMotion.insetAt(size)
    let scale = size * inset / 100
    let pad = (1 - inset) * size / 2
    context.translateBy(x: pad, y: pad)
    context.scaleBy(x: scale, y: scale)

    context.clip(to: FaceShape.of(kind: kind).path(in: CGRect(x: 0, y: 0, width: 100, height: 100)))

    context.fill(Path(CGRect(x: 0, y: 0, width: 100, height: 100)), with: shading(vars))

    let ink = Color(hex: inkHex(vars))
    drawEye(&context, side: -1, params: frame.left, ink: ink, px: frame.px)
    drawEye(&context, side: 1, params: frame.right, ink: ink, px: frame.px)
  }

  private static func inkHex(_ vars: FaceVars) -> String {
    guard AvatarTables.palette.indices.contains(vars.hue) else { return AvatarTables.inkDark }
    return AvatarTables.palette[vars.hue].ink
  }

  private static func shading(_ vars: FaceVars) -> GraphicsContext.Shading {
    let palette = AvatarTables.palette.indices.contains(vars.hue)
      ? AvatarTables.palette[vars.hue]
      : AvatarTables.palette[0]
    let face = Color(hex: palette.hex)
    if vars.style <= 0 { return .color(face) }

    let pair: (String, String) = {
      guard AvatarTables.second.indices.contains(vars.hue),
            AvatarTables.second[vars.hue].indices.contains(vars.dLevel) else {
        return (palette.hex, palette.hex)
      }
      return AvatarTables.second[vars.hue][vars.dLevel]
    }()

    let stops: [Gradient.Stop]
    if vars.stops == 3 {
      stops = [
        Gradient.Stop(color: Color(hex: pair.0), location: 0),
        Gradient.Stop(color: face, location: 0.5),
        Gradient.Stop(color: Color(hex: pair.1), location: 1),
      ]
    } else {
      stops = [
        Gradient.Stop(color: face, location: 0),
        Gradient.Stop(color: Color(hex: vars.dDir > 0 ? pair.1 : pair.0), location: 1),
      ]
    }
    let gradient = Gradient(stops: stops)
    switch vars.style {
    case 1: return .linearGradient(gradient, startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: 100))
    case 2: return .linearGradient(gradient, startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 100, y: 0))
    case 3: return .linearGradient(gradient, startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 100, y: 100))
    case 4: return .linearGradient(gradient, startPoint: CGPoint(x: 0, y: 100), endPoint: CGPoint(x: 100, y: 0))
    case 5: return .radialGradient(gradient, center: CGPoint(x: 38, y: 32), startRadius: 0, endRadius: 95)
    case 6: return .radialGradient(gradient, center: CGPoint(x: 50, y: 50), startRadius: 0, endRadius: 72)
    default: return .radialGradient(gradient, center: CGPoint(x: 18, y: 82), startRadius: 0, endRadius: 105)
    }
  }

  private static func drawEye(
    _ context: inout GraphicsContext,
    side: Int,
    params p: FaceMotion.EyeParams,
    ink: Color,
    px: Double
  ) {
    context.drawLayer { layer in
      layer.translateBy(x: 50 + Double(side) * p.cx, y: p.cy)
      layer.rotate(by: .degrees(-Double(side) * p.squint * 19))

      let hw = max(p.halfW, 0.7)
      let hh = max(p.halfH, 0.7)
      let t = FaceMotion.strokeWidth(p, px)

      if p.mode == .arc {
        let capH = hh * FaceMotion.arcDepth(p.bend)
        let r2 = min(hw, capH)
        let bot = -hh + 2 * capH
        var path = Path()
        path.move(to: CGPoint(x: -hw, y: bot))
        path.addLine(to: CGPoint(x: -hw, y: -hh + r2))
        path.addArc(
          center: CGPoint(x: -hw + r2, y: -hh + r2),
          radius: r2,
          startAngle: .degrees(180),
          endAngle: .degrees(270),
          clockwise: false
        )
        path.addLine(to: CGPoint(x: hw - r2, y: -hh))
        path.addArc(
          center: CGPoint(x: hw - r2, y: -hh + r2),
          radius: r2,
          startAngle: .degrees(270),
          endAngle: .degrees(360),
          clockwise: false
        )
        path.addLine(to: CGPoint(x: hw, y: bot))
        layer.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: t, lineCap: .round, lineJoin: .round))
        return
      }

      let rx = min(p.rx, hw, hh)
      if t <= 0.02 {
        let rect = CGRect(x: -hw, y: -hh, width: 2 * hw, height: 2 * hh)
        layer.fill(Path(roundedRect: rect, cornerRadius: rx), with: .color(ink))
      } else {
        let ihw = max(hw - t / 2, 0.2)
        let ihh = max(hh - t / 2, 0.2)
        let rect = CGRect(x: -ihw, y: -ihh, width: 2 * ihw, height: 2 * ihh)
        layer.stroke(
          Path(roundedRect: rect, cornerRadius: max(0, rx - t / 2)),
          with: .color(ink),
          style: StrokeStyle(lineWidth: t)
        )
      }
    }
  }
}

enum FaceShape: Equatable {
  case roundedRect(cornerRatio: CGFloat)
  case circle

  static func of(kind: FaceView.Kind) -> FaceShape {
    switch kind {
    case .person: return .roundedRect(cornerRatio: CGFloat(AvatarTables.geometry.shapeCorner) / 100)
    case .agent: return .circle
    }
  }

  func path(in rect: CGRect) -> Path {
    switch self {
    case .circle:
      return Path(ellipseIn: rect)
    case let .roundedRect(cornerRatio):
      let radius = min(rect.width, rect.height) * cornerRatio
      return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect)
    }
  }
}

struct FaceFrame: Sendable {
  var left: FaceMotion.EyeParams
  var right: FaceMotion.EyeParams
  var px: Double
}

final class FaceMotionDriver {
  private var morph: FaceMotion.MoodMorph?
  private var blink: FaceMotion.BlinkCalendar?
  private var raw: UInt32?
  private var blinkBase = 0.0

  func frame(
    vars: FaceVars,
    mood: String,
    reduceMotion: Bool,
    frozen: Bool,
    t: Double,
    reveal: Double?,
    size: Double
  ) -> FaceFrame {
    if blink == nil || raw != vars.raw {
      blink = FaceMotion.BlinkCalendar(raw: vars.raw)
      raw = vars.raw
      blinkBase = t
    }
    if morph == nil { morph = FaceMotion.MoodMorph(mood: mood) }
    let state = morph!

    let sample: FaceMotion.MorphSample
    var motion = FaceMotion.MotionFrame.still
    if frozen {
      state.request(mood, reduceMotion: true, t: t)
      sample = FaceMotion.MorphSample(
        applied: mood, target: mood, k: 1, mode: FaceMotion.modeFor(mood), waitBlink: false
      )
    } else if reduceMotion {
      state.request(mood, reduceMotion: true, t: t)
      sample = state.sample(t: t, blink: 0, reduceMotion: true)
    } else {
      state.request(mood, reduceMotion: false, t: t)
      var blinkValue = blink?.valueAt(t - blinkBase) ?? 0
      if let reveal { blinkValue = max(blinkValue, 1 - reveal) }
      sample = state.sample(t: t, blink: blinkValue, reduceMotion: false)
      let gaze = FaceMotion.gazeAt(t)
      motion = FaceMotion.MotionFrame(
        blink: blinkValue,
        breath: FaceMotion.breathAt(t),
        gazeX: gaze.x,
        gazeY: gaze.y
      )
    }

    let px = FaceMotion.pxScale(size)
    func params(_ side: Int) -> FaceMotion.EyeParams {
      let a = FaceMotion.eyeParams(vars, mood: sample.applied, side: side, mode: sample.mode, frame: motion, px: px)
      if sample.k >= 1 {
        return FaceMotion.eyeParams(vars, mood: sample.target, side: side, mode: sample.mode, frame: motion, px: px)
      }
      if sample.k <= 0 { return a }
      let b = FaceMotion.eyeParams(vars, mood: sample.target, side: side, mode: sample.mode, frame: motion, px: px)
      return FaceMotion.lerpParams(a, b, sample.k)
    }
    return FaceFrame(left: params(-1), right: params(1), px: px)
  }
}

private extension Color {
  init(hex: String) {
    var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    if value.hasPrefix("#") { value.removeFirst() }
    guard value.count == 6, let number = UInt32(value, radix: 16) else {
      self = .gray
      return
    }
    self = Color(
      .sRGB,
      red: Double((number >> 16) & 0xFF) / 255,
      green: Double((number >> 8) & 0xFF) / 255,
      blue: Double(number & 0xFF) / 255,
      opacity: 1
    )
  }
}
