///|
/// Paint order for chart geometry. AllSeries draws every remaining series
/// in declaration order. Data uses the zero-based series index. Labels
/// occupy the foreground. Draw receives the shared data coordinate system.
pub(all) enum UiChartLayer {
  Grid
  Axes
  AllSeries
  Data(Int32)
  Band(Double, Double, UiPaint)
  Rule(Double, UiPaint)
  Label(Double, Double, String)
  Draw((UiChartPlane) -> Array[UiShape])
}

///|
/// The drawable bounds and converters for a custom chart layer.
pub struct UiChartPlane {
  left : Int32
  right : Int32
  top : Int32
  bottom : Int32
  priv project_x : (Double) -> Int32
  priv project_y : (Double) -> Int32
  priv project_right : (Double) -> Int32
}

///|
/// Map a data point into the same coordinate space as the series. Out-of-range
/// values clamp to the plot edge. The secondary axis defaults to the primary.
pub fn UiChartPlane::point(
  self : UiChartPlane,
  x : Double,
  y : Double,
  right_axis~ : Bool = false,
) -> (Int32, Int32) {
  (
    (self.project_x)(x),
    if right_axis {
      (self.project_right)(y)
    } else {
      (self.project_y)(y)
    },
  )
}

///|
// Bit 0 follows horizontal movement and bit 1 follows vertical movement.
// The frame stays fixed, while the tick marks move along their own axis.
#derive(Eq, Debug, FromJson, ToJson)
priv struct ChartViewport {
  left : Int32
  right : Int32
  top : Int32
  bottom : Int32
  limit : Double
  pan : Bool
  vertical : Bool
  shapes : Array[Int32]
  labels : Array[Int32]
}

///|
fn ChartViewport::valid(
  self : ChartViewport,
  shapes : Int32,
  labels : Int32,
) -> Bool {
  self.left >= 0 &&
  self.left < self.right &&
  self.right <= 1000 &&
  self.top >= 0 &&
  self.top < self.bottom &&
  self.bottom <= 1000 &&
  self.limit > 1.0 &&
  self.limit <= 64.0 &&
  self.shapes.length() == shapes &&
  self.labels.length() == labels &&
  self.shapes.iter().all(v => v >= 0 && v <= 3) &&
  self.labels.iter().all(v => v >= 0 && v <= 3)
}

///|
fn ChartPlot::compose(
  self : ChartPlot,
  other : ChartPlot,
  data : Array[ChartLayer],
  order : Array[UiChartLayer],
  style : UiStyle,
  intervals : Int32,
  x_format : (Double) -> String,
  y_format : (Double) -> String,
  right_format : (Double) -> String,
  viewport : ChartViewport,
) -> Result[Unit, String] {
  let drawn = Array::make(data.length(), false)
  let plane : UiChartPlane = {
    left: self.left,
    right: self.right,
    top: self.top,
    bottom: self.bottom,
    project_x: x => {
      self.x(x.clamp(min=self.xmin, max=self.xmax)).floor().to_int()
    },
    project_y: y => self.y(y.clamp(min=self.low, max=self.high)),
    project_right: y => other.y(y.clamp(min=other.low, max=other.high)),
  }
  fn mark(mode : Int32) -> Unit {
    while viewport.shapes.length() < self.shapes.length() {
      viewport.shapes.push(mode)
    }
    while viewport.labels.length() < self.info.labels.length() {
      viewport.labels.push(mode)
    }
  }
  fn draw(i : Int32) -> Unit {
    let layer = data[i]
    if layer.field.right_axis {
      other.draw(layer, right_format)
    } else {
      self.draw(layer, y_format)
    }
    drawn[i] = true
  }
  let mut has_axes = false
  let mut has_grid = false
  for layer in order {
    match layer {
      Grid => {
        guard !has_grid else { return Err("duplicate chart grid") }
        has_grid = true
        self.guides(style, false, true, x_format, intervals)
        mark(2)
      }
      Axes => {
        guard !has_axes else { return Err("duplicate chart axes") }
        has_axes = true
        self.ticks(intervals, false, y_format)
        if self.info.series.iter().any(f => f.right_axis) {
          other.ticks(intervals, true, right_format)
        }
        mark(2)
        self.guides(style, true, false, x_format, intervals)
        viewport.shapes.push(0)
        mark(1)
      }
      AllSeries =>
        for i in 0..<data.length() {
          if !drawn[i] {
            draw(i)
          }
        }
      Data(i) => {
        guard i >= 0 && i < data.length() && !drawn[i] else {
          return Err("invalid or repeated chart series index")
        }
        draw(i)
      }
      Band(a, b, color) => {
        guard a >= self.low && a < b && b <= self.high else {
          return Err("invalid chart band")
        }
        let y1 = self.y(a)
        let y2 = self.y(b)
        self.shapes.push(
          fill(
            [
              (self.left, y1),
              (self.right, y1),
              (self.right, y2),
              (self.left, y2),
            ],
            color,
          ),
        )
        // A partially visible band must be clipped as a polygon, even
        // when both of its horizontal edges are outside the viewport.
      }
      Rule(value, color) => {
        guard self.low <= value && value <= self.high else {
          return Err("chart rule outside scale")
        }
        let y = self.y(value)
        self.shapes.push(stroke([(self.left, y), (self.right, y)], color))
        mark(2)
      }
      Label(x, y, text) => {
        guard x >= self.xmin &&
          x <= self.xmax &&
          y >= self.low &&
          y <= self.high else {
          return Err("chart label outside scale")
        }
        self.info.labels.push({
          x: self.x(x).floor().to_int(),
          y: self.y(y),
          text,
          end_align: false,
        })
      }
      Draw(render) => {
        let shapes = render(plane)
        guard shapes.length() <= 512 - self.shapes.length() else {
          return Err("too many custom shapes")
        }
        self.shapes.append(shapes)
      }
    }
    mark(3)
  }
  guard drawn.iter().all(v => v) else {
    return Err("include every series in chart layers")
  }
  Ok(())
}
