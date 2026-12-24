import SwiftUI

struct LogoMark: View {
  var width: CGFloat = 140

  private var height: CGFloat { width * 29 / 65 }

  var body: some View {
    ZStack {
      MarkBody().fill(Tokens.Brand.logoPrimary)
      MarkCavity().fill(Tokens.Brand.logoAccent)
    }
    .frame(width: width, height: height)
    .environment(\.layoutDirection, .leftToRight)
    .accessibilityLabel("Madolumo")
  }
}

enum LogoGeometry {
  static let size = CGSize(width: 65, height: 29)

  static func scaled(_ path: Path, into rect: CGRect) -> Path {
    path.applying(
      CGAffineTransform(
        scaleX: rect.width / size.width,
        y: rect.height / size.height
      )
    )
  }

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
