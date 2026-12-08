///|
/// The debug bridge: agent-native introspection and control.
///
/// A desktop UI framework that agents cannot drive themselves is a
/// framework agents cannot iterate on. This server mirrors the FFI
/// surface over a loopback socket: the same dispatch functions the
/// shell's real events use, plus frame queries that return structured
/// visual state (every rect/text with coordinates — far more useful
/// to an agent than a screenshot).
///
/// Security: loopback only, and only started when the host process
/// explicitly asks (the host reads DENGUI_DEBUG_PORT). Anyone who can reach
/// the socket can drive the app — it is a development instrument,
/// not a production feature.

///|
/// Newline-delimited JSON in both directions. Every request is one
/// line; every response is one line. Commands:
///   {"cmd":"input","text":"…"}   {"cmd":"submit"}
///   {"cmd":"key","key":"escape"} {"cmd":"tap","x":1,"y":2}
///   {"cmd":"wheel","x":1,"y":2,"dy":-10}
///   {"cmd":"input_focused"}      {"cmd":"frame"}    {"cmd":"ping"}
///   {"cmd":"paint"}              {"cmd":"paint_reset"}   {"cmd":"perf"}
async fn handle_debug_conn(conn : @socket.Tcp) -> Unit {
  for ;; {
    let line = match conn.read_until(b"\n") {
      Some(l) => @utf8.decode_lossy(l)
      None => return
    }
    let response = dispatch_debug(line)
    conn.write(@utf8.encode(response + "\n"))
  }
}

///|
fn json_num(obj : Map[String, Json], key : String) -> Double? {
  match obj.get(key) {
    Some(Number(n, ..)) => Some(n)
    _ => None
  }
}

