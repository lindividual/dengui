///|
/// Lines and scatter plots use the sample range. Bars and areas include zero.
#derive(Eq, Debug)
pub(all) enum UiChartKind {
  Line
  Area
  Bars
  Scatter
}

///|
/// Plot numeric samples directly, or supply field projections for records.
/// The X coordinates must be finite and strictly increasing. Use `range`
/// for an integer scale or `y_range` for fractional bounds, including zero
/// for filled charts. Formatting functions run in MoonBit on the data scale.
/// With `series`, each field controls its own kind. `on_select` builds one
/// action per row and enables column tips. Hosts pick the nearest X value.
/// `layers` replaces the default grid, axes and series paint order.
/// Enable `zoom` for horizontal zoom and pan, plus `zoom_y` for both axes.
/// The host keeps the viewport local and clamps it to the original bounds.
///
/// `@ui.chart("visits", Literal("Visits"), Literal("Peak 42"), [15,42,23], kind=Area)`
pub fn[T : ToJson] chart(
  id : String,
  title : UiText,
  summary : UiText,
  values : Array[T],
  kind~ : UiChartKind = Line,
  height~ : Int32 = 144,
  range? : (Int32, Int32),
  style~ : UiStyle = UiStyle::default(),
  color? : UiPaint,
  x? : (T) -> Double,
  series? : Array[Series[T]],
  x_range? : (Double, Double),
  y_range? : (Double, Double),
  right_range? : (Double, Double),
  layers? : Array[UiChartLayer],
  zoom~ : Bool = false,
  pan~ : Bool = true,
  zoom_y~ : Bool = false,
  max_zoom~ : Double = 8.0,
  axes~ : Bool = false,
  intervals~ : Int32 = 4,
  grid~ : Bool = true,
  legend~ : UiChartLegend = Hidden,
  tooltip~ : Bool = false,
  on_select? : (T) -> UiAction,
  labels~ : Bool = false,
  x_format~ : (Double) -> String = chart_number,
  y_format~ : (Double) -> String = chart_number,
  right_format~ : (Double) -> String = chart_number,
) -> Result[UiItem, String] {
  guard intervals >= 1 && intervals <= 12 else {
    return Err("expected 1 to 12 chart intervals")
  }
  let n = values.length()
  guard n >= 1 && n <= 256 else { return Err("expected 1 to 256 chart values") }
  let xs = Array::makei(n, i => {
    match x {
      Some(get) => get(values[i])
      None => i.to_double()
    }
  })
  for i, v in xs {
    guard v.is_finite() && (i == 0 || xs[i - 1] < v) else {
      return Err("chart x values must be finite and strictly increasing")
    }
  }
  let (left, right) = x_range.unwrap_or((xs[0], xs[n - 1]))
  guard (right - left).is_finite() &&
    left <= xs[0] &&
    right >= xs[n - 1] &&
    (x_range is None || left < right) else {
    return Err("invalid chart x range")
  }
  let bounds = match (range, y_range) {
    (Some(_), Some(_)) => return Err("specify only one chart y range")
    (Some((a, b)), None) => Some((a.to_double(), b.to_double()))
    (None, other) => other
  }
  let (projected, bars, data) = match
    chart_layers(values, kind, color, series, style) {
    Ok(projected) => projected
    Err(message) => return Err(message)
  }
  let fields = projected.map(layer => layer.field)
  guard chart_bounds(projected, false, bounds) is Some((a, b)) else {
    return Err(
      "expected primary samples within the chart range including the fill baseline",
    )
  }
  let dual = fields.iter().any(f => f.right_axis)
  let secondary = chart_bounds(projected, true, right_range)
  guard (dual && secondary is Some(_)) || (!dual && right_range is None) else {
    return Err(
      "expected right axis samples within the right range including the fill baseline",
    )
  }
  let shapes : Array[UiShape] = []
  let info : ChartInfo = {
    x: xs,
    series: fields,
    labels: [],
    dashed: [],
    tips: [],
    legend: match legend {
      Hidden => "hidden"
      Top => "top"
      Bottom => "bottom"
    },
  }
  let order : Array[UiChartLayer] = match layers {
    Some(order) => {
      guard !order.is_empty() && order.length() <= 64 else {
        return Err("expected 1 to 64 chart layers")
      }
      order
    }
    None => {
      let defaults : Array[UiChartLayer] = []
      if grid {
        defaults.push(Grid)
      }
      if axes {
        defaults.push(Axes)
      }
      defaults.push(AllSeries)
      defaults
    }
  }
  let show_axes = order.iter().any(v => v is Axes)
  let plot = ChartPlot::new(
    shapes, info, left, right, a, b, bars, show_axes, labels,
  )
  if bars > 0 && plot.slot_width < 1.0 {
    return Err("chart bars are too close for the plot resolution")
  }
  let other = match secondary {
    Some((low, high)) => { ..plot, low, high, }
    None => plot
  }
  let viewport : ChartViewport = {
    left: plot.left,
    right: plot.right,
    top: if labels {
      plot.top - 68
    } else {
      plot.top
    },
    bottom: plot.bottom,
    pan,
    vertical: zoom_y,
    limit: max_zoom,
    shapes: [],
    labels: [],
  }
  if plot.compose(
      other, projected, order, style, intervals, x_format, y_format, right_format,
      viewport,
    )
    is Err(message) {
    return Err(message)
  }
  // An all-zero bar series still needs a baseline if the grid is off.
  if shapes.is_empty() {
    viewport.shapes.push(2)
    let y = plot.y(0.0)
    shapes.push(
      stroke(
        [(plot.left, y), (plot.right, y)],
        paint(style.light.muted, dark=style.dark.muted, opacity=45),
        width=1,
      ),
    )
  }
  let actions = match on_select {
    None => []
    Some(select) => values.map(select)
  }
  if tooltip || !actions.is_empty() {
    for i, value in xs {
      let parts = [x_format(value)]
      for field in fields {
        if field.values[i] is Number(v, ..) {
          let text = if field.right_axis {
            right_format(v)
          } else {
            y_format(v)
          }
          parts.push(
            if field.name == "" {
              text
            } else {
              field.name + " " + text
            },
          )
        }
      }
      info.tips.push({
        x: plot.xs[i].floor().to_int(),
        text: parts.join(" · "),
      })
    }
  }
  // Keep compact integer charts wire-compatible, including their agent values.
  let metadata = if data is Some(_) &&
    x is None &&
    !show_axes &&
    !zoom &&
    layers is None &&
    !labels &&
    info.tips.is_empty() &&
    legend == Hidden {
    None
  } else {
    Some(info)
  }
  checked_graphic(
    id,
    title,
    summary,
    shapes,
    height,
    data,
    chart?=metadata,
    viewport?=if zoom { Some(viewport) } else { None },
    actions~,
  )
}

