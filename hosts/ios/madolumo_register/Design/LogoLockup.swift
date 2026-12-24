import SwiftUI

struct LogoLockup: View {
  var width: CGFloat = 210
  var palette: Palette = .brand

  private var scale: CGFloat { width / LogoPaths.width }
  private var height: CGFloat { LogoPaths.height * scale }

  var body: some View {
    ZStack(alignment: .topLeading) {
      LockupShape(path: WordPath.path, scale: scale, y: 0)
        .fill(palette.word)
      LockupShape(path: LogoGeometry.body, scale: scale, y: LogoPaths.markOriginY * scale)
        .fill(palette.body)
      LockupShape(path: LogoGeometry.cavity, scale: scale, y: LogoPaths.markOriginY * scale)
        .fill(palette.window)
    }
    .frame(width: width, height: height, alignment: .topLeading)
    .environment(\.layoutDirection, .leftToRight)
    .accessibilityElement()
    .accessibilityLabel("Madolumo")
  }

  enum Palette {
    case brand
    case onAccent

    var word: Color {
      switch self {
      case .brand: return Tokens.Brand.logoText
      case .onAccent: return Tokens.Brand.logoAccent
      }
    }

    var body: Color {
      switch self {
      case .brand: return Tokens.Brand.logoPrimary
      case .onAccent: return Tokens.Brand.logoAccent
      }
    }

    var window: Color {
      switch self {
      case .brand: return Tokens.Brand.logoAccent
      case .onAccent: return Tokens.Accent.primary
      }
    }
  }
}

private enum WordPath {
  static let path = SVGPath.parse(LogoPaths.word)
}

private struct LockupShape: Shape {
  let path: Path
  let scale: CGFloat
  let y: CGFloat

  func path(in rect: CGRect) -> Path {
    path
      .applying(CGAffineTransform(scaleX: scale, y: scale))
      .offsetBy(dx: rect.minX, dy: rect.minY + y)
  }
}

enum SVGPath {
  static func parse(_ d: String) -> Path {
    var path = Path()
    var command: Character?
    var numbers: [CGFloat] = []
    var current = CGPoint.zero
    var subpath = CGPoint.zero
    var literal = ""

    func endNumber() {
      guard !literal.isEmpty else { return }
      numbers.append(CGFloat(Double(literal) ?? 0))
      literal = ""
    }

    func flush() {
      guard let command else { return }
      if command == "Z" {
        path.closeSubpath()
        current = subpath
        return
      }
      var i = 0
      func next() -> CGFloat {
        defer { i += 1 }
        return numbers[i]
      }
      while i < numbers.count {
        switch command {
        case "M":
          let point = CGPoint(x: next(), y: next())
          path.move(to: point)
          current = point
          subpath = point
        case "L":
          let point = CGPoint(x: next(), y: next())
          path.addLine(to: point)
          current = point
        case "H":
          let point = CGPoint(x: next(), y: current.y)
          path.addLine(to: point)
          current = point
        case "V":
          let point = CGPoint(x: current.x, y: next())
          path.addLine(to: point)
          current = point
        case "Q":
          let control = CGPoint(x: next(), y: next())
          let point = CGPoint(x: next(), y: next())
          path.addQuadCurve(to: point, control: control)
          current = point
        default:
          i = numbers.count
        }
      }
    }

    for character in d {
      if character == "-" || character == "+" {
        endNumber()
        literal = String(character)
      } else if character.isNumber || character == "." {
        literal.append(character)
      } else if character.isLetter {
        endNumber()
        flush()
        command = character
        numbers.removeAll()
      } else {
        endNumber()
      }
    }
    endNumber()
    flush()
    return path
  }
}

#Preview {
  VStack(alignment: .leading, spacing: 24) {
    LogoLockup()
    LogoLockup(width: 299.4)
    LogoLockup(width: 168, palette: .onAccent)
      .padding(Metrics.Space.block)
      .background(Tokens.Accent.primary, in: .rect(cornerRadius: Metrics.Radius.control))
  }
  .padding()
  .background(Tokens.Night.panel)
}
