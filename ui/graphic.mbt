///|
/// Two opaque sRGB swatches and an opacity percentage. Use the same paint
/// across several shapes, for example `@ui.paint(0x126451, dark=0x91e5cd)`.
#derive(Eq, Debug, FromJson, ToJson)
pub struct UiPaint {
  light : Int32
  dark : Int32
  opacity : Int32
}

///|
pub fn paint(light : Int32, dark? : Int32, opacity~ : Int32 = 100) -> UiPaint {
  {
    light: light.clamp(min=0, max=0xffffff),
    dark: dark.unwrap_or(light).clamp(min=0, max=0xffffff),
    opacity: opacity.clamp(min=0, max=100),
  }
}

///|
/// Coordinates range from 0 to 1000 on each axis, with (0, 0) at the
/// top left. Strokes and dots keep their thickness in logical units.
#derive(Eq, Debug, FromJson, ToJson)
pub struct UiShape {
  priv kind : String
  priv paint : UiPaint
  priv points : Array[(Int32, Int32)]
  priv size : Int32
  priv square : Bool?
}

///|
/// A connected line. Use at least two points.
pub fn stroke(
  points : Array[(Int32, Int32)],
  color : UiPaint,
  width~ : Int32 = 2,
) -> UiShape {
  {
    kind: "stroke",
    paint: color,
    points: points.copy(),
    size: width.clamp(min=1, max=32),
    square: None,
  }
}

///|
/// A closed polygon with nonzero winding. Use at least three points.
pub fn fill(points : Array[(Int32, Int32)], color : UiPaint) -> UiShape {
  { kind: "fill", paint: color, points: points.copy(), size: 0, square: None, }
}

///|
/// A circular marker.
pub fn dot(
  x : Int32,
  y : Int32,
  color : UiPaint,
  radius~ : Int32 = 4,
) -> UiShape {
  {
    kind: "dot",
    paint: color,
    points: [(x, y)],
    size: radius.clamp(min=1, max=32),
    square: None,
  }
}

///|
/// A fixed-size square for a second data series. The optional flag
/// preserves the same center and diameter in older dot renderers.
pub fn square_marker(
  x : Int32,
  y : Int32,
  color : UiPaint,
  radius~ : Int32 = 4,
) -> UiShape {
  { ..dot(x, y, color, radius~), square: Some(true), }
}

///|
fn UiShape::valid(self : UiShape) -> Bool {
  let count = self.points.length()
  let p = self.paint
  (self.square is None || self.kind == "dot") &&
  p.light >= 0 &&
  p.light <= 0xffffff &&
  p.dark >= 0 &&
  p.dark <= 0xffffff &&
  p.opacity >= 0 &&
  p.opacity <= 100 &&
  (match self.kind {
    "stroke" => count >= 2 && self.size >= 1 && self.size <= 32
    "fill" => count >= 3 && self.size == 0
    "dot" => count == 1 && self.size >= 1 && self.size <= 32
    _ => false
  }) &&
  self.points
  .iter()
  .all(point => {
    let (x, y) = point
    x >= 0 && x <= 1000 && y >= 0 && y <= 1000
  })
}

///|
/// A noninteractive drawing with visible, localizable alternative text.
#derive(Eq, Debug)
pub struct UiGraphic {
  id : String
  title : UiText
  summary : UiText
  height : Int32
  priv shapes : Array[UiShape]
  priv values : Array[Int32]?
}

///|
/// Draw a responsive graphic without a host callback. The canvas stretches
/// horizontally to the card's content width. Pass a logical height from
/// 48 to 480 and up to 512 shapes with a total of at most 4096 points.
/// The largest marker diameter must be smaller than the canvas height.
pub fn graphic(
  id : String,
  title : UiText,
  summary : UiText,
  shapes : Array[UiShape],
  height~ : Int32 = 144,
) -> Result[UiItem, String] {
  checked_graphic(id, title, summary, shapes, height, None)
}

///|
fn checked_graphic(
  id : String,
  title : UiText,
  summary : UiText,
  shapes : Array[UiShape],
  height : Int32,
  values : Array[Int32]?,
) -> Result[UiItem, String] {
  guard id.trim() != "" && height >= 48 && height <= 480 else {
    return Err("expected a graphic ID and a height from 48 to 480")
  }
  guard !shapes.is_empty() && shapes.length() <= 512 else {
    return Err("expected 1 to 512 graphic shapes")
  }
  let mut remaining = 4096
  for i, item in shapes {
    remaining -= item.points.length()
    guard remaining >= 0 && item.valid() else {
      return Err("invalid or oversized graphic shape \{i}")
    }
    if item.kind == "dot" && item.size * 2 >= height {
      return Err("graphic marker \{i} leaves no drawing height")
    }
  }
  if values is Some(data) && (data.is_empty() || data.length() > 256) {
    return Err("expected 1 to 256 chart values")
  }
  Ok(Graphic({ id, title, summary, shapes: shapes.copy(), height, values, }))
}

///|
// Agent reads do not need the renderer's drawing buffers.
fn UiGraphic::content(self : UiGraphic) -> Json {
  let fields : Map[String, Json] = {
    "kind": "graphic",
    "id": Json(self.id),
    "title": self.title.to_json_value(),
    "summary": self.summary.to_json_value(),
    "height": Json(self.height),
    "shape_count": Json(self.shapes.length()),
  }
  if self.values is Some(values) {
    fields["values"] = Json(values)
  }
  Json::object(fields)
}

///|
fn UiGraphic::to_json_value(self : UiGraphic) -> Json {
  {
    "id": Json(self.id),
    "title": self.title.to_json_value(),
    "summary": self.summary.to_json_value(),
    "height": Json(self.height),
    "shapes": Json(self.shapes),
    "values": match self.values {
      None => Json::null()
      Some(values) => Json(values)
    },
  }
}

///|
fn UiGraphic::read(raw : Json) -> Result[UiItem, String] {
  guard raw is { "graphic": Object(fields), .. } &&
    fields
    is {
      "id": String(id),
      "title": title,
      "summary": summary,
      "height": h,
      "shapes": Array(items),
      ..
    } &&
    items.length() <= 512 &&
    row_number(h, 48, 480) is Some(height) &&
    UiText::from_json_value(title) is Ok(title) &&
    UiText::from_json_value(summary) is Ok(summary) else {
    return Err("invalid UiItem.graphic")
  }
  let values = fields.get("values").unwrap_or(Json::null())
  guard values is Null || (values is Array(nums) && nums.length() <= 256) else {
    return Err("invalid chart values")
  }
  let mut remaining = 4096
  for item in items {
    guard item is { "points": Array(points), .. } &&
      points.length() <= remaining else {
      return Err("invalid graphic points")
    }
    remaining -= points.length()
  }
  let data : Array[Int32]? = if values is Null {
    None
  } else {
    Some(
      @json.from_json(values) catch {
        _ => return Err("invalid chart values")
      },
    )
  }
  let shapes : Array[UiShape] = @json.from_json(Json::array(items)) catch {
    _ => return Err("invalid graphic shapes")
  }
  checked_graphic(id, title, summary, shapes, height, data)
}
