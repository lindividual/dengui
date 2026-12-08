///|
/// Display list: what the shell must draw, in paint order.
/// The shell is a dumb executor — it never hit-tests, never measures
/// layout, never decides anything. Everything semantic stays in MoonBit.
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
  /// Filled vector shape: SVG path data scaled uniformly from a square
  /// `viewport` × `viewport` authoring space into the target rect.
  ShapeCmd(
    x~ : Double,
    y~ : Double,
    w~ : Double,
    h~ : Double,
    path~ : String,
    viewport~ : Double,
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
fn min_double(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn rect_intersects_clip(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  clip : (Double, Double, Double, Double)?,
) -> Bool {
  match clip {
    Some((cx, cy, cw, ch)) =>
      x < cx + cw && x + w > cx && y < cy + ch && y + h > cy
    None => true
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
fn[Msg] emit_box(
  b : Box[Msg],
  commands : Array[DrawCmd],
  set_input : (InputOverlay?) -> Unit,
  clip : (Double, Double, Double, Double)?,
) -> Unit {
  let visible = rect_intersects_clip(b.x, b.y, b.w, b.h, clip)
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
      let padding = match prop_double_opt(b.node.props, "padding") {
        Some(p) => p
        None => 0.0
      }
      if visible {
        commands.push(
          TextCmd(
            x=b.x + padding,
            y=b.y + padding,
            text=b.node.text,
            size~,
            bold~,
            color~,
            max_w=b.w - 2.0 * padding,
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
      let viewport = {
        let mut v = 24.0
        for p in b.node.props {
          if p is ShapeViewport(n) {
            v = n
          }
        }
        v
      }
      if visible {
        commands.push(
          ShapeCmd(
            x=b.x,
            y=b.y,
            w=b.w,
            h=b.h,
            path=b.node.text,
            viewport~,
            color~,
          ),
        )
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
      // scrollbar thumb, only when content overflows. Position and size
      // are proportional: thumb_len/track_len = viewport/content.
      if b.content_h > b.h && b.content_h > 0.0 {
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
