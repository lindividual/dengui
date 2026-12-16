///|
priv struct ChartStack {
  right_axis : Bool
  kind : UiChartKind
  curve : UiChartCurve
  slot : Int32
  positive : Array[Double]
  negative : Array[Double]
}

///|
priv struct ChartLayer {
  field : ChartField
  kind : UiChartKind
  curve : UiChartCurve
  slot : Int32
  samples : Array[(Double, Double)?]
  stacked : Bool
  dashed : Bool
  markers : Bool
}

///|
// Scale cumulative endpoints, but keep the original measurements for
// labels, tips and semantic reads.
fn chart_bounds(
  layers : Array[ChartLayer],
  right : Bool,
  fixed : (Double, Double)?,
) -> (Double, Double)? {
  let mut low : Double? = None
  let mut high : Double? = None
  for layer in layers {
    if layer.field.right_axis != right {
      continue
    }
    for sample in layer.samples {
      if sample is Some((base, top)) {
        let bottom = if layer.kind is (Bars | Area) { base } else { top }
        low = Some(low.unwrap_or(top).min(top).min(bottom))
        high = Some(high.unwrap_or(top).max(top).max(bottom))
      }
    }
  }
  guard low is Some(minimum) && high is Some(maximum) else { return None }
  let (a, b) = fixed.unwrap_or((minimum, maximum))
  guard (b - a).is_finite() &&
    a <= minimum &&
    b >= maximum &&
    (fixed is None || a < b) else {
    return None
  }
  Some((a, b))
}

///|
priv struct ChartPlot {
  shapes : Array[UiShape]
  info : ChartInfo
  xmin : Double
  xmax : Double
  bin : Double
  xs : Array[Double]
  left : Int32
  right : Int32
  top : Int32
  bottom : Int32
  low : Double
  high : Double
  slots : Int32
  slot_width : Double
  labels : Bool
}

///|
// Reserve half a bin at either end for bars. Use the smallest interval
// for irregular X data so columns cannot overlap neighbouring samples.
fn ChartPlot::new(
  shapes : Array[UiShape],
  info : ChartInfo,
  xmin : Double,
  xmax : Double,
  low : Double,
  high : Double,
  slots : Int32,
  axes : Bool,
  labels : Bool,
) -> ChartPlot {
  let left = if axes { 168 } else { 24 }
  let right = if !axes {
    976
  } else if info.series.iter().any(f => f.right_axis) {
    832
  } else {
    928
  }
  let top = if labels { 132 } else { 60 }
  let bottom = if axes { 820 } else { 940 }
  let width = (right - left).to_double()
  let span = xmax - xmin
  let mut gap = 1.0
  if slots > 0 && span > 0.0 {
    for i in 1..<info.x.length() {
      gap = gap.min((info.x[i] - info.x[i - 1]) / span)
    }
  }
  let bin = if slots == 0 {
    0.0
  } else if span == 0.0 {
    width
  } else {
    width * gap / (1.0 + gap)
  }
  let plot : ChartPlot = {
    shapes,
    info,
    xmin,
    xmax,
    bin,
    xs: [],
    left,
    right,
    top,
    bottom,
    low,
    high,
    slots,
    slot_width: bin / slots.max(1).to_double(),
    labels,
  }
  for x in info.x {
    plot.xs.push(plot.x(x))
  }
  plot
}

///|
fn ChartPlot::x(self : ChartPlot, value : Double) -> Double {
  let u = if self.xmax == self.xmin {
    0.5
  } else {
    (value - self.xmin) / (self.xmax - self.xmin)
  }
  self.left.to_double() +
  self.bin / 2.0 +
  ((self.right - self.left).to_double() - self.bin) * u
}

///|
fn ChartPlot::y(self : ChartPlot, value : Double) -> Int32 {
  if self.high == self.low {
    return (self.top + self.bottom) / 2
  }
  let u = (self.high - value) / (self.high - self.low)
  self.top + (u * (self.bottom - self.top).to_double()).round().to_int()
}

///|
fn ChartPlot::ticks(
  self : ChartPlot,
  count : Int32,
  right : Bool,
  format : (Double) -> String,
) -> Unit {
  let x = if right { self.right + 80 } else { self.left - 20 }
  for i in 0..<=count {
    if self.high == self.low && i != 0 {
      continue
    }
    let v = if i == count {
      self.low
    } else {
      self.high - (self.high - self.low) * (i.to_double() / count.to_double())
    }
    self.info.labels.push({
      x,
      y: self.y(v),
      text: format(v),
      end_align: !right,
    })
  }
}

