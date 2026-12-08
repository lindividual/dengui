import Foundation
import SwiftUI

// SVG path data parsing for vector shapes. The framework encodes shapes
// as the SVG `d` attribute — the same format web Path2D and Compose
// PathParser consume natively — so this parser is the Apple-side
// equivalent. Covers the command set icon authoring actually uses:
// M/L/H/V/C/Q/Z, absolute and relative, with implicit repetition.

private enum PathToken {
  case command(Character)
  case number(Double)
}

private let pathTokenRegex = try! NSRegularExpression(
  pattern: #"([A-Za-z])|([+-]?(?:(?:\d+\.\d*)|(?:\.\d+)|(?:\d+))(?:[eE][+-]?\d+)?)"#
)

private func tokenizePathData(_ data: String) -> [PathToken] {
  // SVG numbers may be implicitly separated: "10-5" is 10 and -5, and
  // "1.99.9" is 1.99 followed by .9. A grammar-aware regex is more reliable
  // than delimiter scanning here because exponent signs belong to the current
  // number while a second decimal point starts the next one.
  let source = data as NSString
  var tokens: [PathToken] = []
  let matches = pathTokenRegex.matches(
    in: data,
    range: NSRange(location: 0, length: source.length)
  )
  for match in matches {
    if match.range(at: 1).location != NSNotFound {
      let command = source.substring(with: match.range(at: 1))
      if let c = command.first {
        tokens.append(.command(c))
      }
    } else if match.range(at: 2).location != NSNotFound,
              let value = Double(source.substring(with: match.range(at: 2))) {
      tokens.append(.number(value))
    }
  }
  return tokens
}

/// Path construction commands in the data's own coordinates — the
/// backend-neutral parse result. SwiftUI and AppKit painters each walk
/// the verbs with their own path type.
enum VectorVerb {
  case move(CGPoint)
  case line(CGPoint)
  case curve(CGPoint, CGPoint, CGPoint)
  case quad(CGPoint, CGPoint)
  case close
}

private let vectorPathReportLock = NSLock()
private var reportedVectorPathIssues = Set<String>()

private func reportVectorPathIssue(_ data: String, _ issue: String) {
  let key = issue + "|" + data
  vectorPathReportLock.lock()
  let inserted = reportedVectorPathIssues.insert(key).inserted
  vectorPathReportLock.unlock()
  guard inserted else { return }
  let oneLine = data.replacingOccurrences(of: "\n", with: " ")
  fputs("dengui vector path: \(issue); path data: \(oneLine)\n", stderr)
}

/// Parse SVG path data into verbs in the data's own coordinates.
/// Unknown or unsupported commands (arcs) end parsing rather than
/// corrupting the figure — a partial icon beats a wrong one, but the host
/// reports the truncation instead of letting the icon fail silently.
func parseVectorVerbs(_ data: String) -> [VectorVerb] {
  let tokens = tokenizePathData(data)
  var verbs: [VectorVerb] = []
  var i = 0
  var cur = CGPoint.zero
  var start = CGPoint.zero
  var cmd: Character = "M"
  func number() -> Double? {
    guard i < tokens.count, case .number(let n) = tokens[i] else { return nil }
    i += 1
    return n
  }
  func point(_ relative: Bool) -> CGPoint? {
    guard let x = number(), let y = number() else { return nil }
    let p = CGPoint(x: x, y: y)
    return relative ? CGPoint(x: cur.x + p.x, y: cur.y + p.y) : p
  }
  while i < tokens.count {
    if case .command(let c) = tokens[i] {
      cmd = c
      i += 1
    }
    let rel = cmd.isLowercase
    switch Character(cmd.uppercased()) {
    case "M":
      guard let p = point(rel) else {
        reportVectorPathIssue(data, "truncated move command")
        return verbs
      }
      verbs.append(.move(p))
      cur = p
      start = p
      // subsequent coordinate pairs are implicit lines
      cmd = rel ? "l" : "L"
    case "L":
      guard let p = point(rel) else {
        reportVectorPathIssue(data, "truncated line command")
        return verbs
      }
      verbs.append(.line(p))
      cur = p
    case "H":
      guard let x = number() else {
        reportVectorPathIssue(data, "truncated horizontal-line command")
        return verbs
      }
      let nx = rel ? cur.x + x : x
      cur = CGPoint(x: nx, y: cur.y)
      verbs.append(.line(cur))
    case "V":
      guard let y = number() else {
        reportVectorPathIssue(data, "truncated vertical-line command")
        return verbs
      }
      let ny = rel ? cur.y + y : y
      cur = CGPoint(x: cur.x, y: ny)
      verbs.append(.line(cur))
    case "C":
      guard let c1 = point(rel), let c2 = point(rel), let p = point(rel) else {
        reportVectorPathIssue(data, "truncated cubic-curve command")
        return verbs
      }
      verbs.append(.curve(c1, c2, p))
      cur = p
    case "Q":
      guard let c1 = point(rel), let p = point(rel) else {
        reportVectorPathIssue(data, "truncated quadratic-curve command")
        return verbs
      }
      verbs.append(.quad(c1, p))
      cur = p
    case "Z":
      verbs.append(.close)
      cur = start
    default:
      reportVectorPathIssue(data, "unsupported path command '\(cmd)'")
      return verbs
    }
  }
  if verbs.isEmpty && !data.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
    reportVectorPathIssue(data, "no renderable path verbs")
  }
  return verbs
}

