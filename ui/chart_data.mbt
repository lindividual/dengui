///|
/// Interpolation between consecutive, defined samples.
#derive(Eq, Debug)
pub(all) enum UiChartCurve {
  Linear
  Stepped
  Monotone
}

///|
#derive(Eq, Debug)
pub(all) enum UiChartLegend {
  Hidden
  Top
  Bottom
}

///|
/// A field projection for `chart`. The projection is never called on gaps.
pub struct Series[T] {
  priv name : String
  priv value : (T) -> Double
  priv defined : (T) -> Bool
  priv kind : UiChartKind
  priv color : UiPaint?
  priv curve : UiChartCurve
  priv stack : String?
  priv dashed : Bool
  priv right_axis : Bool
  priv markers : Bool
}

///|
/// Give related bars or areas the same stack name. Separate bar stacks
/// occupy adjacent slots. Omit `defined` for a complete series.
pub fn[T] Series::Series(
  value : (T) -> Double,
  name~ : String,
  kind~ : UiChartKind = Line,
  color? : UiPaint,
  defined~ : (T) -> Bool = _ => true,
  curve~ : UiChartCurve = Linear,
  stack? : String,
  dashed~ : Bool = false,
  markers~ : Bool = false,
  right_axis~ : Bool = false,
) -> Series[T] {
  {
    name,
    value,
    defined,
    kind,
    color,
    curve,
    stack,
    dashed,
    markers,
    right_axis,
  }
}

///|
// Only projected data and evaluated labels cross the bridge. The host
// needs no knowledge of field accessors, scales, interpolation or stacks.
#derive(Eq, Debug, ToJson, FromJson)
priv struct ChartField {
  name : String
  kind : String
  color : UiPaint
  right_axis : Bool
  values : Array[Json]
}

///|
#derive(Eq, Debug, ToJson, FromJson)
priv struct ChartLabel {
  x : Int32
  y : Int32
  text : String
  end_align : Bool
}

///|
#derive(Eq, Debug, ToJson, FromJson)
priv struct ChartTip {
  x : Int32
  text : String
}

///|
#derive(Eq, Debug, ToJson, FromJson)
priv struct ChartInfo {
  x : Array[Double]
  series : Array[ChartField]
  legend : String
  labels : Array[ChartLabel]
  dashed : Array[Int32]
  tips : Array[ChartTip]
}

///|
fn ChartInfo::valid(self : ChartInfo, shapes : Array[UiShape]) -> Bool {
  let n = self.x.length()
  guard n >= 1 &&
    n <= 256 &&
    self.series.length() >= 1 &&
    self.series.length() <= 8 &&
    self.labels.length() <= 512 &&
    self.dashed.length() <= shapes.length() &&
    (self.tips.is_empty() || self.tips.length() == n) &&
    self.legend is ("hidden" | "top" | "bottom") else {
    return false
  }
  for i, x in self.x {
    guard x.is_finite() && (i == 0 || self.x[i - 1] < x) else { return false }
  }
  for field in self.series {
    guard field.name.length() <= 128 &&
      field.values.length() == n &&
      field.kind is ("line" | "bars" | "area" | "scatter") &&
      field.color.valid() else {
      return false
    }
    for value in field.values {
      guard value is Null || (value is Number(v, ..) && v.is_finite()) else {
        return false
      }
    }
  }
  for label in self.labels {
    guard label.x >= 0 &&
      label.x <= 1000 &&
      label.y >= 0 &&
      label.y <= 1000 &&
      label.text.length() <= 128 else {
      return false
    }
  }
  for tip in self.tips {
    guard tip.x >= 0 && tip.x <= 1000 && tip.text.length() <= 2048 else {
      return false
    }
  }
  for i in self.dashed {
    guard i >= 0 && i < shapes.length() && shapes[i].kind == "stroke" else {
      return false
    }
  }
  true
}

///|
fn chart_color(index : Int32, style : UiStyle) -> UiPaint {
  match index {
    0 => paint(style.light.accent, dark=style.dark.accent)
    1 => paint(0x5750b2, dark=0xbab4ff)
    2 => paint(0xb7491e, dark=0xffac82)
    3 => paint(0x1466ac, dark=0x88c7ff)
    4 => paint(0xa02b63, dark=0xff97c0)
    5 => paint(0x886300, dark=0xf8cf61)
    6 => paint(0x007482, dark=0x70d8e5)
    _ => paint(0x70645c, dark=0xd3c5ba)
  }
}

///|
fn chart_number(n : Double) -> String {
  if n == 0.0 {
    return "0"
  }
  // Hide binary rounding noise in generated ticks without changing raw data.
  let rounded = (n * 1000000.0).round() / 1000000.0
  if rounded != 0.0 &&
    rounded.is_finite() &&
    (n - rounded).abs() <= n.abs() * 1.0e-14 {
    rounded.to_string()
  } else {
    n.to_string()
  }
}
