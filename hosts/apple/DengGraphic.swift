import SwiftUI

// The protocol carries geometry, not platform drawing code or SVG markup.
// Chart scales, positions and colors have already been resolved in MoonBit.
struct DengUiGraphic: Codable, Equatable, Sendable {
  struct Paint: Codable, Equatable, Sendable {
    let light, dark, opacity: Int
    var valid: Bool {
      (0...0xffffff).contains(light) && (0...0xffffff).contains(dark) && (0...100).contains(opacity)
    }
  }

  struct Shape: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable { case stroke, fill, dot }
    let kind: Kind
    let paint: Paint
    let points: [CGPoint]
    let size: Int
    let square: Bool?

    init(from decoder: Decoder) throws {
      let object = try decoder.container(keyedBy: CodingKeys.self)
      kind = try object.decode(Kind.self, forKey: .kind)
      paint = try object.decode(Paint.self, forKey: .paint)
      size = try object.decode(Int.self, forKey: .size)
      square = try object.decodeIfPresent(Bool.self, forKey: .square)
      // CGPoint's decoder ignores trailing coordinates. Read complete
      // pairs here so every host accepts the same set of drawings.
      var source = try object.nestedUnkeyedContainer(forKey: .points)
      var result: [CGPoint] = []
      while !source.isAtEnd {
        var pair = try source.nestedUnkeyedContainer()
        let x = try pair.decode(Int.self)
        let y = try pair.decode(Int.self)
        guard pair.isAtEnd, result.count < 4096, (0...1000).contains(x), (0...1000).contains(y) else {
          throw DecodingError.dataCorruptedError(in: pair, debugDescription: "Invalid graphic point")
        }
        result.append(CGPoint(x: x, y: y))
      }
      points = result
    }

    var valid: Bool {
      guard paint.valid, square == nil || kind == .dot else { return false }
      switch kind {
      case .stroke: return points.count >= 2 && (1...32).contains(size)
      case .fill: return points.count >= 3 && size == 0
      case .dot: return points.count == 1 && (1...32).contains(size)
      }
    }
  }

  let id: String
  let title, summary: DengUiText
  let height: Int
  let shapes: [Shape]
  let values: [Int32]?

  var valid: Bool {
    guard !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
          (48...480).contains(height), (1...512).contains(shapes.count) else { return false }
    if let values, !(1...256).contains(values.count) { return false }
    var remaining = 4096
    for shape in shapes {
      remaining -= shape.points.count
      if remaining < 0 || !shape.valid { return false }
      if shape.kind == .dot && shape.size * 2 >= height { return false }
    }
    return true
  }
}

struct DengGraphic: View {
  let graphic: DengUiGraphic
  let title, summary: String
  let muted: Color
  let motion: DengUiMotion?
  var caption: ((String, String) -> AnyView)? = nil
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    let dark = scheme == .dark
    VStack(alignment: .leading, spacing: 4) {
      if caption == nil {
        Text(title).font(.headline)
        Text(summary).font(.subheadline).monospacedDigit().foregroundStyle(muted)
      }
      Canvas { context, size in
        let margin = graphic.shapes.reduce(CGFloat.zero) { value, shape in
          max(value, CGFloat(shape.size) * (shape.kind == .dot ? 1 : 0.5))
        }
        let inner = CGRect(origin: .zero, size: size).insetBy(dx: margin, dy: margin)
        guard !inner.isEmpty else { return }
        func position(_ p: CGPoint) -> CGPoint {
          CGPoint(x: inner.minX + inner.width * p.x / 1000,
                  y: inner.minY + inner.height * p.y / 1000)
        }
        for layer in graphic.shapes {
          let paint = layer.paint
          let color = Color(rgb: dark ? paint.dark : paint.light).opacity(Double(paint.opacity) / 100)
          guard let start = layer.points.first.map(position) else { continue }
          let measure = CGFloat(layer.size)
          if layer.kind == .dot {
            let rect = CGRect(x: start.x - measure, y: start.y - measure,
                              width: 2 * measure, height: 2 * measure)
            context.fill(layer.square == true ? Path(rect) : Path(ellipseIn: rect), with: .color(color))
            continue
          }
          var path = Path()
          path.move(to: start)
          for p in layer.points.dropFirst() { path.addLine(to: position(p)) }
          if layer.kind == .fill {
            path.closeSubpath()
            context.fill(path, with: .color(color))
          } else {
            context.stroke(path, with: .color(color),
                           style: StrokeStyle(lineWidth: measure, lineCap: .round, lineJoin: .round))
          }
        }
      }
      .frame(height: CGFloat(graphic.height))
      .modifier(DengValueReveal(value: graphic.shapes, motion: motion))
      .padding(.top, caption == nil ? 8 : 0)
      if let caption { caption(title, summary) }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityAddTraits(.isImage)
    .accessibilityLabel(Text(title))
    .accessibilityValue(Text(summary))
    .accessibilityIdentifier(graphic.id)
  }
}
