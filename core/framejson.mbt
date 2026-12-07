///|
/// JSON serialization of frames: the wire format between the MoonBit
/// runtime and every canvas shell (web, macOS, iOS, Android). The
/// format is the documentation of what a shell must implement —
/// debuggable by construction, since shell and framework can be
/// inspected independently.

///|
fn cmd_json(cmd : DrawCmd) -> @json.Json {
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
  }
}

///|
/// Serialize a frame. `seq` is the frame sequence number used by the
/// repaint probe; shells that do not probe pass 0.
pub fn frame_json(frame : Frame, seq~ : Int64 = 0L) -> String {
  let input_json : @json.Json = match frame.input {
    Some(o) =>
      {
        "x": o.x,
        "y": o.y,
        "w": o.w,
        "h": o.h,
        "value": o.value,
        "placeholder": o.placeholder,
        "focused": o.focused,
      }
    None => @json.Json::null()
  }
  @json.Json::object({
    "seq": seq.to_double(),
    "commands": @json.Json::array(frame.commands.map(cmd_json)),
    "input": input_json,
  }).stringify()
}
