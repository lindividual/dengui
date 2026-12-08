///|
/// Display list: what the shell must draw, in paint order.
/// The shell is a dumb executor — it never hit-tests, never measures
/// layout, never decides anything. Everything semantic stays in MoonBit.
#derive(Eq)
pub(all) enum DrawCmd {
  Rect(
    x~ : Double,
    y~ : Double,
    w~ : Double,
    h~ : Double,
    color~ : UInt32,
    radius~ : Double,
  )
  TextCmd(
    x~ : Double,
    y~ : Double,
    text~ : String,
    size~ : Double,
    bold~ : Bool,
    color~ : UInt32,
    max_w~ : Double,
  )
  ClipPush(x~ : Double, y~ : Double, w~ : Double, h~ : Double)
  ClipPop
  /// Filled vector shape: SVG path data aspect-fit and centered from a
  /// square `viewport` × `viewport` authoring space into the target rect.
  /// This square form remains the compatibility command for existing raster
  /// payloads.
  ShapeCmd(
    x~ : Double,
    y~ : Double,
    w~ : Double,
    h~ : Double,
    path~ : String,
    viewport~ : Double,
    color~ : UInt32,
  )
  /// Filled vector shape authored in an explicit rectangular viewport. The
  /// viewport aspect-fits uniformly into the target rect and centers on the
  /// unused axis; it never stretches the path non-uniformly.
  ShapeRectCmd(
    x~ : Double,
    y~ : Double,
    w~ : Double,
    h~ : Double,
    path~ : String,
    viewport_width~ : Double,
    viewport_height~ : Double,
    color~ : UInt32,
  )
}

///|
/// Where the shell should place the native text-input overlay.
/// Overlay input is how the framework gets IME, selection and keybindings
/// for free from the platform — editing canvas text is deferred.
pub(all) struct InputOverlay {
  x : Double
  y : Double
  w : Double
  h : Double
  value : String
  placeholder : String
  focused : Bool
}

///|
pub(all) struct Frame {
  commands : Array[DrawCmd]
  input : InputOverlay?
}

///|
/// Portable raster payload attached to a semantic raster leaf. Commands use
/// the same display-list vocabulary as the legacy full-canvas renderer, but
/// their coordinates are relative to this leaf's authoring viewport rather
/// than to a window.
pub(all) struct RasterSpec {
  viewport_width : Double
  viewport_height : Double
  commands : Array[DrawCmd]
}

