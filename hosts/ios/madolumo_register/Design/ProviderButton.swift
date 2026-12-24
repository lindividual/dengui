import SwiftUI
import UIKit

struct ProviderButton: View {
  enum Mark {
    case apple
    case google
    case envelope
  }

  static let height: CGFloat = 48
  static let markHeight: CGFloat = 14
  static let markGap: CGFloat = 7

  @ScaledMetric(relativeTo: .title3) private var titleSize: CGFloat = 19

  let title: String
  let mark: Mark
  let tint: Color?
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
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .glassEffect(.regular.tint(tint).interactive(), in: .capsule)
  }

  @ViewBuilder
  private var markView: some View {
    switch mark {
    case .apple:
      Image(systemName: "apple.logo")
        .resizable()
        .scaledToFit()
        .frame(height: Self.markHeight)
    case .google:
      GoogleMark().frame(width: Self.markHeight, height: Self.markHeight)
    case .envelope:
      Image(systemName: "envelope.fill")
        .resizable()
        .scaledToFit()
        .frame(height: Self.markHeight)
    }
  }
}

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

private struct ScaledPath: Shape {
  static let viewBox: CGFloat = 48

  let path: Path

  func path(in rect: CGRect) -> Path {
    let scale = min(rect.width, rect.height) / Self.viewBox
    return path.applying(CGAffineTransform(scaleX: scale, y: scale))
  }
}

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
