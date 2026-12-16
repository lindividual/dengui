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

  struct Chart: Codable, Equatable, Sendable {
    struct Series: Codable, Equatable, Sendable {
      enum Kind: String, Codable, Sendable { case line, area, bars, scatter }
      let name: String
      let kind: Kind
      let color: Paint
      let right_axis: Bool
      let values: [Double?]
    }
    struct Label: Codable, Equatable, Sendable {
      let x, y: Int
      let text: String
      let end_align: Bool
    }
    struct Tip: Codable, Equatable, Sendable {
      let x: Int
      let text: String
    }
    enum Legend: String, Codable, Sendable { case hidden, top, bottom }
    let x: [Double]
    let series: [Series]
    let labels: [Label]
    let tips: [Tip]
    let legend: Legend
    let dashed: [Int]
    let dashedSet: Set<Int>

    private enum CodingKeys: String, CodingKey {
      case x, series, labels, tips, legend, dashed
    }

    init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      x = try c.decode([Double].self, forKey: .x)
      series = try c.decode([Series].self, forKey: .series)
      labels = try c.decode([Label].self, forKey: .labels)
      tips = try c.decode([Tip].self, forKey: .tips)
      legend = try c.decode(Legend.self, forKey: .legend)
      dashed = try c.decode([Int].self, forKey: .dashed)
      dashedSet = Set(dashed)
    }

    func valid(for shapes: [Shape]) -> Bool {
      guard (1...256).contains(x.count), (1...8).contains(series.count),
            labels.count <= 512, dashed.count <= shapes.count,
            tips.isEmpty || tips.count == x.count else { return false }
      for i in x.indices where !x[i].isFinite || (i > 0 && x[i] <= x[i-1]) { return false }
      for field in series {
        guard field.color.valid, field.name.utf16.count <= 128,
              field.values.count == x.count,
              field.values.allSatisfy({ $0?.isFinite ?? true }) else { return false }
      }
      return labels.allSatisfy {
        (0...1000).contains($0.x) && (0...1000).contains($0.y) && $0.text.utf16.count <= 128
      } && tips.allSatisfy {
        (0...1000).contains($0.x) && $0.text.utf16.count <= 2048
      } && dashed.allSatisfy { shapes.indices.contains($0) && shapes[$0].kind == .stroke }
    }
  }

  struct Viewport: Codable, Equatable, Sendable {
    let left, right, top, bottom: Int
    let limit: CGFloat
    let vertical, pan: Bool
    let shapes, labels: [Int]

    var center: CGPoint {
      CGPoint(x: CGFloat(left + right) / 2, y: CGFloat(top + bottom) / 2)
    }
    func visible(_ point: CGPoint, mode: Int) -> Bool {
      (mode & 1 == 0 || (CGFloat(left)...CGFloat(right)).contains(point.x)) &&
        (mode & 2 == 0 || (CGFloat(top)...CGFloat(bottom)).contains(point.y))
    }
  }

  let viewport: Viewport?
  let actions: [DengUiAction]?
  let chart: Chart?
  let id: String
  let title, summary: DengUiText
  let height: Int
  let shapes: [Shape]
  let values: [Int32]?

  var valid: Bool {
    guard !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
          (48...480).contains(height), (1...512).contains(shapes.count) else { return false }
    if let values, !(1...256).contains(values.count) { return false }
    if let actions, actions.isEmpty || actions.count != chart?.tips.count { return false }
    if let chart, !chart.valid(for: shapes) { return false }
    if let v = viewport {
      guard let chart, v.left >= 0, v.left < v.right, v.right <= 1000,
            v.top >= 0, v.top < v.bottom, v.bottom <= 1000, v.limit > 1, v.limit <= 64,
            v.shapes.count == shapes.count, v.labels.count == chart.labels.count,
            v.shapes.allSatisfy({ (0...3).contains($0) }),
            v.labels.allSatisfy({ (0...3).contains($0) }) else { return false }
    }
    var remaining = 4096
    for shape in shapes {
      remaining -= shape.points.count
      if remaining < 0 || !shape.valid { return false }
      if shape.kind == .dot && shape.size * 2 >= height { return false }
    }
    return true
  }
}

struct DengChartCamera {
  var scale: CGFloat = 1
  var dx: CGFloat = 0
  var dy: CGFloat = 0

  func x(_ value: Int) -> CGFloat { CGFloat(value) * scale + dx }

  func changed(_ view: DengUiGraphic.Viewport, factor: CGFloat, anchor: CGPoint,
               shift: CGSize = .zero) -> Self {
    let next = min(max(1, scale * factor), view.limit)
    func move(_ offset: CGFloat, _ center: CGFloat, _ delta: CGFloat,
              _ lower: Int, _ upper: Int) -> CGFloat {
      let value = center + (offset - center) * (next / scale) + (view.pan ? delta : 0)
      return min(CGFloat(lower) * (1 - next), max(CGFloat(upper) * (1 - next), value))
    }
    return Self(scale: next, dx: move(dx, anchor.x, shift.width, view.left, view.right),
                dy: move(dy, anchor.y, shift.height, view.top, view.bottom))
  }
}