///|
// Project each field once. Keep callbacks and application records out of the
// retained screen, and preserve the compact integer payload for simple charts.
fn[T : ToJson] chart_layers(
  values : Array[T],
  kind : UiChartKind,
  color : UiPaint?,
  series : Array[Series[T]]?,
  style : UiStyle,
) -> Result[(Array[ChartLayer], Int32, Array[Int32]?), String] {
  let n = values.length()
  let layers : Array[ChartLayer] = []
  let integers : Array[Int32] = []
  let specs = match series {
    Some(s) => {
      guard s.length() >= 1 && s.length() <= 8 else {
        return Err("expected 1 to 8 chart series")
      }
      s
    }
    None =>
      [
        Series(
          row => {
            match Json(row) {
              Number(v, ..) => v
              _ => @double.not_a_number
            }
          },
          name="",
          kind~,
          color?,
        ),
      ]
  }
  let mut bars = 0
  // Each stack keeps independent cumulative baselines above and below zero.
  let stacks : Map[String, ChartStack] = Map([])
  for index, spec in specs {
    let filled = spec.kind is (Bars | Area)
    guard (
        spec.kind is (Line | Area) ||
        (spec.curve == Linear && !spec.dashed && !spec.markers)
      ) &&
      (series is None || spec.name.trim() != "") else {
      return Err("invalid chart series options")
    }
    let mut slot = bars
    let stack = match spec.stack {
      Some(key) => {
        guard filled && key.trim() != "" else {
          return Err("stack only named bars or areas")
        }
        match stacks.get(key) {
          Some(group) => {
            guard group.kind == spec.kind &&
              group.curve == spec.curve &&
              group.right_axis == spec.right_axis else {
              return Err("stack members must use the same kind, curve and axis")
            }
            slot = group.slot
            Some(group)
          }
          None => {
            let group : ChartStack = {
              kind: spec.kind,
              curve: spec.curve,
              slot,
              right_axis: spec.right_axis,
              positive: Array::make(n, 0.0),
              negative: Array::make(n, 0.0),
            }
            stacks[key] = group
            Some(group)
          }
        }
      }
      None => None
    }
    if spec.kind == Bars && slot == bars {
      bars += 1
    }
    let ys : Array[Json] = []
    let samples : Array[(Double, Double)?] = []
    for i, row in values {
      if !(spec.defined)(row) {
        ys.push(Json::null())
        samples.push(None)
        continue
      }
      let v = (spec.value)(row)
      guard v.is_finite() else {
        return Err("expected finite numeric chart values or explicit series")
      }
      if series is None &&
        v >= -2147483648.0 &&
        v <= 2147483647.0 &&
        v.to_int().to_double() == v {
        integers.push(v.to_int())
      }
      let base = match stack {
        None => 0.0
        Some(group) => {
          let totals = if v < 0.0 { group.negative } else { group.positive }
          let prev = totals[i]
          totals[i] += v
          prev
        }
      }
      let top = base + v
      guard top.is_finite() else { return Err("chart stack overflow") }
      ys.push(Json(v))
      samples.push(Some((base, top)))
    }
    let fallback = if index == 0 {
      color.unwrap_or(chart_color(0, style))
    } else {
      chart_color(index, style)
    }
    let ink = spec.color.unwrap_or(fallback)
    let field : ChartField = {
      name: spec.name,
      color: ink,
      values: ys,
      right_axis: spec.right_axis,
      kind: match spec.kind {
        Line => "line"
        Area => "area"
        Bars => "bars"
        Scatter => "scatter"
      },
    }
    layers.push({
      field,
      kind: spec.kind,
      curve: spec.curve,
      slot,
      samples,
      dashed: spec.dashed,
      markers: spec.markers,
      stacked: stack is Some(_),
    })
  }
  Ok((layers, bars, if integers.length() == n { Some(integers) } else { None }))
}
