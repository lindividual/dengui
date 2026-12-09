import SwiftUI
import UIKit

/// 登录方式按钮 —— **胶囊 + 液态玻璃，一颗定义三颗共用**。
///
/// 为什么收成一条：这一屏并排三颗，高度、圆角、间距只要有一处各写各的，
/// 读起来就是「三颗不一样的按钮」，而不是「同一个问题的三个选项」。
///
/// 形状与高度是这一屏自己定的：系统那套 `buttonBorderShape` 对
/// `SignInWithAppleButton` 不生效（实测加了跟没加几何逐像素一致），
/// 所以三颗统一走 48pt + 胶囊——Apple 那颗用它自己的 `cornerRadius` 跟过来
/// （见 `AppleContinueButton`）。
///
/// **底色不在这里统一**，它归品牌方：Google 的规范要白底 + 四色 G，
/// 我们自己的那颗才是品牌色玻璃。能统一的是形状、尺寸、间距。
struct ProviderButton: View {
  /// 行首标记。Google 的四色 G 是品牌资产，不跟着主题或 tint 走。
  enum Mark {
    case apple
    case google
    case envelope
  }

  /// 三颗共用的度量 —— **都是对着 Apple 那颗系统按钮量出来的**。
  ///
  /// 那颗的字号与标记大小由它的**高度**推出来（我们只能改圆角），所以它是基准，
  /// 另外两颗往它上面靠：
  ///
  /// | 量 | Apple 那颗（48pt 高，截图实测） | 这里 |
  /// |---|---|---|
  /// | 标题 | 19pt 常规（"Continue with Apple" 墨迹宽 167pt、字高 14.2pt） | 19pt |
  /// | 标记高 | 14.2pt（logo 和标题一样高） | 14pt |
  /// | 标记与标题 | 6.6pt | 7pt |
  static let height: CGFloat = 48
  /// 标记的高度。**等高不登宽**：各家的标形状不同（Apple 12 宽、G 方、信封宽），
  /// 统一高度就是 Apple 自己那条规矩——它的 logo 高度正好等于标题的字高。
  static let markHeight: CGFloat = 14
  /// 标记与标题之间。
  static let markGap: CGFloat = 7

  /// 标题字号。
  ///
  /// 跟着 Dynamic Type 走（相对 `.title3`），但**基准值是量出来的 19pt**——
  /// 用 `.title3` 本身（20pt）会大 1pt，和 Apple 那颗就对不齐了。
  /// 代价说清楚：Apple 那颗的字号由高度定死、**不跟 Dynamic Type**，
  /// 所以用户放大字号时，只有这两颗会变大。
  @ScaledMetric(relativeTo: .title3) private var titleSize: CGFloat = 19

  let title: String
  let mark: Mark
  /// 玻璃的着色。`nil` = 不着色——三颗要「同一块材质」时就用它，
  /// 差别只剩标记与文字。
  let tint: Color?
  /// 文字与单色标记的颜色。
  ///
  /// **必须由调用处给死**：白底那颗的字在深色下也不能翻成白色（那是白压白）。
  let foreground: Color
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: Self.markGap) {
        markView
        Text(title)
          .font(.system(size: titleSize))
      }
      .foregroundStyle(foreground)
      .frame(maxWidth: .infinity)
      .frame(height: Self.height)
      // 玻璃是画上去的，命中区还是这里给的形状。
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    // 形状写在 `in:` 里。省掉它就会落到 `DefaultGlassEffectShape`——那等于把形状
    // 交给 SDK 的默认值（实测正好是胶囊），哪天默认值一变，这一屏就跟旁边那颗错开了。
    .glassEffect(.regular.tint(tint).interactive(), in: .capsule)
  }

  @ViewBuilder
  private var markView: some View {
    switch mark {
    case .apple:
      // Apple 的标又窄又高（约 12×14），按高度缩、宽度随形状。
      Image(systemName: "apple.logo")
        .resizable()
        .scaledToFit()
        .frame(height: Self.markHeight)
    case .google:
      // G 是方的：高度就是宽度。
      GoogleMark().frame(width: Self.markHeight, height: Self.markHeight)
    case .envelope:
      // 信封是宽的：按高度缩，宽度随它自己的比例（和 Apple 的 logo 一个规矩）。
      Image(systemName: "envelope.fill")
        .resizable()
        .scaledToFit()
        .frame(height: Self.markHeight)
    }
  }
}

/// Google 的官方四色「G」。
///
/// 路径数据与 web 的 `App/web/src/components/GoogleSignIn.tsx` 是同一份
/// （48×48 viewBox）：两端同一个标，改一处要改两处。
struct GoogleMark: View {
  var body: some View {
    ZStack {
      ScaledPath(path: GooglePaths.red).fill(Color(uiColor: UIColor(hex: 0xEA4335)))
      ScaledPath(path: GooglePaths.blue).fill(Color(uiColor: UIColor(hex: 0x4285F4)))
      ScaledPath(path: GooglePaths.yellow).fill(Color(uiColor: UIColor(hex: 0xFBBC05)))
      ScaledPath(path: GooglePaths.green).fill(Color(uiColor: UIColor(hex: 0x34A853)))
    }
  }
}

