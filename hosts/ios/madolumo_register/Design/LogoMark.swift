import SwiftUI

/// 标记（"m" 两道拱，带两个内腔）。
///
/// 路径数据**逐字来自 `App/web/public/assets/madolumo.svg`**（65×29 viewBox）：
/// 标是品牌资产，用近似图形重画一遍就等于换了个标。
///
/// 两色：主体 + 内腔，深浅两套各自翻转（`Tokens.Brand`）——主体必须比它所在的底
/// 明暗差一档，否则标记的轮廓等于不存在，只剩两道拱在飘。
///
/// **单独用标记**（侧栏那类放不下锁定组合的地方）用这个；一屏的品牌位置用
/// `LogoLockup`——那是 web 登录页的同款。
struct LogoMark: View {
  var width: CGFloat = 140

  /// 65 : 29。
  private var height: CGFloat { width * 29 / 65 }

  var body: some View {
    ZStack {
      MarkBody().fill(Tokens.Brand.logoPrimary)
      MarkCavity().fill(Tokens.Brand.logoAccent)
    }
    .frame(width: width, height: height)
    // 同 `LogoLockup`：标不是文字，RTL 下也不能镜像（`Shape` 默认会被翻）。
    .environment(\.layoutDirection, .leftToRight)
    .accessibilityLabel("Madolumo")
  }
}

/// 标记的路径与坐标系。
///
/// **不是 `private`**：`LogoLockup` 要把这两条路径摆进锁定组合的坐标系里
///（`LogoPaths.markOriginY`）——标就是词首那个 "m"，两者同一底色、同一基线。
enum LogoGeometry {
  /// 标记自己的画布（0…65 × 0…29）。
  static let size = CGSize(width: 65, height: 29)

  static func scaled(_ path: Path, into rect: CGRect) -> Path {
    path.applying(
      CGAffineTransform(
        scaleX: rect.width / size.width,
        y: rect.height / size.height
      )
    )
  }

  /// 主体：一整块「m」，左下带一个入笔的圆角。
  static let body: Path = {
    var p = Path()
    p.move(to: CGPoint(x: 10, y: 0))
    p.addCurve(to: CGPoint(x: 13, y: 3), control1: CGPoint(x: 11.657, y: 0), control2: CGPoint(x: 13, y: 1.343))
    p.addLine(to: CGPoint(x: 13, y: 14))
    p.addCurve(to: CGPoint(x: 27, y: 0), control1: CGPoint(x: 13, y: 6.268), control2: CGPoint(x: 19.268, y: 0))
    p.addCurve(to: CGPoint(x: 39.402, y: 7.502), control1: CGPoint(x: 32.386, y: 0), control2: CGPoint(x: 37.061, y: 3.042))
    p.addCurve(to: CGPoint(x: 51.5, y: 0), control1: CGPoint(x: 41.611, y: 3.056), control2: CGPoint(x: 46.199, y: 0))
    p.addCurve(to: CGPoint(x: 65, y: 13.5), control1: CGPoint(x: 58.956, y: 0), control2: CGPoint(x: 65, y: 6.044))
    p.addLine(to: CGPoint(x: 65, y: 29))
    p.addLine(to: CGPoint(x: 7, y: 29))
    p.addLine(to: CGPoint(x: 7, y: 5))
    p.addLine(to: CGPoint(x: 2.5, y: 5))
    p.addCurve(to: CGPoint(x: 0, y: 2.5), control1: CGPoint(x: 1.119, y: 5), control2: CGPoint(x: 0, y: 3.881))
    p.addCurve(to: CGPoint(x: 2.5, y: 0), control1: CGPoint(x: 0, y: 1.119), control2: CGPoint(x: 1.119, y: 0))
    p.addLine(to: CGPoint(x: 10, y: 0))
    p.closeSubpath()
    return p
  }()

  /// 两道内腔（×2 位置不同、形状同）。
  static let cavity: Path = {
    var p = Path()
    for originX in [CGFloat(13), CGFloat(38)] {
      var arch = Path()
      arch.move(to: CGPoint(x: originX, y: 18))
      arch.addCurve(
        to: CGPoint(x: originX + 8, y: 10),
        control1: CGPoint(x: originX, y: 13.582),
        control2: CGPoint(x: originX + 3.582, y: 10)
      )
      arch.addCurve(
        to: CGPoint(x: originX + 16, y: 18),
        control1: CGPoint(x: originX + 12.418, y: 10),
        control2: CGPoint(x: originX + 16, y: 13.582)
      )
      arch.addLine(to: CGPoint(x: originX + 16, y: 29))
      arch.addLine(to: CGPoint(x: originX, y: 29))
      arch.closeSubpath()
      p.addPath(arch)
    }
    return p
  }()
}

private struct MarkBody: Shape {
  func path(in rect: CGRect) -> Path { LogoGeometry.scaled(LogoGeometry.body, into: rect) }
}

private struct MarkCavity: Shape {
  func path(in rect: CGRect) -> Path { LogoGeometry.scaled(LogoGeometry.cavity, into: rect) }
}

#Preview {
  VStack(spacing: 24) {
    LogoMark()
    LogoMark(width: 80)
  }
  .padding()
}
