///|
/// JSON serialization of frames: the wire format between the MoonBit
/// runtime and every canvas shell (web, macOS, iOS, Android). The
/// format is the documentation of what a shell must implement —
/// debuggable by construction, since shell and framework can be
/// inspected independently.
///
/// Frames are serialized every commit, so this encoder streams bytes
/// directly instead of allocating a Json object tree first. Output is
/// byte-identical to the tree encoding (pinned by wirejson tests).

///|
fn draw_cmd_json(cmd : DrawCmd) -> Json {
  match cmd {
    Rect(x~, y~, w~, h~, color~, radius~) =>
      {
        "cmd": "rect",
        "x": x,
        "y": y,
        "w": w,
        "h": h,
        "color": color.reinterpret_as_int(),
        "radius": radius,
      }
    TextCmd(x~, y~, text~, size~, bold~, color~, max_w~) =>
      {
        "cmd": "text",
        "x": x,
        "y": y,
        "text": text,
        "size": size,
        "bold": bold,
        "color": color.reinterpret_as_int(),
        "maxW": max_w,
      }
    ClipPush(x~, y~, w~, h~) =>
      { "cmd": "clipPush", "x": x, "y": y, "w": w, "h": h }
    ClipPop => { "cmd": "clipPop" }
    ShapeCmd(x~, y~, w~, h~, path~, viewport~, color~) =>
      {
        "cmd": "shape",
        "x": x,
        "y": y,
        "w": w,
        "h": h,
        "path": path,
        "viewport": viewport,
        "color": color.reinterpret_as_int(),
      }
    ShapeRectCmd(x~, y~, w~, h~, path~, viewport_width~, viewport_height~, color~) =>
      {
        "cmd": "shape",
        "x": x,
        "y": y,
        "w": w,
        "h": h,
        "path": path,
        "viewport": viewport_width,
        "viewport_width": viewport_width,
        "viewport_height": viewport_height,
        "color": color.reinterpret_as_int(),
      }
  }
}

///|
fn write_cmd(out : WireWriter, cmd : DrawCmd) -> Unit {
  match cmd {
    Rect(x~, y~, w~, h~, color~, radius~) => {
      out.raw("{\"cmd\":\"rect\",\"x\":")
      out.double(x)
      out.raw(",\"y\":")
      out.double(y)
      out.raw(",\"w\":")
      out.double(w)
      out.raw(",\"h\":")
      out.double(h)
      out.raw(",\"color\":")
      out.int(color.reinterpret_as_int())
      out.raw(",\"radius\":")
      out.double(radius)
      out.chr('}')
    }
    TextCmd(x~, y~, text~, size~, bold~, color~, max_w~) => {
      out.raw("{\"cmd\":\"text\",\"x\":")
      out.double(x)
      out.raw(",\"y\":")
      out.double(y)
      out.raw(",\"text\":")
      out.json_string(text)
      out.raw(",\"size\":")
      out.double(size)
      out.raw(",\"bold\":")
      out.boolean(bold)
      out.raw(",\"color\":")
      out.int(color.reinterpret_as_int())
      out.raw(",\"maxW\":")
      out.double(max_w)
      out.chr('}')
    }
    ClipPush(x~, y~, w~, h~) => {
      out.raw("{\"cmd\":\"clipPush\",\"x\":")
      out.double(x)
      out.raw(",\"y\":")
      out.double(y)
      out.raw(",\"w\":")
      out.double(w)
      out.raw(",\"h\":")
      out.double(h)
      out.chr('}')
    }
    ClipPop => out.raw("{\"cmd\":\"clipPop\"}")
    ShapeCmd(x~, y~, w~, h~, path~, viewport~, color~) => {
      out.raw("{\"cmd\":\"shape\",\"x\":")
      out.double(x)
      out.raw(",\"y\":")
      out.double(y)
      out.raw(",\"w\":")
      out.double(w)
      out.raw(",\"h\":")
      out.double(h)
      out.raw(",\"path\":")
      out.json_string(path)
      out.raw(",\"viewport\":")
      out.double(viewport)
      out.raw(",\"color\":")
      out.int(color.reinterpret_as_int())
      out.chr('}')
    }
    ShapeRectCmd(x~, y~, w~, h~, path~, viewport_width~, viewport_height~, color~) => {
      out.raw("{\"cmd\":\"shape\",\"x\":")
      out.double(x)
      out.raw(",\"y\":")
      out.double(y)
      out.raw(",\"w\":")
      out.double(w)
      out.raw(",\"h\":")
      out.double(h)
      out.raw(",\"path\":")
      out.json_string(path)
      out.raw(",\"viewport\":")
      out.double(viewport_width)
      out.raw(",\"viewport_width\":")
      out.double(viewport_width)
      out.raw(",\"viewport_height\":")
      out.double(viewport_height)
      out.raw(",\"color\":")
      out.int(color.reinterpret_as_int())
      out.chr('}')
    }
  }
}

///|
/// Serialize a frame. `seq` is the frame sequence number used by the
/// repaint probe; shells that do not probe pass 0.
pub fn frame_json(frame : Frame, seq~ : Int64 = 0L) -> String {
  let out = WireWriter::new()
  out.raw("{\"seq\":")
  out.double(seq.to_double())
  out.raw(",\"commands\":[")
  for i, cmd in frame.commands {
    if i > 0 {
      out.chr(',')
    }
    write_cmd(out, cmd)
  }
  out.raw("],\"input\":")
  match frame.input {
    Some(o) => {
      out.raw("{\"x\":")
      out.double(o.x)
      out.raw(",\"y\":")
      out.double(o.y)
      out.raw(",\"w\":")
      out.double(o.w)
      out.raw(",\"h\":")
      out.double(o.h)
      out.raw(",\"value\":")
      out.json_string(o.value)
      out.raw(",\"placeholder\":")
      out.json_string(o.placeholder)
      out.raw(",\"focused\":")
      out.boolean(o.focused)
      out.chr('}')
    }
    None => out.raw("null")
  }
  out.chr('}')
  out.finish()
}