///|
fn json_string(obj : Map[String, Json], key : String) -> String? {
  match obj.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
fn json_string_field(obj : Map[String, Json], key : String) -> String {
  json_string(obj, key).unwrap_or("")
}

///|
fn wait_node_matches(
  obj : Map[String, Json],
  test_id : String,
  text : String,
  state : String,
  focused_filter : Int32,
) -> Bool {
  if json_string_field(obj, "test_id") != test_id {
    return false
  }
  if text != "" && !json_string_field(obj, "text").contains(text) {
    return false
  }
  if state != "" && json_string_field(obj, "state") != state {
    return false
  }
  if focused_filter >= 0 {
    let focused = match obj.get("focused") {
      Some(True) => true
      _ => false
    }
    if focused != (focused_filter == 1) {
      return false
    }
  }
  true
}

///|
fn find_wait_node(
  json : Json,
  test_id : String,
  text : String,
  state : String,
  focused_filter : Int32,
) -> Json? {
  if json is Object(obj) {
    if wait_node_matches(obj, test_id, text, state, focused_filter) {
      return Some(json)
    }
    match obj.get("children") {
      Some(Array(children)) =>
        for child in children {
          match find_wait_node(child, test_id, text, state, focused_filter) {
            Some(found) => return Some(found)
            None => ()
          }
        }
      _ => ()
    }
  }
  None
}

///|
fn current_wait_node(
  test_id : String,
  text : String,
  state : String,
  focused_filter : Int32,
) -> Json? {
  match ui_tree_provider.val {
    Some(f) => {
      let tree = @json.parse(f("", -1)) catch { _ => return None }
      if tree is Object(obj) {
        match obj.get("tree") {
          Some(Array(roots)) => {
            for root in roots {
              match find_wait_node(root, test_id, text, state, focused_filter) {
                Some(found) => return Some(found)
                None => ()
              }
            }
            None
          }
          _ => None
        }
      } else {
        None
      }
    }
    None => None
  }
}

///|
/// One non-blocking wait_for check. Socket transports poll this command;
/// it must never park the UI or MoonBit runtime thread.
fn wait_for_once_response(obj : Map[String, Json]) -> String {
  let test_id = json_string_field(obj, "test_id")
  if test_id == "" {
    return "{\"ok\":false,\"error\":\"missing test_id\"}"
  }
  let text = json_string_field(obj, "text")
  let state = json_string_field(obj, "state")
  let focused_filter = match obj.get("focused") {
    Some(True) => 1
    Some(False) => 0
    _ => -1
  }
  match current_wait_node(test_id, text, state, focused_filter) {
    Some(node) =>
      "{\"ok\":true,\"matched\":true,\"node\":" + node.stringify() + "}"
    None => "{\"ok\":true,\"matched\":false}"
  }
}

///|
/// Native geometry ordering facts reported by semantic hosts. Tracking is
/// opt-in by host capability: canvas and headless tests do not suddenly gain
/// a requirement they cannot satisfy, while Apple semantic hosts must flush
/// SwiftUI layout for the latest output before settle can be true.
let native_geometry_tracked : Ref[Bool] = { val: false, }

///|
let native_geometry_flushed_output_seq : Ref[Int64] = { val: 0L, }

///|
let native_geometry_revision : Ref[Int64] = { val: 0L, }

///|
pub fn note_native_geometry_flush(output_seq : Int64, revision : Int64) -> Unit {
  native_geometry_tracked.val = true
  if output_seq > native_geometry_flushed_output_seq.val {
    native_geometry_flushed_output_seq.val = output_seq
  }
  if revision > native_geometry_revision.val {
    native_geometry_revision.val = revision
  }
}

///|
fn native_geometry_settled() -> Bool {
  !native_geometry_tracked.val ||
  native_geometry_flushed_output_seq.val >= output_latest_seq()
}

///|
fn native_geometry_json() -> Json {
  Json::object({
    "tracked": native_geometry_tracked.val,
    "required_for_settle": native_geometry_tracked.val,
    "latest_output_seq": output_latest_seq().to_double(),
    "flushed_output_seq": native_geometry_flushed_output_seq.val.to_double(),
    "revision": native_geometry_revision.val.to_double(),
  })
}

///|
fn settle_ready() -> Bool {
  if is_dirty() != 0 ||
    output_pending_count() != 0 ||
    !native_geometry_settled() {
    return false
  }
  match settle_provider.val {
    Some(f) => f()
    None => true
  }
}

///|
/// v1 settle is deliberately explicit about scope: it means the model is
/// not dirty and every pulled output commit has been acknowledged by its
/// backend. It does not claim compositor presentation, finished native
/// animation, or quiescent application effects.
fn settle_json(settled : Bool) -> String {
  let dirty = is_dirty() != 0
  let pending = output_pending_count()
  "{\"ok\":true,\"settled\":" +
  settled.to_string() +
  ",\"dirty\":" +
  dirty.to_string() +
  ",\"pending_output\":" +
  pending.to_string() +
  ",\"scope\":\"" +
  (if native_geometry_tracked.val {
    "dirty_plus_output_ack_plus_native_geometry"
  } else {
    "dirty_plus_output_ack"
  }) +
  "\"" +
  ",\"presentation\":\"not_tracked\"" +
  ",\"native_geometry\":" +
  native_geometry_json().stringify() +
  ",\"native_animation\":\"not_tracked\"" +
  ",\"effects\":\"not_tracked\"" +
  ",\"output\":" +
  output_status_string() +
  "}"
}

///|
fn platform_viewport() -> (Double, Double) {
  let parsed = @json.parse(platform_info.val) catch {
    _ => return (520.0, 720.0)
  }
  if parsed is Object(obj) {
    let width = json_num(obj, "viewport_width").unwrap_or(520.0)
    let height = json_num(obj, "viewport_height").unwrap_or(720.0)
    (width, height)
  } else {
    (520.0, 720.0)
  }
}

///|
fn ui_action_response(
  obj : Map[String, Json],
  event : String,
  payload~ : String = "",
) -> String {
  match (json_string(obj, "test_id"), ui_action_handler.val) {
    (Some(test_id), Some(action)) =>
      if action(test_id, event, payload) {
        "{\"ok\":true}"
      } else {
        "{\"ok\":false,\"error\":\"semantic action not found\"}"
      }
    (None, _) => "{\"ok\":false,\"error\":\"missing test_id\"}"
    (_, None) => "{\"ok\":false,\"error\":\"no ui action provider\"}"
  }
}

///|
fn is_trace_recorded_command(cmd : String) -> Bool {
  match cmd {
    "input"
    | "submit"
    | "key"
    | "tap"
    | "wheel"
    | "input_focused"
    | "ui_tap"
    | "ui_input"
    | "ui_submit"
    | "ui_hover"
    | "ui_scroll"
    | "ui_viewport" => true
    _ => false
  }
}

///|
fn trace_response_ok(response : String) -> Bool {
  let parsed = @json.parse(response) catch { _ => return false }
  if parsed is Object(obj) {
    match obj.get("ok") {
      Some(True) => true
      _ => false
    }
  } else {
    false
  }
}

///|
/// Trace entries are audit records, not raw key macros: they preserve the
/// original request, process command ordering, and whether dispatch accepted
/// the intent. Replay later applies a deliberately narrower safety policy.
fn record_trace(request : Json, response : String, seq : Int64) -> Unit {
  if !trace_active.val {
    return
  }
  guard request is Object(obj) else { return }
  let cmd = json_string_field(obj, "cmd")
  if !is_trace_recorded_command(cmd) {
    return
  }
  trace_events.val.push(
    Json::object({
      "seq": seq.to_double(),
      "cmd": cmd,
      "request": request,
      "ok": trace_response_ok(response),
    }),
  )
}

///|
let debug_command_seq : Ref[Int64] = { val: 0L, }

///|
/// Add ordering/correlation metadata to every response. `command_seq` is
/// process-local monotonic ordering; `request_id` is an opaque client echo.
fn decorate_debug_response(
  response : String,
  request : Json,
  seq : Int64,
) -> String {
  let parsed = @json.parse(response) catch { _ => return response }
  guard parsed is Object(obj) else { return response }
  obj.set("command_seq", Json::number(seq.to_double()))
  if request is Object(request_obj) {
    match request_obj.get("request_id") {
      Some(id) => obj.set("request_id", id)
      None => ()
    }
  }
  Json::object(obj).stringify()
}

///|
fn dispatch_debug(line : String) -> String {
  debug_command_seq.val = debug_command_seq.val + 1L
  let seq = debug_command_seq.val
  let request = @json.parse(line) catch { _ => Json::null() }
  let response = dispatch_debug_inner(line)
  record_trace(request, response, seq)
  decorate_debug_response(response, request, seq)
}

///|
fn dispatch_debug_inner(line : String) -> String {
  let json = @json.parse(line) catch {
    _ => return "{\"ok\":false,\"error\":\"bad json\"}"
  }
  guard json is Object(obj) else {
    return "{\"ok\":false,\"error\":\"not an object\"}"
  }
  let cmd = match obj.get("cmd") {
    Some(String(s)) => s
    _ => return "{\"ok\":false,\"error\":\"missing cmd\"}"
  }
  match cmd {
    "ping" => "{\"ok\":true,\"pong\":1}"
    "input" =>
      match obj.get("text") {
        Some(String(text)) => {
          handle_input(text)
          "{\"ok\":true}"
        }
        _ => "{\"ok\":false,\"error\":\"missing text\"}"
      }
    "submit" => {
      handle_submit()
      "{\"ok\":true}"
    }
    "key" =>
      match obj.get("key") {
        Some(String(name)) => {
          handle_key(name)
          "{\"ok\":true}"
        }
        _ => "{\"ok\":false,\"error\":\"missing key\"}"
      }
    "tap" =>
      match (json_num(obj, "x"), json_num(obj, "y")) {
        (Some(x), Some(y)) => {
          handle_tap(x, y)
          "{\"ok\":true}"
        }
        _ => "{\"ok\":false,\"error\":\"missing x/y\"}"
      }
    "wheel" =>
      match (json_num(obj, "x"), json_num(obj, "y")) {
        (Some(x), Some(y)) => {
          handle_wheel(
            x,
            y,
            json_num(obj, "dx").unwrap_or(0.0),
            json_num(obj, "dy").unwrap_or(0.0),
          )
          "{\"ok\":true}"
        }
        _ => "{\"ok\":false,\"error\":\"missing x/y\"}"
      }
    "input_focused" => {
      handle_input_focused()
      "{\"ok\":true}"
    }
    "state" =>
      match state_provider.val {
        Some(f) => "{\"ok\":true,\"state\":" + f() + "}"
        None => "{\"ok\":false,\"error\":\"no state provider\"}"
      }
    "frame" =>
      // splice the frame in as a nested object: it is already JSON,
      // re-encoding it as a string would double-escape a large payload
      "{\"ok\":true,\"frame\":" + render_frame_cached() + "}"
    "paint" => "{\"ok\":true,\"paint\":" + paint_report() + "}"
    "perf" => "{\"ok\":true,\"perf\":" + perf_report() + "}"
    "paint_reset" => {
      reset_paint_probe()
      "{\"ok\":true}"
    }
    "platform" => "{\"ok\":true,\"platform\":" + platform_info.val + "}"
    "host_native_layout" => {
      let frames = obj.get("frames").unwrap_or(Json::array([]))
      Json::object({
        "ok": true,
        "native_layout": {
          "coordinate_space": json_string_field(obj, "coordinate_space"),
          "revision": json_num(obj, "revision").unwrap_or(0.0),
          "output_seq": json_num(obj, "output_seq").unwrap_or(0.0),
          "view_revision": json_num(obj, "view_revision").unwrap_or(0.0),
          "staleness": "preference_revision_reported",
          "frames": frames,
        },
      }).stringify()
    }
    "host_capture_result" => {
      let error = json_string_field(obj, "capture_error")
      if error != "" {
        "{\"ok\":false,\"error\":\"" + error + "\"}"
      } else {
        let width = json_num(obj, "width").unwrap_or(0.0)
        let height = json_num(obj, "height").unwrap_or(0.0)
        let scale = json_num(obj, "scale").unwrap_or(1.0)
        Json::object({
          "ok": true,
          "capture": {
            "path": json_string_field(obj, "path"),
            "width": width,
            "height": height,
            "scale": scale,
            "kind": json_string_field(obj, "capture_kind"),
            "presentation": "not_compositor_proof",
          },
        }).stringify()
      }
    }
    "frame_pull" =>
      match (json_num(obj, "width"), json_num(obj, "height")) {
        (Some(width), Some(height)) =>
          "{\"ok\":true,\"frame\":" + handle_frame(width, height) + "}"
        _ => "{\"ok\":false,\"error\":\"missing width/height\"}"
      }
    "dirty" => "{\"ok\":true,\"dirty\":" + is_dirty().to_string() + "}"
    "draw_ack" =>
      match json_num(obj, "seq") {
        Some(seq) => {
          draw_ack(seq.to_int64())
          "{\"ok\":true}"
        }
        None => "{\"ok\":false,\"error\":\"missing seq\"}"
      }
    "ui_tree" =>
      match ui_tree_provider.val {
        Some(f) => {
          let test_id = json_string_field(obj, "test_id")
          let depth = match json_num(obj, "depth") {
            Some(n) => n.to_int()
            None => -1
          }
          "{\"ok\":true,\"ui_tree\":" + f(test_id, depth) + "}"
        }
        None => "{\"ok\":false,\"error\":\"no ui tree provider\"}"
      }
    "ui_diff" =>
      match ui_diff_provider.val {
        Some(f) => "{\"ok\":true,\"diff\":" + f() + "}"
        None => "{\"ok\":false,\"error\":\"no ui diff provider\"}"
      }
    "layout" =>
      match ui_layout_provider.val {
        Some(f) => {
          let (default_w, default_h) = platform_viewport()
          let width = json_num(obj, "width").unwrap_or(default_w)
          let height = json_num(obj, "height").unwrap_or(default_h)
          "{\"ok\":true,\"layout\":" + f(width, height) + "}"
        }
        None => "{\"ok\":false,\"error\":\"no layout provider\"}"
      }
    "ui_tap" => ui_action_response(obj, "click")
    "ui_input" =>
      match json_string(obj, "text") {
        Some(text) => ui_action_response(obj, "input", payload=text)
        None => "{\"ok\":false,\"error\":\"missing text\"}"
      }
    "ui_submit" => ui_action_response(obj, "submit")
    "ui_hover" => {
      let payload = match obj.get("hovered") {
        Some(False) => "false"
        _ => "true"
      }
      ui_action_response(obj, "hover", payload~)
    }
    "ui_scroll" =>
      match json_num(obj, "offset") {
        Some(offset) =>
          ui_action_response(obj, "scroll", payload=offset.to_string())
        None => "{\"ok\":false,\"error\":\"missing offset\"}"
      }
    "ui_viewport" =>
      match json_num(obj, "height") {
        Some(height) =>
          ui_action_response(obj, "viewport", payload=height.to_string())
        None => "{\"ok\":false,\"error\":\"missing height\"}"
      }
    "settle" => settle_json(settle_ready())
    "wait_settle" => settle_json(settle_ready())
    "wait_for" => wait_for_once_response(obj)
    "trace_start" => {
      trace_events.val = []
      trace_active.val = true
      "{\"ok\":true}"
    }
    "trace_stop" => {
      trace_active.val = false
      let events = Json::array(trace_events.val)
      "{\"ok\":true,\"events\":" + events.stringify() + "}"
    }
    "trace_replay" => {
      trace_active.val = false
      // In-memory events are the interactive capture path. An explicit
      // `events` array is the persistent-regression path: trace tooling can
      // save a capture once and replay the exact semantic intents later
      // without requiring filesystem access inside the synchronous shell.
      let events = match obj.get("events") {
        Some(Array(saved)) => saved
        Some(_) => []
        None => trace_events.val.copy()
      }
      let mut replayed = 0
      let mut failed = 0
      let mut skipped = 0
      for event in events {
        if event is Object(entry) {
          let cmd = json_string_field(entry, "cmd")
          match (entry.get("request"), cmd) {
            (Some(request), "ui_tap")
            | (Some(request), "ui_input")
            | (Some(request), "ui_submit")
            | (Some(request), "ui_hover")
            | (Some(request), "ui_scroll")
            | (Some(request), "ui_viewport") =>
              if request is Object(request_obj) &&
                json_string_field(request_obj, "cmd") == cmd {
                if trace_response_ok(dispatch_debug(request.stringify())) {
                  replayed = replayed + 1
                } else {
                  failed = failed + 1
                }
              } else {
                failed = failed + 1
              }
            (Some(_), _) => skipped = skipped + 1
            (None, _) => skipped = skipped + 1
          }
        }
      }
      "{\"ok\":true,\"mode\":\"semantic_intent_only\",\"replayed\":" +
      replayed.to_string() +
      ",\"failed\":" +
      failed.to_string() +
      ",\"skipped\":" +
      skipped.to_string() +
      "}"
    }
    _ => "{\"ok\":false,\"error\":\"unknown cmd\"}"
  }
}

///|
/// Serve the debug protocol until the process exits. Spawned by the
/// host app only when explicitly enabled; never on by default.
pub async fn serve_debug(port : Int32) -> Unit {
  let addr = @socket.Addr::parse("127.0.0.1:\{port}")
  let server = @socket.TcpServer::TcpServer(addr, reuse_addr=true)
  server.run_forever(conn => handle_debug_conn(conn))
}

///|
/// Apps register a state introspection hook: the TEA model is a plain
/// value, so dumping it is the framework's cheapest truthful answer
/// to "what does the app think is happening right now".
let state_provider : Ref[(() -> String)?] = { val: None, }

///|
pub fn register_state_provider(f : () -> String) -> Unit {
  state_provider.val = Some(f)
}

///|
/// Synchronous command processor used by native socket transports. Keeping
/// this pure/synchronous lets each host marshal execution onto its correct
/// owner thread; transports implement waiting by polling wait_for/settle.
pub fn handle_debug_command(line : String) -> String {
  dispatch_debug(line)
}

///|
/// Shell-supplied platform diagnostics. Unlike `state`, this is owned by
/// the native shell: safe area, keyboard and lifecycle are platform facts.
let platform_info : Ref[String] = { val: "{}", }

///|
pub fn set_platform_info(json : String) -> Unit {
  update_platform_info(json)
}

///|
fn platform_backend_or(default : String) -> String {
  let parsed = @json.parse(platform_info.val) catch { _ => return default }
  if parsed is Object(obj) {
    match obj.get("backend") {
      Some(String(backend)) =>
        if backend != "" {
          backend
        } else {
          default
        }
      _ => default
    }
  } else {
    default
  }
}

///|
let ui_tree_provider : Ref[((String, Int32) -> String)?] = { val: None, }

///|
let ui_diff_provider : Ref[(() -> String)?] = { val: None, }

///|
let ui_action_handler : Ref[((String, String, String) -> Bool)?] = {
  val: None,
}

///|
let ui_layout_provider : Ref[((Double, Double) -> String)?] = { val: None, }

///|
let settle_provider : Ref[(() -> Bool)?] = { val: None, }

///|
let trace_active : Ref[Bool] = { val: false, }

///|
let trace_events : Ref[Array[Json]] = { val: [], }

///|
pub fn register_ui_tree_provider(f : (String, Int32) -> String) -> Unit {
  ui_tree_provider.val = Some(f)
}

///|
pub fn register_ui_diff_provider(f : () -> String) -> Unit {
  ui_diff_provider.val = Some(f)
}

///|
pub fn register_ui_action_handler(f : (String, String, String) -> Bool) -> Unit {
  ui_action_handler.val = Some(f)
}

///|
pub fn register_ui_layout_provider(f : (Double, Double) -> String) -> Unit {
  ui_layout_provider.val = Some(f)
}

///|
pub fn register_settle_provider(f : () -> Bool) -> Unit {
  settle_provider.val = Some(f)
}