struct DengGraphic: View {
  let graphic: DengUiGraphic
  let title, summary: String
  let muted: Color
  let motion: DengUiMotion?
  let onTrigger: (DengUiAction) -> Void
  var caption: ((String, String) -> AnyView)? = nil
  @Environment(\.colorScheme) private var scheme

  @State private var camera = DengChartCamera()
  @State private var dragOrigin: DengChartCamera?
  @State private var pinchOrigin: DengChartCamera?
  @State private var selected: DengUiGraphic.Chart.Tip?

  private struct CameraKey: Equatable {
    let id: String
    let left, right, top, bottom: Int
    let limit: CGFloat
    let pan, vertical: Bool

    init(_ id: String, _ view: DengUiGraphic.Viewport?) {
      self.id = id
      left = view?.left ?? 0
      right = view?.right ?? 0
      top = view?.top ?? 0
      bottom = view?.bottom ?? 0
      limit = view?.limit ?? 1
      pan = view?.pan ?? false
      vertical = view?.vertical ?? false
    }
  }

  private var cameraKey: CameraKey { CameraKey(graphic.id, graphic.viewport) }

  private var margin: CGFloat {
    graphic.shapes.reduce(CGFloat.zero) { value, shape in
      max(value, CGFloat(shape.size) * (shape.kind == .dot ? 1 : 0.5))
    }
  }

