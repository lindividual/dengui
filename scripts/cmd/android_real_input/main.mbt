///|
using @lib {
  type AgentClient,
  connect_agent,
  free_port,
  launch_android_demo,
  stop_android_demo,
  require,
  field,
  bool_field,
  num_field,
  string_field,
  array_field,
  run_capture,
  run_ok,
}

///|
fn one_value(matches : @argparse.Matches, name : String) -> String {
  match matches.values.get(name) {
    Some(values) if values.length() > 0 => values[0]
    _ => ""
  }
}

///|
fn close_enough(a : Double, b : Double, tolerance : Double) -> Bool {
  let diff = a - b
  let magnitude = if diff < 0.0 { -diff } else { diff }
  magnitude <= tolerance
}

///|
fn find_frame(layout : Json, test_id : String) -> Json {
  for frame in array_field(field(layout, "native_layout"), "frames") {
    if string_field(frame, "test_id") == test_id {
      return frame
    }
  }
  Json::empty_object()
}

///|
fn parse_wm_size(text : String) -> (Int32, Int32) raise {
  let mut dimensions = ""
  for part in text.split(":") {
    dimensions = part.trim().to_owned()
  }
  let parts = []
  for part in dimensions.split("x") {
    parts.push(part.trim().to_owned())
  }
  if parts.length() != 2 {
    return (540, 1800)
  }
  (@string.parse_int(parts[0]), @string.parse_int(parts[1]))
}

///|
async fn verify_accessibility_tree(adb : String, root : String) -> Unit {
  run_ok(
    adb,
    ["shell", "uiautomator", "dump", "/sdcard/dengui-virtualprobe.xml"],
    root,
  )
  let xml = run_capture(
    adb,
    ["shell", "cat", "/sdcard/dengui-virtualprobe.xml"],
    root,
  )
  require(
    xml.contains("resource-id=\"probe.list\""),
    "platform accessibility tree lost probe.list test tag",
  )
  require(
    xml.contains("resource-id=\"probe.hover\""),
    "platform accessibility tree lost probe.hover test tag",
  )
  require(
    xml.contains("text=\"probe row "),
    "platform accessibility tree does not expose virtualized row text",
  )
}

///|
/// Validate Android's real scroller pipeline rather than typed semantic
/// intent injection. adb input still synthesizes a system input event, but it
/// enters Android's native input/Compose scroll machinery instead of dengui's
/// debug protocol, which is the regression boundary this probe cares about.
async fn main {
  let command = @argparse.Command(
    "android-real-input",
    options=[@argparse.OptionArg("port", long="port")],
    about="Validate Android Compose virtualprobe with real swipe input and accessibility tree inspection",
  )
  let matches = command.parse()
  let port_text = one_value(matches, "port")
  let root = @env.current_dir().unwrap_or(".")
  require(
    @fs.exists(root + "/core") && @fs.exists(root + "/hosts"),
    "run from the dengui repository root",
  )
  let port = if port_text == "" {
    free_port()
  } else {
    @string.parse_int(port_text)
  }
  let adb = launch_android_demo(root, "virtualprobe", port)
  let client : AgentClient = connect_agent(port)
  defer client.close()

  let settled = client.cmd({ "cmd": "wait_settle", "timeout_ms": 2500 })
  require(
    bool_field(settled, "settled"),
    "virtualprobe did not settle initially: \{settled.stringify()}",
  )
  let initial_state = field(client.cmd({ "cmd": "state" }), "state")
  let initial_layout = client.cmd({ "cmd": "native_layout" })
  let list_frame = find_frame(initial_layout, "probe.list")
  require(
    num_field(list_frame, "h") > 0.0,
    "probe.list native geometry missing: \{initial_layout.stringify()}",
  )
  require(
    close_enough(
      num_field(initial_state, "viewport_height"),
      num_field(list_frame, "h"),
      1.0,
    ),
    "viewport fact diverged from Android geometry: state=\{initial_state.stringify()} frame=\{list_frame.stringify()}",
  )

  let (width, height) = parse_wm_size(
    run_capture(adb, ["shell", "wm", "size"], root),
  )
  let x = width / 2
  let start_y = height * 3 / 4
  let end_y = height / 4
  run_ok(
    adb,
    [
      "shell", "input", "swipe", x.to_string(), start_y.to_string(),
      x.to_string(), end_y.to_string(), "350",
    ],
    root,
  )
  let settled_after = client.cmd({ "cmd": "wait_settle", "timeout_ms": 2500 })
  require(
    bool_field(settled_after, "settled"),
    "virtualprobe did not settle after swipe: \{settled_after.stringify()}",
  )
  let scrolled_state = field(client.cmd({ "cmd": "state" }), "state")
  require(
    num_field(scrolled_state, "scroll_offset") > 0.0,
    "native Android swipe did not produce scroll readback: \{scrolled_state.stringify()}",
  )
  require(
    num_field(scrolled_state, "scroll_offset") !=
    num_field(initial_state, "scroll_offset"),
    "Android swipe did not move scroll offset: before=\{initial_state.stringify()} after=\{scrolled_state.stringify()}",
  )
  verify_accessibility_tree(adb, root)
  println(
    "android real-input passed: viewport=\{num_field(scrolled_state, "viewport_height")} offset=\{num_field(scrolled_state, "scroll_offset")}",
  )
  stop_android_demo(adb, root)
}
