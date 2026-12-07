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
/// Walk a laid-out box tree and emit the frame.
pub fn[Msg] render_frame(
  boxes : Array[Box[Msg]],
  measure : (String, Double, Bool, Double) -> (Double, Double),
) -> Frame {
  let commands : Array[DrawCmd] = []
  let mut input : InputOverlay? = None
  for b in boxes {
    emit_box(b, commands, fn(o) { input = o }, measure)
  }
  { commands, input, }
}

///|
fn[Msg] emit_box(
  b : Box[Msg],
  commands : Array[DrawCmd],
  set_input : (InputOverlay?) -> Unit,
  measure : (String, Double, Bool, Double) -> (Double, Double),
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
      let padding = match prop_double_opt(b.node.props, "padding") {
        Some(p) => p
        None => 0.0
      }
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
    Button => {
      let explicit_bg = prop_color(b.node.props, "background")
      // buttons get a chrome rect even without explicit background
      if explicit_bg is None {
        commands.push(
          Rect(x=b.x, y=b.y, w=b.w, h=b.h, color=rgb(10, 132, 255), radius=8.0),
        )
      }
      let transparent_bg = match explicit_bg {
        Some(c) => ((c >> 24) & 0xffU) == 0U
        None => false
      }
      let size = match prop_double_opt(b.node.props, "font-size") {
        Some(s) => s
        None => 14.0
      }
      let color = match prop_color(b.node.props, "color") {
        Some(c) => c
        None =>
          if transparent_bg {
            rgb(28, 28, 30)
          } else {
            rgb(255, 255, 255)
          }
      }
      let max_text_w = if b.w > 24.0 { b.w - 24.0 } else { b.w }
      let (text_w, text_h) = measure(b.node.text, size, false, max_text_w)
      let centered_x = b.x + (b.w - text_w) / 2.0
      let text_x = if centered_x > b.x { centered_x } else { b.x }
      let text_y = b.y + (b.h - text_h) / 2.0
      commands.push(
        TextCmd(
          x=text_x,
          y=if text_y > b.y { text_y } else { b.y },
          text=b.node.text,
          size~,
          bold=false,
          color~,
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
        emit_box(child, commands, set_input, measure)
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
    emit_box(child, commands, set_input, measure)
  }
}
