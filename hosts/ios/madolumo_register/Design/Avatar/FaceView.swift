import SwiftUI
import os

/// 本地渲染的「脸」——参数化头像的 iOS 画法。
///
/// **用系统原生动效**（AGENTS「iOS：先找官方的路」，plan §4.2）：
/// `TimelineView(.animation)` 驱动一个 `Canvas`，每帧只重跑 `Canvas` 的绘制闭包——
/// 视图树是一棵固定的 `TimelineView { Canvas }`，**不因帧而重建**。
/// 形变 / 眨眼的可变状态放在 `FaceMotionDriver`（一个普通的引用类型，不是
/// `@Observable`）里，它在绘制前被读写但**不触发 SwiftUI 的失效**，所以
/// 「只重绘 Canvas、不动视图树」不是靠自觉，是结构上就没有别的节点会变
///（对应 web render.tsx 的硬要求，docs/avatar.md §6）。
///
/// 渲染器没有形状分支：人 / Agent 的差别只是**裁切**（圆角矩形 / 正圆），
/// 部件都摆进中央安全区，同一份参数两种轮廓都成立（§1、§8）。
struct FaceView: View {
  /// 形状语法：人 = 圆角矩形（圆角是**比例** 0.28，§1），Agent = 正圆。
  ///
  /// 形状由主体类型决定，**不进变量池、不抽签**（§1）——所以它是视图参数，不是 face 的一部分。
  enum Kind: Equatable, Sendable {
    case person
    case agent
  }

  /// face 串；nil / 解不出 → 中性占位脸（灰底、默认眼形，§3）。
  var face: String?
  /// 此刻的神态 id；缺省平静（§5「谁决定」——mood 由最新一条 Agent 消息带来）。
  var mood: String = "neutre"
  /// 槽位边长（屏幕点）。留白与线宽都按它换算（§1）。
  var size: CGFloat
  var kind: Kind = .person
  /// 冻结：地图格 / 静态缩略图不跑任何动效（§6；49 格跑动画是自我 DoS）。
  var frozen: Bool = false
  /// 出生揭晓：0 = 闭成圆点，1 = 睁着；nil = 交给眨眼日历。
  /// 闭成圆点是**跨形状换脸唯一看得见的那一帧**（§6、plan §4.2 揭晓）。
  var reveal: Double? = nil

