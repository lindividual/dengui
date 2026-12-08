import SwiftUI

/// 品牌锁定组合：「m」标记 + 词标 "adolumo" —— **与 web 登录页同一个版本**。
///
/// 标记与词标是**同一套坐标**（`LogoPaths`）：标记只占左侧 65 宽，词标从 71 起，两者共用
/// 一条基线。所以标记就是词首那个 "m" 的字形——它不是「标 + 字」两张图拼起来的。
/// 也因为它是一整条词，宽高比很扁（299.4 : 41 ≈ 7.3:1）：拿来放的地方要按**整组**的宽度想，
/// 不能按标记的宽度想（同样的宽度下，标记只剩原来的一半高）。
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
    // 标的形状由 `Path` 画，而 `Shape` 在 RTL 下会被系统**水平镜像**（阿语下实测整
    // 个词标左右翻转）。标是品牌资产，不是文字，任何语言下都长这样：把它钉在 LTR。
    // 顺带把 `ZStack` 的 `.topLeading` 也钉住——“m”在词首那个位置也不能跟着翻。
    .environment(\.layoutDirection, .leftToRight)
    .accessibilityElement()
    .accessibilityLabel("Madolumo")
  }

  /// 取哪一套颜色。
  enum Palette {
    /// 普通底（登录页那种夜景 / 系统底）。
    case brand
    /// 压在满铺主题色的面上（`HomeView` 的顶栏）。
    ///
    /// **两档绿对着底翻**：底是深绿时标用亮绿、底是亮绿时标用深绿 —— 也就是
    /// `Brand.logoAccent`（它本来就与 `logoPrimary` 互为镜像），内腔取底色本身，
    /// 于是「拱窗」读起来是挖空的。反差是 3.75:1，对**标**（一块图形，不是正文）
    /// 够用；同一屏里的文字不取这一档，走 `Accent.onPrimary`
    ///（浅色白字压深绿 5.8:1、深色夜底字压亮绿 11.5:1）。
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

/// 词标解析一次就够：11.5k 个字符，别每次求值 `body` 都重来。
private enum WordPath {
  static let path = SVGPath.parse(LogoPaths.word)
}

/// 把一条路径摆进锁定组合的坐标系再整体缩放。
private struct LockupShape: Shape {
  let path: Path
  let scale: CGFloat
  /// 在组合坐标系里的 y 偏移（标记要用，词标是 0）。
  let y: CGFloat

  func path(in rect: CGRect) -> Path {
    path
      .applying(CGAffineTransform(scaleX: scale, y: scale))
      .offsetBy(dx: rect.minX, dy: rect.minY + y)
  }
}

/// 极小的 SVG `d` 解析器：只认词标用到的那几条**绝对**命令
///（M / L / H / V / Q / Z）。
///
/// 不引解析库：整个仓库只有这一处要读 SVG，而这段 `d` 是自家脚本的产物
///（`Tools/gen-logo-paths.py`），命令集是封闭且已知的。引一个通用解析器，
/// 等于为 6 条命令养一整套相对命令 / 弧线 / 指数记法的代码。
///
/// 不去做成「通用 SVG」：真要通用，得连 `transform`、`style`、`viewBox` 一起管，
/// 而这里的输入永远只有一个，是生成出来的。
enum SVGPath {
  static func parse(_ d: String) -> Path {
    var path = Path()
    var command: Character?
    var numbers: [CGFloat] = []
    var current = CGPoint.zero
    /// 子路径的起点：`Z` 之后当前点回到这里。
    var subpath = CGPoint.zero
    /// 正在拼的数字。SVG 允许省略分隔符（`1.5-3` 是两个数），所以按「遇到新数字的开始」切。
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
          // 不认识的命令：吃掉这一段数值，别卡在原地。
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