  private func legend(_ chart: DengUiGraphic.Chart) -> some View {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), alignment: .leading)], alignment: .leading) {
      ForEach(chart.series.indices, id: \.self) { index in
        let field = chart.series[index]
        let paint = field.color
        HStack(spacing: 5) {
          Circle().fill(Color(rgb: scheme == .dark ? paint.dark : paint.light))
            .opacity(Double(paint.opacity) / 100).frame(width: 9, height: 9)
          Text(field.name.isEmpty ? title : field.name).font(.caption)
        }
      }
    }
  }

  private func select(_ location: CGPoint, width: CGFloat, activate: Bool = false) {
    let x = (location.x - margin) * 1000 / max(1, width - 2 * margin)
    guard let tips = graphic.chart?.tips,
          let i = tips.indices.filter({ index in
            let point = CGPoint(x: camera.x(tips[index].x), y: 0)
            return graphic.viewport?.visible(point, mode: 1) ?? true
          }).min(by: { abs(camera.x(tips[$0].x) - x) < abs(camera.x(tips[$1].x) - x) })
    else { return }
    selected = tips[i]
    if activate, let actions = graphic.actions { onTrigger(actions[i]) }
  }

  private func pinchGesture(_ view: DengUiGraphic.Viewport, size: CGSize) -> some Gesture {
    let sx = 1000 / max(1, size.width - 2 * margin)
    let sy = 1000 / max(1, size.height - 2 * margin)
    return MagnifyGesture().onChanged { value in
      selected = nil
      if pinchOrigin == nil { pinchOrigin = camera }
      let anchor = CGPoint(x: (value.startAnchor.x * size.width - margin) * sx,
                           y: (value.startAnchor.y * size.height - margin) * sy)
      camera = (pinchOrigin ?? camera).changed(view, factor: value.magnification, anchor: anchor)
    }.onEnded { _ in pinchOrigin = nil }
  }

  private func dragGesture(_ view: DengUiGraphic.Viewport, size: CGSize) -> some Gesture {
    let sx = 1000 / max(1, size.width - 2 * margin)
    let sy = 1000 / max(1, size.height - 2 * margin)
    return DragGesture().onChanged { value in
      guard view.pan, pinchOrigin == nil, camera.scale > 1 else { return }
      selected = nil
      if dragOrigin == nil { dragOrigin = camera }
      let shift = CGSize(width: value.translation.width * sx, height: value.translation.height * sy)
      camera = (dragOrigin ?? camera).changed(view, factor: 1, anchor: view.center, shift: shift)
    }.onEnded { _ in dragOrigin = nil }
  }

  private func controls(_ view: DengUiGraphic.Viewport) -> some View {
    HStack {
      Button("−") {
        selected = nil
        camera = camera.changed(view, factor: 1 / 1.5, anchor: view.center)
      }.disabled(camera.scale <= 1).accessibilityLabel("Zoom out")
      Button {
        selected = nil
        camera = DengChartCamera()
      } label: {
        Text(Double(camera.scale).formatted(.number.precision(.fractionLength(0...2))) + "×")
          .monospacedDigit()
      }.disabled(camera.scale <= 1).accessibilityLabel("Reset zoom")
      Button("+") {
        selected = nil
        camera = camera.changed(view, factor: 1.5, anchor: view.center)
      }.disabled(camera.scale >= view.limit).accessibilityLabel("Zoom in")
    }.buttonStyle(.bordered)
  }

  var body: some View {
    let dark = scheme == .dark
    VStack(alignment: .leading, spacing: 4) {
      if caption == nil {
        Text(title).font(.headline)
        Text(summary).font(.subheadline).monospacedDigit().foregroundStyle(muted)
      }
      if let chart = graphic.chart, chart.legend == .top { legend(chart) }
      Canvas { [camera] context, size in
        let inner = CGRect(origin: .zero, size: size).insetBy(dx: margin, dy: margin)
        guard !inner.isEmpty else { return }
        let view = graphic.viewport
        func project(_ point: CGPoint, _ mode: Int) -> CGPoint {
          CGPoint(x: mode & 1 != 0 ? point.x * camera.scale + camera.dx : point.x,
                  y: mode & 2 != 0 && view?.vertical == true ? point.y * camera.scale + camera.dy : point.y)
        }
        func position(_ p: CGPoint) -> CGPoint {
          CGPoint(x: inner.minX + inner.width * p.x / 1000,
                  y: inner.minY + inner.height * p.y / 1000)
        }
        let dashed = graphic.chart?.dashedSet ?? []
        for (index, layer) in graphic.shapes.enumerated() {
          let paint = layer.paint
          let color = Color(rgb: dark ? paint.dark : paint.light).opacity(Double(paint.opacity) / 100)
          let mode = view?.shapes[index] ?? 0
          guard let first = layer.points.first else { continue }
          let point = project(first, mode)
          let start = position(point)
          var surface = context
          if let view {
            if mode == 3 && layer.kind != .dot {
              let a = position(CGPoint(x: view.left, y: view.top))
              let b = position(CGPoint(x: view.right, y: view.bottom))
              surface.clip(to: Path(CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y)))
            } else if !view.visible(point, mode: mode) { continue }
          }
          let measure = CGFloat(layer.size)
          if layer.kind == .dot {
            let rect = CGRect(x: start.x - measure, y: start.y - measure,
                              width: 2 * measure, height: 2 * measure)
            surface.fill(layer.square == true ? Path(rect) : Path(ellipseIn: rect), with: .color(color))
            continue
          }
          var path = Path()
          path.move(to: start)
          for p in layer.points.dropFirst() { path.addLine(to: position(project(p, mode))) }
          if layer.kind == .fill {
            path.closeSubpath()
            surface.fill(path, with: .color(color))
          } else {
            surface.stroke(path, with: .color(color),
                           style: StrokeStyle(lineWidth: measure, lineCap: .round, lineJoin: .round,
                                              dash: dashed.contains(index) ? [6, 6] : []))
          }
        }
        for (index, label) in (graphic.chart?.labels ?? []).enumerated() {
          let mode = view?.labels[index] ?? 0
          let point = project(CGPoint(x: label.x, y: label.y), mode)
          if let view, !view.visible(point, mode: mode) { continue }
          let text = Text(label.text).font(.system(size: 11)).monospacedDigit().foregroundColor(muted)
          context.draw(text, at: position(point),
                       anchor: label.end_align ? .trailing : .center)
        }
        if let selected {
          let cursorTop = CGFloat(view?.top ?? 0)
          let hasBottomTicks = (graphic.chart?.labels ?? []).contains { $0.y > 850 }
          let cursorBottom = CGFloat(view?.bottom ?? (hasBottomTicks ? 820 : 1000))
          var cursor = Path()
          cursor.move(to: position(CGPoint(x: camera.x(selected.x), y: cursorTop)))
          cursor.addLine(to: position(CGPoint(x: camera.x(selected.x), y: cursorBottom)))
          context.stroke(cursor, with: .color(muted), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
      }
      .frame(height: CGFloat(graphic.height))
      .modifier(DengValueReveal(value: graphic.shapes, motion: motion))
      .overlay {
        if graphic.chart?.tips.isEmpty == false || graphic.viewport != nil {
          GeometryReader { proxy in
            Color.clear.contentShape(Rectangle())
              .simultaneousGesture(graphic.viewport.map { pinchGesture($0, size: proxy.size) })
              .simultaneousGesture(
                graphic.viewport.map { dragGesture($0, size: proxy.size) },
                including: (graphic.viewport?.pan == true && camera.scale > 1) ? .all : .none
              )
              .onTapGesture { point in select(point, width: proxy.size.width, activate: true) }
              .onContinuousHover { phase in
                switch phase {
                case .active(let point): select(point, width: proxy.size.width)
                case .ended: selected = nil
                }
              }
          }
        }
      }
      .padding(.top, caption == nil ? 8 : 0)
      if let selected { Text(selected.text).font(.caption).monospacedDigit() }
      if let view = graphic.viewport { controls(view) }
      if let chart = graphic.chart, chart.legend == .bottom { legend(chart) }
      if let caption { caption(title, summary) }
    }
    .onChange(of: graphic.chart) {
      selected = nil
    }
    .onChange(of: cameraKey) {
      selected = nil
      camera = DengChartCamera()
    }
    .accessibilityElement(children: graphic.viewport == nil ? .ignore : .contain)
    .accessibilityAddTraits(.isImage)
    .accessibilityLabel(Text(title))
    .accessibilityValue(Text(selected?.text ?? summary))
    .accessibilityIdentifier(graphic.id)
  }
}