///|
fn draw_commands_equal(a : Array[DrawCmd], b : Array[DrawCmd]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i in 0..<a.length() {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
fn raster_spec_equal(a : RasterSpec, b : RasterSpec) -> Bool {
  a.viewport_width == b.viewport_width &&
  a.viewport_height == b.viewport_height &&
  draw_commands_equal(a.commands, b.commands)
}

///|
fn raster_option_equal(a : RasterSpec?, b : RasterSpec?) -> Bool {
  match (a, b) {
    (None, None) => true
    (Some(x), Some(y)) => raster_spec_equal(x, y)
    _ => false
  }
}

///|
fn prop_color(props : Array[Prop], which : String) -> UInt32? {
  for p in props {
    match (which, p) {
      ("color", Color(c)) => return Some(c)
      ("background", Background(c)) => return Some(c)
      _ => ()
    }
  }
  None
}

///|
fn prop_double_opt(props : Array[Prop], which : String) -> Double? {
  for p in props {
    match (which, p) {
      ("corner-radius", CornerRadius(n)) => return Some(n)
      ("padding", Padding(n)) => return Some(n)
      ("font-size", FontSize(n)) => return Some(n)
      _ => ()
    }
  }
  None
}

///|
/// Resolve one order-independent padding edge. Uniform padding is the base;
/// the edge-specific prop wins no matter where either appears in the array.
fn padding_edge(props : Array[Prop], edge : String) -> Double {
  let mut uniform : Double? = None
  let mut specific : Double? = None
  for p in props {
    match (edge, p) {
      (_, Padding(n)) => uniform = Some(n)
      ("top", PaddingTop(n)) => specific = Some(n)
      ("leading", PaddingLeading(n)) => specific = Some(n)
      ("bottom", PaddingBottom(n)) => specific = Some(n)
      ("trailing", PaddingTrailing(n)) => specific = Some(n)
      _ => ()
    }
  }
  specific.unwrap_or(uniform.unwrap_or(0.0))
}

///|
fn prop_string(props : Array[Prop], which : String) -> String? {
  for p in props {
    if (which, p) is ("placeholder", Placeholder(s)) {
      return Some(s)
    }
  }
  None
}

///|
fn max_double(a : Double, b : Double) -> Double {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn scaled_raster_cmd(
  cmd : DrawCmd,
  origin_x : Double,
  origin_y : Double,
  factor : Double,
) -> DrawCmd {
  match cmd {
    Rect(x~, y~, w~, h~, color~, radius~) =>
      Rect(
        x=origin_x + x * factor,
        y=origin_y + y * factor,
        w=w * factor,
        h=h * factor,
        color~,
        radius=radius * factor,
      )
    TextCmd(x~, y~, text~, size~, bold~, color~, max_w~) =>
      TextCmd(
        x=origin_x + x * factor,
        y=origin_y + y * factor,
        text~,
        size=size * factor,
        bold~,
        color~,
        max_w=max_w * factor,
      )
    ClipPush(x~, y~, w~, h~) =>
      ClipPush(
        x=origin_x + x * factor,
        y=origin_y + y * factor,
        w=w * factor,
        h=h * factor,
      )
    ClipPop => ClipPop
    ShapeCmd(x~, y~, w~, h~, path~, viewport~, color~) =>
      ShapeCmd(
        x=origin_x + x * factor,
        y=origin_y + y * factor,
        w=w * factor,
        h=h * factor,
        path~,
        viewport~,
        color~,
      )
    ShapeRectCmd(x~, y~, w~, h~, path~, viewport_width~, viewport_height~, color~) =>
      ShapeRectCmd(
        x=origin_x + x * factor,
        y=origin_y + y * factor,
        w=w * factor,
        h=h * factor,
        path~,
        viewport_width~,
        viewport_height~,
        color~,
      )
  }
}

///|
fn min_double(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn intersect_clip(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  clip : (Double, Double, Double, Double)?,
) -> (Double, Double, Double, Double) {
  match clip {
    Some((cx, cy, cw, ch)) => {
      let nx = max_double(x, cx)
      let ny = max_double(y, cy)
      let right = min_double(x + w, cx + cw)
      let bottom = min_double(y + h, cy + ch)
      (nx, ny, max_double(0.0, right - nx), max_double(0.0, bottom - ny))
    }
    None => (x, y, w, h)
  }
}

///|
fn clip_is_empty(clip : (Double, Double, Double, Double)) -> Bool {
  let (_, _, w, h) = clip
  w <= 0.0 || h <= 0.0
}

///|
/// Emit a raster leaf into the legacy whole-canvas display list. This is
/// intentionally the same semantic payload semantic hosts consume: canvas is
/// now a renderer of raster leaves, not a second application model.
fn emit_raster_spec(
  b_x : Double,
  b_y : Double,
  b_w : Double,
  b_h : Double,
  spec : RasterSpec,
  commands : Array[DrawCmd],
) -> Unit {
  if spec.viewport_width <= 0.0 || spec.viewport_height <= 0.0 {
    return
  }
  let factor_x = b_w / spec.viewport_width
  let factor_y = b_h / spec.viewport_height
  let factor = if factor_x < factor_y { factor_x } else { factor_y }
  let painted_w = spec.viewport_width * factor
  let painted_h = spec.viewport_height * factor
  let origin_x = b_x + (b_w - painted_w) / 2.0
  let origin_y = b_y + (b_h - painted_h) / 2.0
  commands.push(ClipPush(x=b_x, y=b_y, w=b_w, h=b_h))
  for cmd in spec.commands {
    commands.push(scaled_raster_cmd(cmd, origin_x, origin_y, factor))
  }
  commands.push(ClipPop)
}

///|
/// Walk a laid-out box tree and emit the frame.
pub fn[Msg] render_frame(boxes : Array[Box[Msg]]) -> Frame {
  let commands : Array[DrawCmd] = []
  let mut input : InputOverlay? = None
  for b in boxes {
    emit_box(b, commands, fn(o) { input = o }, None)
  }
  { commands, input, }
}

///|
/// Resolve the vector authoring viewport order-independently. A valid
/// rectangular size is the more specific prop and wins over the square
/// compatibility viewport no matter where either appears in the prop array.
fn shape_viewport(props : Array[Prop]) -> (Double, Double, Bool) {
  let mut square = 24.0
  let mut rect_w = 0.0
  let mut rect_h = 0.0
  let mut has_rect = false
  for p in props {
    match p {
      ShapeViewport(n) => square = n
      ShapeViewportSize(w, h) => {
        rect_w = w
        rect_h = h
        has_rect = true
      }
      _ => ()
    }
  }
  if has_rect &&
    rect_w.is_finite() &&
    rect_w > 0.0 &&
    rect_h.is_finite() &&
    rect_h > 0.0 {
    (rect_w, rect_h, true)
  } else {
    (square, square, false)
  }
}

///|
fn[Msg] emit_box(
  b : Box[Msg],
  commands : Array[DrawCmd],
  set_input : (InputOverlay?) -> Unit,
  clip : (Double, Double, Double, Double)?,
) -> Unit {
  let visible = match clip {
    Some((cx, cy, cw, ch)) =>
      b.x < cx + cw && b.x + b.w > cx && b.y < cy + ch && b.y + b.h > cy
    None => true
  }
  // background first
  if visible {
    match prop_color(b.node.props, "background") {
      Some(c) => {
        let radius = match prop_double_opt(b.node.props, "corner-radius") {
          Some(r) => r
          None => 0.0
        }
        commands.push(Rect(x=b.x, y=b.y, w=b.w, h=b.h, color=c, radius~))
      }
      None => ()
    }
  }
  match b.node.kind {
    Text => {
      let size = match prop_double_opt(b.node.props, "font-size") {
        Some(s) => s
        None => 15.0
      }
      let color = match prop_color(b.node.props, "color") {
        Some(c) => c
        None => rgb(0, 0, 0)
      }
      let bold = {
        let mut found = false
        for p in b.node.props {
          if p is Bold(v) {
            found = v
          }
        }
        found
      }
      let pad_top = padding_edge(b.node.props, "top")
      let pad_leading = padding_edge(b.node.props, "leading")
      let pad_trailing = padding_edge(b.node.props, "trailing")
      if visible {
        commands.push(
          TextCmd(
            x=b.x + pad_leading,
            y=b.y + pad_top,
            text=b.node.text,
            size~,
            bold~,
            color~,
            max_w=b.w - pad_leading - pad_trailing,
          ),
        )
      }
    }
    Button =>
      if visible {
        // buttons get a chrome rect even without explicit background
        if prop_color(b.node.props, "background") is None {
          commands.push(
            Rect(
              x=b.x,
              y=b.y,
              w=b.w,
              h=b.h,
              color=rgb(10, 132, 255),
              radius=8.0,
            ),
          )
        }
        let size = 14.0
        commands.push(
          TextCmd(
            x=b.x + 12.0,
            y=b.y + 8.0,
            text=b.node.text,
            size~,
            bold=false,
            color=rgb(255, 255, 255),
            max_w=b.w,
          ),
        )
      }
    Shape => {
      let color = match prop_color(b.node.props, "color") {
        Some(c) => c
        None => rgb(0, 0, 0)
      }
      let (viewport_width, viewport_height, rectangular) = shape_viewport(
        b.node.props,
      )
      if visible {
        if rectangular {
          commands.push(
            ShapeRectCmd(
              x=b.x,
              y=b.y,
              w=b.w,
              h=b.h,
              path=b.node.text,
              viewport_width~,
              viewport_height~,
              color~,
            ),
          )
        } else {
          commands.push(
            ShapeCmd(
              x=b.x,
              y=b.y,
              w=b.w,
              h=b.h,
              path=b.node.text,
              viewport=viewport_width,
              color~,
            ),
          )
        }
      }
    }
    Raster =>
      if visible {
        match b.node.raster {
          Some(spec) => emit_raster_spec(b.x, b.y, b.w, b.h, spec, commands)
          None => ()
        }
      }
    TextInput =>
      if visible {
        set_input(
          Some({
            x: b.x,
            y: b.y,
            w: b.w,
            h: b.h,
            value: b.node.text,
            placeholder: match prop_string(b.node.props, "placeholder") {
              Some(s) => s
              None => ""
            },
            focused: {
              let mut f = false
              for p in b.node.props {
                if p is Focused(v) {
                  f = v
                }
              }
              f
            },
          }),
        )
      }
    Scroll => {
      // A scrollport clips every descendant, so if it does not intersect the
      // outer clip nothing inside can be visible even if a container child
      // overflows its own bounds.
      if !visible {
        return
      }
      let child_clip = intersect_clip(b.x, b.y, b.w, b.h, clip)
      commands.push(ClipPush(x=b.x, y=b.y, w=b.w, h=b.h))
      if !clip_is_empty(child_clip) {
        for child in b.children {
          emit_box(child, commands, set_input, Some(child_clip))
        }
      }
      commands.push(ClipPop)
      // scrollbar thumb, only when content overflows on the scroll axis.
      // Position and size are proportional: thumb_len/track_len =
      // viewport/content.
      if scroll_axis_value(b.node.props) is Horizontal {
        if b.content_w > b.w && b.content_w > 0.0 {
          let track_w = b.w - 8.0
          let thumb_w = {
            let w = track_w * b.w / b.content_w
            if w < 24.0 {
              24.0
            } else {
              w
            }
          }
          let max_offset = b.content_w - b.w
          let frac = if max_offset > 0.0 {
            b.scrolled_by / max_offset
          } else {
            0.0
          }
          let thumb_x = b.x + 4.0 + frac * (track_w - thumb_w)
          commands.push(
            Rect(
              x=thumb_x,
              y=b.y + b.h - 5.0,
              w=thumb_w,
              h=3.0,
              color=0x66000000U,
              radius=1.5,
            ),
          )
        }
      } else if b.content_h > b.h && b.content_h > 0.0 {
        let track_h = b.h - 8.0
        let thumb_h = {
          let h = track_h * b.h / b.content_h
          if h < 24.0 {
            24.0
          } else {
            h
          }
        }
        let max_offset = b.content_h - b.h
        let frac = if max_offset > 0.0 {
          b.scrolled_by / max_offset
        } else {
          0.0
        }
        let thumb_y = b.y + 4.0 + frac * (track_h - thumb_h)
        commands.push(
          Rect(
            x=b.x + b.w - 5.0,
            y=thumb_y,
            w=3.0,
            h=thumb_h,
            color=0x66000000U,
            radius=1.5,
          ),
        )
      }
      return
    }
    _ => ()
  }
  for child in b.children {
    emit_box(child, commands, set_input, clip)
  }
}
