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
  /// Filled vector shape: SVG path data aspect-fit and centered from a
  /// square `viewport` × `viewport` authoring space into the target rect.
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
/// Walk a laid-out box tree and emit the frame.
pub fn[Msg] render_frame(boxes : Array[Box[Msg]]) -> Frame {
  let commands : Array[DrawCmd] = []
  let mut input : InputOverlay? = None
  for b in boxes {
    emit_box(b, commands, fn(o) { input = o })
  }
  { commands, input, }
}

///|
fn[Msg] emit_box(
  b : Box[Msg],
  commands : Array[DrawCmd],
  set_input : (InputOverlay?) -> Unit,
) -> Unit {
  // background first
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
    Button => {
      // buttons get a chrome rect even without explicit background
      if prop_color(b.node.props, "background") is None {
        commands.push(
          Rect(x=b.x, y=b.y, w=b.w, h=b.h, color=rgb(10, 132, 255), radius=8.0),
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
      commands.push(
        ShapeCmd(x=b.x, y=b.y, w=b.w, h=b.h, path=b.node.text, viewport~, color~),
      )
    }
    TextInput =>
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
    Scroll => {
      commands.push(ClipPush(x=b.x, y=b.y, w=b.w, h=b.h))
      for child in b.children {
        emit_box(child, commands, set_input)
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
    emit_box(child, commands, set_input)
  }
}