///|
fn ChartPlot::guides(
  self : ChartPlot,
  style : UiStyle,
  axes : Bool,
  grid : Bool,
  x_format : (Double) -> String,
  intervals : Int32,
) -> Unit {
  let ink = paint(style.light.muted, dark=style.dark.muted, opacity=15)
  let axis = { ..ink, opacity: 60, }
  if grid {
    for i in 0..<=intervals {
      let h = self.top +
        ((self.bottom - self.top) * i + intervals / 2) / intervals
      self.shapes.push(stroke([(self.left, h), (self.right, h)], ink, width=1))
    }
  }
  if grid && self.low <= 0.0 && self.high >= 0.0 && self.low < self.high {
    let zero = self.y(0.0)
    self.shapes.push(
      stroke(
        [(self.left, zero), (self.right, zero)],
        { ..ink, opacity: 45, },
        width=1,
      ),
    )
  }
  if axes {
    let outline = [
      (self.left, self.top),
      (self.left, self.bottom),
      (self.right, self.bottom),
    ]
    if self.info.series.iter().any(f => f.right_axis) {
      outline.push((self.right, self.top))
    }
    self.shapes.push(stroke(outline, axis, width=1))
    let last = self.xs.length() - 1
    let mut previous = -1000
    for i, value in self.xs {
      let x = value.floor().to_int()
      if i != last && (x - previous < 170 || self.xs[last] - value < 170.0) {
        continue
      }
      previous = x
      self.shapes.push(
        stroke([(x, self.bottom), (x, self.bottom + 24)], axis, width=1),
      )
      self.info.labels.push({
        x,
        y: 932,
        text: x_format(self.info.x[i]),
        end_align: false,
      })
    }
  }
}

///|
// Monotone cubic Hermite segments, flattened once in the shared coordinate
// system. At extrema use zero tangents, elsewhere use the lesser slope.
fn chart_path(
  points : Array[(Int32, Int32)],
  curve : UiChartCurve,
) -> Array[(Int32, Int32)] {
  let n = points.length()
  if curve == Linear || n < 2 {
    return points
  }
  fn slope(i : Int32) -> Double {
    let (x, y) = points[i]
    let (x1, y1) = points[i + 1]
    if x1 == x {
      0.0
    } else {
      (y1 - y).to_double() / (x1 - x).to_double()
    }
  }
  fn tangent(i : Int32) -> Double {
    if i == 0 {
      return slope(0)
    }
    if i == n - 1 {
      return slope(i - 1)
    }
    let a = slope(i - 1)
    let b = slope(i)
    if a * b <= 0.0 {
      0.0
    } else if a.abs() < b.abs() {
      a
    } else {
      b
    }
  }
  let result = [points[0]]
  for i in 1..<n {
    let (x, y) = points[i - 1]
    let (x1, y1) = points[i]
    if curve == Stepped {
      result.push((x1, y))
    } else {
      let dx = (x1 - x).to_double()
      let steps = (x1 - x).min(8)
      let t0 = tangent(i - 1)
      let t1 = tangent(i)
      for j in 1..<steps {
        let t = j.to_double() / steps.to_double()
        let u = 1.0 - t
        let v = y.to_double() +
          t * t * (3.0 - 2.0 * t) * (y1 - y).to_double() +
          dx * t * u * (u * t0 - t * t1)
        result.push((x + (dx * t).round().to_int(), v.round().to_int()))
      }
    }
    result.push(points[i])
  }
  result
}

///|
fn ChartPlot::draw(
  self : ChartPlot,
  layer : ChartLayer,
  format : (Double) -> String,
) -> Unit {
  let ink = layer.field.color
  let upper : Array[(Int32, Int32)] = []
  let lower : Array[(Int32, Int32)] = []
  fn flush() -> Unit {
    let count = upper.length()
    if count == 0 {
      return
    }
    if count > 1 {
      let path = chart_path(upper, layer.curve)
      if layer.kind == Area {
        let region = [lower[0]]
        region.append(path)
        if layer.stacked {
          let base = chart_path(lower, layer.curve)
          for i in 1..<base.length() {
            region.push(base[base.length() - i])
          }
        } else {
          region.push(lower[lower.length() - 1])
        }
        let alpha = if layer.stacked { 45 } else { 16 }
        self.shapes.push(
          fill(region, { ..ink, opacity: ink.opacity * alpha / 100, }),
        )
      }
      if layer.dashed {
        self.info.dashed.push(self.shapes.length())
      }
      self.shapes.push(stroke(path, ink, width=3))
    }
    if layer.markers {
      for point in upper {
        let (x, y) = point
        self.shapes.push(dot(x, y, ink, radius=3))
      }
    } else {
      let (x, y) = upper[count - 1]
      self.shapes.push(
        dot(x, y, { ..ink, opacity: ink.opacity * 20 / 100, }, radius=8),
      )
      self.shapes.push(dot(x, y, ink, radius=4))
    }
    upper.clear()
    lower.clear()
  }
  for i, sample in layer.samples {
    guard sample is Some((base, top)) else {
      flush()
      continue
    }
    let mut x = self.xs[i].floor().to_int()
    let y = self.y(top)
    match layer.kind {
      Scatter => self.shapes.push(dot(x, y, ink))
      Bars => {
        let w = self.slot_width
        let start = self.xs[i] +
          w * (layer.slot.to_double() - self.slots.to_double() / 2.0)
        let l = (start + 0.1 * w).floor().to_int()
        let r = (start + 0.9 * w).floor().to_int().max(l + 1)
        let bottom = self.y(base)
        if top != base {
          self.shapes.push(
            fill([(l, bottom), (l, y), (r, y), (r, bottom)], ink),
          )
        }
        x = (l + r) / 2
      }
      Line | Area => {
        upper.push((x, y))
        if layer.kind == Area {
          lower.push((x, self.y(base)))
        }
      }
    }
    if self.labels && layer.field.values[i] is Number(raw, ..) {
      self.info.labels.push({
        x,
        y: y - 68,
        text: format(raw),
        end_align: false,
      })
    }
  }
  flush()
}