/// Parse SVG path data into a SwiftUI Path in the data's own coordinates.
func parseVectorPath(_ data: String) -> Path {
  var path = Path()
  for verb in parseVectorVerbs(data) {
    switch verb {
    case .move(let p): path.move(to: p)
    case .line(let p): path.addLine(to: p)
    case .curve(let c1, let c2, let p): path.addCurve(to: p, control1: c1, control2: c2)
    case .quad(let c1, let p): path.addQuadCurve(to: p, control: c1)
    case .close: path.closeSubpath()
    }
  }
  return path
}

#if os(macOS)
import AppKit

/// AppKit canvas-shell interpreter: verbs aspect-fit scaled from the square
/// authoring viewport into the target rect, centered on the unused axis, in
/// the view's flipped coordinates (the shell paints MoonBit coordinates
/// directly). This square form is the compatibility entry point for existing
/// display lists.
func vectorBezierPath(_ data: String, viewport: Double, in rect: NSRect) -> NSBezierPath {
  vectorBezierPath(data, viewportWidth: viewport, viewportHeight: viewport, in: rect)
}

/// Rectangular-viewport form used by vector assets whose SVG viewBox is not
/// square. Scaling remains uniform aspect-fit; the x/y viewport dimensions
/// only establish the coordinate ratio and centering behavior.
func vectorBezierPath(_ data: String, viewportWidth: Double, viewportHeight: Double, in rect: NSRect) -> NSBezierPath {
  let bezier = NSBezierPath()
  guard viewportWidth > 0, viewportHeight > 0 else { return bezier }
  let factor = min(rect.width / viewportWidth, rect.height / viewportHeight)
  let width = viewportWidth * factor
  let height = viewportHeight * factor
  let origin = CGPoint(
    x: rect.minX + (rect.width - width) / 2,
    y: rect.minY + (rect.height - height) / 2
  )
  func scale(_ p: CGPoint) -> CGPoint {
    CGPoint(x: origin.x + p.x * factor, y: origin.y + p.y * factor)
  }
  for verb in parseVectorVerbs(data) {
    switch verb {
    case .move(let p): bezier.move(to: scale(p))
    case .line(let p): bezier.line(to: scale(p))
    case .curve(let c1, let c2, let p):
      bezier.curve(to: scale(p), controlPoint1: scale(c1), controlPoint2: scale(c2))
    case .quad(let c1, let p):
      // NSBezierPath has no quadratic primitive; elevate to cubic —
      // exact for degree-2 curves: c1' = p0 + 2/3(c-p0), c2' = p1 + 2/3(c-p1)
      let end = scale(p)
      let control = scale(c1)
      let start = bezier.currentPoint
      let k: CGFloat = 2.0 / 3.0
      let cc1 = CGPoint(x: start.x + k * (control.x - start.x), y: start.y + k * (control.y - start.y))
      let cc2 = CGPoint(x: end.x + k * (control.x - end.x), y: end.y + k * (control.y - end.y))
      bezier.curve(to: end, controlPoint1: cc1, controlPoint2: cc2)
    case .close: bezier.close()
    }
  }
  return bezier
}
#endif

/// A Shape that renders SVG path data aspect-fit scaled from its square or
/// rectangular authoring viewport into the target rect, centered on the
/// unused axis.
struct VectorShape: Shape {
  let pathData: String
  let viewportWidth: CGFloat
  let viewportHeight: CGFloat

  init(pathData: String, viewport: CGFloat) {
    self.pathData = pathData
    self.viewportWidth = viewport
    self.viewportHeight = viewport
  }

  init(pathData: String, viewportWidth: CGFloat, viewportHeight: CGFloat) {
    self.pathData = pathData
    self.viewportWidth = viewportWidth
    self.viewportHeight = viewportHeight
  }

  func path(in rect: CGRect) -> Path {
    guard viewportWidth > 0, viewportHeight > 0 else { return Path() }
    let parsed = parseVectorPath(pathData)
    let factor = min(rect.width / viewportWidth, rect.height / viewportHeight)
    let width = viewportWidth * factor
    let height = viewportHeight * factor
    let shift = CGAffineTransform(
      translationX: rect.minX + (rect.width - width) / 2,
      y: rect.minY + (rect.height - height) / 2
    )
    let scale = CGAffineTransform(scaleX: factor, y: factor)
    return parsed.applying(scale.concatenating(shift))
  }
}