/// 把画在 48×48 坐标系里的路径缩到实际的框。
///
/// 为什么需要它：下面那四条路径是**绝对坐标**（照抄 SVG），`Shape` 默认按
/// 给定的 rect 铺——不缩的话 18pt 的框里只会露出左上角那一块。
private struct ScaledPath: Shape {
  static let viewBox: CGFloat = 48

  let path: Path

  func path(in rect: CGRect) -> Path {
    let scale = min(rect.width, rect.height) / Self.viewBox
    return path.applying(CGAffineTransform(scaleX: scale, y: scale))
  }
}

/// Google「G」的四条路径。#EA4335 / #4285F4 / #FBBC05 / #34A853，面序与 web 一致。
enum GooglePaths {
  static let red = Path { p in
    p.move(to: CGPoint(x: 24, y: 9.5))
    p.addCurve(to: CGPoint(x: 33.21, y: 13.1), control1: CGPoint(x: 27.54, y: 9.5), control2: CGPoint(x: 30.71, y: 10.72))
    p.addLine(to: CGPoint(x: 40.06, y: 6.25))
    p.addCurve(to: CGPoint(x: 24, y: 0), control1: CGPoint(x: 35.9, y: 2.38), control2: CGPoint(x: 30.47, y: 0))
    p.addCurve(to: CGPoint(x: 2.56, y: 13.22), control1: CGPoint(x: 14.62, y: 0), control2: CGPoint(x: 6.51, y: 5.38))
    p.addLine(to: CGPoint(x: 10.54, y: 19.41))
    p.addCurve(to: CGPoint(x: 24, y: 9.5), control1: CGPoint(x: 12.43, y: 13.72), control2: CGPoint(x: 17.74, y: 9.5))
    p.closeSubpath()
  }

  static let blue = Path { p in
    p.move(to: CGPoint(x: 46.98, y: 24.55))
    p.addCurve(to: CGPoint(x: 46.6, y: 20), control1: CGPoint(x: 46.98, y: 22.98), control2: CGPoint(x: 46.83, y: 21.46))
    p.addLine(to: CGPoint(x: 24, y: 20))
    p.addLine(to: CGPoint(x: 24, y: 29.02))
    p.addLine(to: CGPoint(x: 36.94, y: 29.02))
    p.addCurve(to: CGPoint(x: 32.16, y: 36.2), control1: CGPoint(x: 36.36, y: 31.98), control2: CGPoint(x: 34.68, y: 34.5))
    p.addLine(to: CGPoint(x: 39.89, y: 42.2))
    p.addCurve(to: CGPoint(x: 46.98, y: 24.55), control1: CGPoint(x: 44.4, y: 38.02), control2: CGPoint(x: 46.98, y: 31.84))
    p.closeSubpath()
  }

  static let yellow = Path { p in
    p.move(to: CGPoint(x: 10.53, y: 28.59))
    p.addCurve(to: CGPoint(x: 9.77, y: 24), control1: CGPoint(x: 10.05, y: 27.14), control2: CGPoint(x: 9.77, y: 25.6))
    p.addCurve(to: CGPoint(x: 10.53, y: 19.41), control1: CGPoint(x: 9.77, y: 22.4), control2: CGPoint(x: 10.04, y: 20.86))
    p.addLine(to: CGPoint(x: 2.55, y: 13.22))
    p.addCurve(to: CGPoint(x: 0, y: 24), control1: CGPoint(x: 0.92, y: 16.46), control2: CGPoint(x: 0, y: 20.12))
    p.addCurve(to: CGPoint(x: 2.56, y: 34.78), control1: CGPoint(x: 0, y: 27.88), control2: CGPoint(x: 0.92, y: 31.54))
    p.addLine(to: CGPoint(x: 10.53, y: 28.59))
    p.closeSubpath()
  }

  static let green = Path { p in
    p.move(to: CGPoint(x: 24, y: 48))
    p.addCurve(to: CGPoint(x: 39.89, y: 42.19), control1: CGPoint(x: 30.48, y: 48), control2: CGPoint(x: 35.93, y: 45.87))
    p.addLine(to: CGPoint(x: 32.16, y: 36.19))
    p.addCurve(to: CGPoint(x: 24, y: 38.49), control1: CGPoint(x: 30.01, y: 37.64), control2: CGPoint(x: 27.24, y: 38.49))
    p.addCurve(to: CGPoint(x: 10.53, y: 28.58), control1: CGPoint(x: 17.74, y: 38.49), control2: CGPoint(x: 12.43, y: 34.27))
    p.addLine(to: CGPoint(x: 2.55, y: 34.77))
    p.addCurve(to: CGPoint(x: 24, y: 48), control1: CGPoint(x: 6.51, y: 42.62), control2: CGPoint(x: 14.62, y: 48))
    p.closeSubpath()
  }
}

#Preview {
  VStack(spacing: 12) {
    ProviderButton(title: "entry.continueWithGoogle", mark: .google, tint: .white, foreground: Tokens.Provider.googleInk) {}
    ProviderButton(title: "entry.continueWithEmail", mark: .envelope, tint: Tokens.Brand.logoPrimary.opacity(0.45), foreground: Tokens.Ink.primary) {}
  }
  .padding(24)
  .background(Tokens.Night.panel)
  .environment(\.colorScheme, .dark)
}