  /// Reduce Motion 读系统设置，不自己造开关（§6）：不跑呼吸与漂移，神态直接换帧。
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// 时间基准。所有头像各自从自己出现那一刻起算——眨眼相位已经由 face 的 raw 派生
  ///（§6），所以不共享原点也不会一屏同眨，而共享一个大绝对值反而会让眨眼日历
  /// 从 0 一路推到大 t（白算几万次）。
  @State private var birth = Date()
  /// 动效状态机。引用类型且不发布变更：每帧读写它不会让视图失效（见类型注释）。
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
      // 数据损坏要留下痕迹：既不是「服务端没给」（nil），也不是合法串时才记（§3）。
      if newValue != nil, FaceVars.decode(newValue) == nil {
        Self.logger.warning("face 缺失或格式非法，改用中性占位脸：\(newValue ?? "nil", privacy: .public)")
      }
    }
  }

  // MARK: - 绘制

  /// 每帧被 `Canvas` 调用；只读传进来的值，不碰视图树。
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
    // viewBox 是 0..100（与表、与 web 同一套坐标）；脸只占槽位的 inset（§1）。
    let scale = size * inset / 100
    let pad = (1 - inset) * size / 2
    context.translateBy(x: pad, y: pad)
    context.scaleBy(x: scale, y: scale)

    // 形状只是裁切：正圆 / 圆角矩形。圆角是**比例** 0.28，不是结构圆角（§1）。
    context.clip(to: FaceShape.of(kind: kind).path(in: CGRect(x: 0, y: 0, width: 100, height: 100)))

    // 底色：单色或渐变（色值与色标顺序都来自表，这里不做颜色数学，§2）。
    context.fill(Path(CGRect(x: 0, y: 0, width: 100, height: 100)), with: shading(vars))

    let ink = Color(hex: inkHex(vars))
    drawEye(&context, side: -1, params: frame.left, ink: ink, px: frame.px)
    drawEye(&context, side: 1, params: frame.right, ink: ink, px: frame.px)
  }

  private static func inkHex(_ vars: FaceVars) -> String {
    guard AvatarTables.palette.indices.contains(vars.hue) else { return AvatarTables.inkDark }
    return AvatarTables.palette[vars.hue].ink
  }

  /// 底色处理 -> 着色方式。几何与色标顺序来自表（§2），这里不做颜色数学。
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
      // 三色按 −Δ → 本色 → +Δ 铺（§2）。
      stops = [
        Gradient.Stop(color: Color(hex: pair.0), location: 0),
        Gradient.Stop(color: face, location: 0.5),
        Gradient.Stop(color: Color(hex: pair.1), location: 1),
      ]
    } else {
      // 两色渐变的第二色方向 ±1（§2）。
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
    // 7 = 角落光（光源落在左下角），与 5 的偏心径向是不同几何（plan R2）。
    default: return .radialGradient(gradient, center: CGPoint(x: 18, y: 82), startRadius: 0, endRadius: 105)
    }
  }

  /// 把一只眼的参数画出来。与 web `paintEye` 逐字段同源。
  private static func drawEye(
    _ context: inout GraphicsContext,
    side: Int,
    params p: FaceMotion.EyeParams,
    ink: Color,
    px: Double
  ) {
    context.drawLayer { layer in
      // 整只眼睛的位置与倾角（没有瞳孔，「往哪看」靠平移，§5）。
      layer.translateBy(x: 50 + Double(side) * p.cx, y: p.cy)
      layer.rotate(by: .degrees(-Double(side) * p.squint * 19))

      let hw = max(p.halfW, 0.7)
      let hh = max(p.halfH, 0.7)
      let t = FaceMotion.strokeWidth(p, px)

      if p.mode == .arc {
        // 笑眼 = 这只眼睛自己的「上部帽状」：宽度、圆角、线重都照旧，只是高度取一段。
        // 线框眼得到上半圈线，实心眼得到一条粗弧——身份在这条通道上也连续（§5）。
        let capH = hh * FaceMotion.arcDepth(p.bend)
        let r2 = min(hw, capH)
        let bot = -hh + 2 * capH
        var path = Path()
        path.move(to: CGPoint(x: -hw, y: bot))
        path.addLine(to: CGPoint(x: -hw, y: -hh + r2))
        // SVG 的 `A ... 0 0 1` 是「正角方向」；SwiftUI 里 y 也向下，所以 clockwise: false。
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
        // 实心：整块填墨（line=0）。
        let rect = CGRect(x: -hw, y: -hh, width: 2 * hw, height: 2 * hh)
        layer.fill(Path(roundedRect: rect, cornerRadius: rx), with: .color(ink))
      } else {
        // 线框：只描一圈边，**内部不填**——底色的渐变要能透过来（§2）。
        // 框厚已把孔压到短边的 wireHoleRatio 以上，所以孔永远在；小尺寸只是更细。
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


/// 形状语法（§1）。**只有两种，且都不进变量池**：人 = 圆角矩形，Agent = 正圆。
///
/// 圆角是**比例量**（边长 × 0.28）而不是结构圆角——同一个形状语法要在 20 与 96 上
/// 读成同一个形状，所以 `cornerRatio` 是比例、由 `shapeCorner / 100` 算出来，
/// 8px 步进不适用于它（§1 末段的例外）。抽成类型是为了让「比例」这件事只有一处，
/// 测试棘轮也钉在这里——旧实现曾在 `AvatarView` 里写死 0.15。
enum FaceShape: Equatable {
  case roundedRect(cornerRatio: CGFloat)
  case circle

  static func of(kind: FaceView.Kind) -> FaceShape {
    switch kind {
    case .person: return .roundedRect(cornerRatio: CGFloat(AvatarTables.geometry.shapeCorner) / 100)
    case .agent: return .circle
    }
  }

  /// 在给定边长（或 viewBox 的 0..100 方）里落成一条路径。
  func path(in rect: CGRect) -> Path {
    switch self {
    case .circle:
      return Path(ellipseIn: rect)
    case let .roundedRect(cornerRatio):
      let radius = min(rect.width, rect.height) * cornerRatio
      // continuous：文档 §1 明说要 continuous；SVG 的 `<rect rx>` 表达不了乌角，
      // 这是 iOS 与 web 参考实现唯一一处刻意的形状差异（见交付说明）。
      return RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect)
    }
  }
}

// MARK: - 每帧算出来的两只眼

/// 一帧要画的两只眼（已含插值与眨眼）。全部是值——`Canvas` 的闭包只读它，
/// 不持有任何可变状态，所以每帧不会牵动视图树。
struct FaceFrame: Sendable {
  var left: FaceMotion.EyeParams
  var right: FaceMotion.EyeParams
  /// 一个屏幕像素折多少 viewBox 单位（描边与框厚按它定档，§2）。
  var px: Double
}

/// 动效状态机与眨眼日历的宿主。
///
/// **故意不是 `@Observable` / `@Published`**：每帧推进状态是 Canvas 的内部事，
/// 一旦发布就会让 SwiftUI 每帧重建视图树——那正是 web render.tsx 注释里踩过的坑
///（每帧重写子树导致事件目标漂移，docs/avatar.md §6 倒数第三条）。
final class FaceMotionDriver {
  private var morph: FaceMotion.MoodMorph?
  private var blink: FaceMotion.BlinkCalendar?
  private var raw: UInt32?
  /// 眨眼日历从 0 起算；换脸（raw 变）时把基准挪到当下，避免从 0 空推。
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
      // 冻结档：不跑任何动效，神态取当前值（§6）。
      state.request(mood, reduceMotion: true, t: t)
      sample = FaceMotion.MorphSample(
        applied: mood, target: mood, k: 1, mode: FaceMotion.modeFor(mood), waitBlink: false
      )
    } else if reduceMotion {
      // Reduce Motion：不跑呼吸与漂移，神态直接换帧（§6）。
      state.request(mood, reduceMotion: true, t: t)
      sample = state.sample(t: t, blink: 0, reduceMotion: true)
    } else {
      state.request(mood, reduceMotion: false, t: t)
      var blinkValue = blink?.valueAt(t - blinkBase) ?? 0
      // 揭晓：把眼睛从圆点「睁开」。圆点在两种形状模式里同形，所以这一帧也是
      // 跨形状换脸唯一看得见的接缝（§6）。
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

// MARK: - 颜色

private extension Color {
  /// 表的色值是 `#rrggbb` 字符串（生成物），这里只做一次解析。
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
