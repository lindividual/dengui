///|
using @lib {
  type AgentClient,
  require,
  field,
  bool_field,
  num_field,
  string_field,
  array_field,
  walk_nodes,
  connect_agent,
  free_port,
  run_capture,
  run_capture_allow_failure,
  run_ok,
}

///|
fn close_enough(a : Double, b : Double, tolerance : Double) -> Bool {
  let diff = a - b
  let magnitude = if diff < 0.0 { -diff } else { diff }
  magnitude <= tolerance
}

///|
fn abs_i(value : Int32) -> Int32 {
  if value < 0 {
    -value
  } else {
    value
  }
}

///|
fn find_frame(native : Json, test_id : String) -> Json {
  for frame in array_field(field(native, "native_layout"), "frames") {
    if string_field(frame, "test_id") == test_id {
      return frame
    }
  }
  Json::empty_object()
}

///|
fn mac_env(port : Int32, width : Int32, height : Int32) -> Map[String, String] {
  Map([
    ("DENGUI_DEBUG_PORT", port.to_string()),
    ("DENGUI_TITLE", "dengui host validation"),
    ("DENGUI_WIDTH", width.to_string()),
    ("DENGUI_HEIGHT", height.to_string()),
  ])
}

///|
async fn booted_simulator_udid(root : String) -> String {
  let text = run_capture(
    "xcrun",
    ["simctl", "list", "devices", "booted", "-j"],
    root,
  )
  let data = @json.parse(text)
  let devices = []
  match field(data, "devices") {
    Object(runtimes) =>
      for _, runtime_devices in runtimes.iter2() {
        match runtime_devices {
          Array(items) =>
            for device in items {
              if string_field(device, "state") == "Booted" {
                devices.push(device)
              }
            }
          _ => ()
        }
      }
    _ => ()
  }
  require(
    devices.length() == 1,
    "expected exactly one booted simulator; set DENGUI_SIM to a UDID when multiple are booted",
  )
  string_field(devices[0], "udid")
}

///|
async fn simulator_udid(root : String) -> String {
  match @env.get_env_var("DENGUI_SIM") {
    Some(value) => value
    None => booted_simulator_udid(root)
  }
}

///|
async fn terminate_ios_app(root : String, udid : String) -> Unit {
  @process.run(
    "xcrun",
    ["simctl", "terminate", udid, "org.moonbit.dengui.demo"],
    stdout=Discard,
    stderr=Discard,
    cwd=root,
    accepted_exit_code=_ => true,
  )
  |> ignore
}

///|
async fn launch_ios_app(
  root : String,
  demo : String,
  port : Int32,
  udid : String,
) -> Unit {
  let app = root + "/dist/ios/" + demo + "-semantic/dengui-demo.app"
  let build_hint = if demo == "applegeometry" {
    "./hosts/ios/build-applegeometry.sh"
  } else {
    "./hosts/ios/build.sh \{demo} semantic"
  }
  require(@fs.exists(app), "missing \{app}; build it first with \{build_hint}")
  run_ok("xcrun", ["simctl", "install", udid, app], root)
  terminate_ios_app(root, udid)
  @process.run(
    "xcrun",
    ["simctl", "launch", udid, "org.moonbit.dengui.demo"],
    extra_env=Map([("SIMCTL_CHILD_DENGUI_DEBUG_PORT", port.to_string())]),
    stdout=Collect,
    stderr=Collect,
    cwd=root,
    accepted_exit_code=code => code == 0,
  )
  |> ignore
}

///|
async fn set_ios_orientation(
  root : String,
  udid : String,
  orientation : String,
) -> Bool {
  let result = @process.run(
    "xcrun",
    ["devicectl", "device", "orientation", "set", "--device", udid, orientation],
    stdout=Discard,
    stderr=Discard,
    cwd=root,
    accepted_exit_code=_ => true,
  )
  result.exit_code == 0
}

///|
async fn wait_ios_platform(client : AgentClient, context : String) -> Json {
  let deadline = @async.now() + 5000L
  let mut latest = Json::empty_object()
  while @async.now() < deadline {
    latest = field(client.cmd({ "cmd": "platform" }), "platform")
    if string_field(latest, "os") == "ios" &&
      string_field(latest, "backend") == "semantic" &&
      num_field(latest, "viewport_width") > 0.0 &&
      num_field(latest, "viewport_height") > 0.0 &&
      (
        num_field(latest, "safe_area_top") > 0.0 ||
        num_field(latest, "safe_area_bottom") > 0.0 ||
        num_field(latest, "safe_area_leading") > 0.0 ||
        num_field(latest, "safe_area_trailing") > 0.0
      ) {
      return latest
    }
    @async.sleep(100)
  }
  fail(
    "\{context} did not report real iOS platform facts: \{latest.stringify()}",
  )
}

///|
fn safe_content_width(platform : Json) -> Double {
  num_field(platform, "viewport_width") -
  num_field(platform, "safe_area_leading") -
  num_field(platform, "safe_area_trailing")
}

///|
fn safe_content_height(platform : Json) -> Double {
  num_field(platform, "viewport_height") -
  num_field(platform, "safe_area_top") -
  num_field(platform, "safe_area_bottom")
}

///|
fn geometry_text(frame : Json) -> String {
  "(" +
  num_field(frame, "x").to_string() +
  "," +
  num_field(frame, "y").to_string() +
  "," +
  num_field(frame, "w").to_string() +
  "," +
  num_field(frame, "h").to_string() +
  ")"
}

///|
async fn write_json_artifact(path : String, json : Json) -> Unit {
  @fs.write_text(
    path,
    json.stringify() + "\n",
    create_mode=@fs.CreateMode::CreateOrTruncate,
  )
}

///|
fn contains_string(items : Array[String], needle : String) -> Bool {
  for item in items {
    if item == needle {
      return true
    }
  }
  false
}

///|
fn tree_test_ids(response : Json, prefix : String) -> Array[String] {
  let out : Array[String] = []
  for root_node in array_field(field(response, "ui_tree"), "tree") {
    let nodes : Array[Json] = []
    walk_nodes(root_node, nodes)
    for node in nodes {
      let test_id = string_field(node, "test_id")
      if test_id.has_prefix(prefix) && !contains_string(out, test_id) {
        out.push(test_id)
      }
    }
  }
  out
}

///|
fn native_test_ids(native : Json, prefix : String) -> Array[String] {
  let out : Array[String] = []
  for frame in array_field(field(native, "native_layout"), "frames") {
    let test_id = string_field(frame, "test_id")
    if test_id.has_prefix(prefix) && !contains_string(out, test_id) {
      out.push(test_id)
    }
  }
  out
}

///|
fn same_string_set(left : Array[String], right : Array[String]) -> Bool {
  if left.length() != right.length() {
    return false
  }
  for item in left {
    if !contains_string(right, item) {
      return false
    }
  }
  true
}

///|
fn music_track_index(test_id : String) -> Int32 {
  let mut index = -1
  for part in test_id.split(".") {
    index = @string.parse_int(part.to_owned()) catch { _ => -1 }
  }
  index
}

///|
fn require_native_fixed_pitch_rows(
  native : Json,
  row_ids : Array[String],
  playlist_frame : Json,
  context : String,
) -> Unit raise {
  let indexes : Array[Int32] = []
  for test_id in row_ids {
    let index = music_track_index(test_id)
    require(index >= 0, "\{context} has non-numeric music row id \{test_id}")
    indexes.push(index)
  }
  indexes.sort()
  for i, index in indexes {
    let frame = find_frame(native, "music.track." + index.to_string())
    require(
      close_enough(num_field(frame, "w"), num_field(playlist_frame, "w"), 0.75) &&
      close_enough(num_field(frame, "h"), 48.0, 0.75),
      "\{context} native row frame does not match the fixed-pitch product row: index=\{index} frame=\{frame.stringify()} playlist=\{playlist_frame.stringify()}",
    )
    if i > 0 {
      let previous = find_frame(
        native,
        "music.track." + indexes[i - 1].to_string(),
      )
      require(
        indexes[i] == indexes[i - 1] + 1 &&
        close_enough(
          num_field(frame, "y") - num_field(previous, "y"),
          50.0,
          0.75,
        ),
        "\{context} native row pitch is not contiguous 50pt geometry: previous=\{previous.stringify()} current=\{frame.stringify()}",
      )
    }
  }
}

///|
async fn mobilebuildmcp_available(root : String) -> String {
  let version = run_capture_allow_failure("mobilebuildmcp", ["--version"], root)
    .trim()
    .to_owned()
  if version == "" || version == "unknown" {
    ""
  } else {
    version
  }
}

///|
async fn mobilebuildmcp_json(
  root : String,
  args : Array[String],
  context : String,
) -> Json {
  let text = run_capture("mobilebuildmcp", args, root)
  let parsed = @json.parse(text) catch {
    err => fail("\{context} returned non-JSON mobilebuildmcp output: \{text} (\{err})")
  }
  require(
    !bool_field(parsed, "didError"),
    "\{context} failed in mobilebuildmcp: \{parsed.stringify()}",
  )
  parsed
}

///|
fn json_array_contains_string(items : Array[Json], needle : String) -> Bool {
  for item in items {
    match item {
      String(text) => if text == needle { return true }
      _ => ()
    }
  }
  false
}

///|
fn find_playlist_swipe_ref(snapshot : Json, playlist_frame : Json) -> String raise {
  let capture = field(field(snapshot, "data"), "capture")
  for element in array_field(capture, "elements") {
    if string_field(element, "role") == "scroll-view" {
      let frame = field(element, "frame")
      if close_enough(
          num_field(frame, "width"),
          num_field(playlist_frame, "w"),
          2.0,
        ) &&
        close_enough(
          num_field(frame, "height"),
          num_field(playlist_frame, "h"),
          2.0,
        ) &&
        json_array_contains_string(array_field(element, "actions"), "swipeWithin") {
        return string_field(element, "ref")
      }
    }
  }
  fail(
    "mobilebuildmcp runtime snapshot has no playlist scroll-view matching native frame \{playlist_frame.stringify()}: \{snapshot.stringify()}",
  )
}

///|
async fn wait_music_real_scroll(
  client : AgentClient,
  context : String,
) -> Json {
  let mut latest = Json::empty_object()
  let mut previous_offset = -1.0
  for _ in 0..<50 {
    latest = field(client.cmd({ "cmd": "state" }), "state")
    let offset = num_field(latest, "playlist_scroll_offset")
    if offset >= 300.0 &&
      previous_offset >= 0.0 &&
      close_enough(offset, previous_offset, 0.5) {
      return latest
    }
    if offset >= 300.0 {
      previous_offset = offset
    }
    @async.sleep(100)
  }
  fail("\{context} did not produce a stable real-scroll offset: \{latest.stringify()}")
}

///|
fn music_index_bounds(row_ids : Array[String]) -> (Int32, Int32) {
  let mut min_index = 2147483647
  let mut max_index = -1
  for test_id in row_ids {
    let index = music_track_index(test_id)
    if index >= 0 {
      if index < min_index {
        min_index = index
      }
      if index > max_index {
        max_index = index
      }
    }
  }
  (min_index, max_index)
}

///|
async fn mac_window_geometry(root : String, process_name : String) -> Json {
  let text = run_capture(
    "osascript",
    [
      "-e",
      "tell application \"System Events\" to tell process \"" + process_name + "\"",
      "-e", "set p to position of window 1",
      "-e", "set s to size of window 1",
      "-e",
      "return \"{\\\"x\\\":\" & (item 1 of p) & \",\\\"y\\\":\" & (item 2 of p) & \",\\\"w\\\":\" & (item 1 of s) & \",\\\"h\\\":\" & (item 2 of s) & \"}\"",
      "-e", "end tell",
    ],
    root,
  )
  let parsed = @json.parse(text) catch {
    err =>
      fail(
        "could not read macOS window geometry for \{process_name}: \{text} (\{err})",
      )
  }
  require(
    num_field(parsed, "w") > 0.0 && num_field(parsed, "h") > 0.0,
    "invalid macOS window geometry for \{process_name}: \{text}",
  )
  parsed
}

///|
async fn resize_mac_window(
  root : String,
  process_name : String,
  width : Int32,
  height : Int32,
) -> Unit {
  run_ok(
    "osascript",
    [
      "-e",
      "tell application \"System Events\" to tell process \"" +
      process_name +
      "\" to set size of window 1 to {" +
      width.to_string() +
      ", " +
      height.to_string() +
      "}",
    ],
    root,
  )
}

///|
async fn ensure_mac_click_helper(
  root : String,
  artifact_dir : String,
) -> String {
  let binary = artifact_dir + "/macos-click"
  run_ok(
    "swiftc",
    ["-O", root + "/scripts/cmd/host_validate/macos_click.swift", "-o", binary],
    root,
  )
  binary
}

///|
async fn set_mac_clipboard(root : String, text : String) -> Unit {
  run_ok("osascript", ["-e", "set the clipboard to \"" + text + "\""], root)
}

///|
async fn mac_key_code(root : String, script_tail : String) -> Unit {
  run_ok(
    "osascript",
    ["-e", "tell application \"System Events\" to " + script_tail],
    root,
  )
}

///|
async fn mac_paste_then_return(root : String) -> Unit {
  run_ok(
    "osascript",
    [
      "-e", "tell application \"System Events\" to key code 9 using command down",
      "-e", "tell application \"System Events\" to key code 36",
    ],
    root,
  )
}

///|
async fn mac_text_field_value(root : String, process_name : String) -> String {
  run_capture(
    "osascript",
    [
      "-e",
      "tell application \"System Events\" to tell process \"" +
      process_name +
      "\" to return value of text field 1 of group 1 of window 1",
    ],
    root,
  )
  .trim()
  .to_owned()
}

///|
async fn wait_controlled_text(
  client : AgentClient,
  wanted : String,
  context : String,
) -> Json {
  let mut latest = Json::empty_object()
  for _ in 0..<50 {
    latest = client.cmd({ "cmd": "ui_tree", "test_id": "reminder.composer.input" })
    let tree = array_field(field(latest, "ui_tree"), "tree")
    if tree.length() == 1 && string_field(tree[0], "text") == wanted {
      return latest
    }
    @async.sleep(100)
  }
  fail("\{context} did not reach controlled text `\{wanted}`: \{latest.stringify()}")
}

///|
async fn wait_reminder_model(
  client : AgentClient,
  draft_len : Int32,
  reminders : Int32,
  context : String,
) -> Json {
  let mut latest = Json::empty_object()
  for _ in 0..<50 {
    latest = field(client.cmd({ "cmd": "state" }), "state")
    if num_field(latest, "draft_len").to_int() == draft_len &&
      num_field(latest, "reminders").to_int() == reminders {
      return latest
    }
    @async.sleep(100)
  }
  fail(
    "\{context} did not reach draft_len=\{draft_len} reminders=\{reminders}: \{latest.stringify()}",
  )
}

///|
async fn require_semantic_settle(
  client : AgentClient,
  context : String,
) -> Unit {
  let settle = client.cmd({ "cmd": "wait_settle", "timeout_ms": 3000 })
  require(
    bool_field(settle, "settled"),
    "\{context} did not settle: \{settle.stringify()}",
  )
  require(
    string_field(settle, "scope") ==
    "dirty_plus_output_ack_plus_native_geometry",
    "\{context} has unexpected settle scope: \{settle.stringify()}",
  )
  let geometry = field(settle, "native_geometry")
  require(
    num_field(geometry, "flushed_output_seq") >=
    num_field(geometry, "latest_output_seq"),
    "\{context} native geometry flush is behind output: \{settle.stringify()}",
  )
}

///|
async fn require_platform(
  client : AgentClient,
  width : Double,
  height : Double,
  context : String,
) -> Unit {
  let platform = field(client.cmd({ "cmd": "platform" }), "platform")
  require(
    string_field(platform, "os") == "macos" &&
    string_field(platform, "backend") == "semantic",
    "\{context} platform/backend mismatch: \{platform.stringify()}",
  )
  require(
    close_enough(num_field(platform, "viewport_width"), width, 0.1) &&
    close_enough(num_field(platform, "viewport_height"), height, 0.1),
    "\{context} ignored the configured window viewport: \{platform.stringify()}",
  )
}

///|
async fn capture_png(
  client : AgentClient,
  path : String,
  request_id : String,
) -> Json {
  let response = client.cmd({
    "cmd": "screenshot",
    "path": path,
    "request_id": request_id,
  })
  let capture = field(response, "capture")
  require(
    num_field(capture, "width") > 0.0 &&
    num_field(capture, "height") > 0.0 &&
    num_field(capture, "scale") > 0.0,
    "capture has invalid geometry: \{response.stringify()}",
  )
  require(@fs.exists(path), "capture missing: \{path}")
  capture
}

///|
async fn convert_capture_to_bmp(
  png_path : String,
  bmp_path : String,
  root : String,
) -> Unit {
  let srgb_path = png_path + ".srgb.png"
  run_ok(
    "sips",
    [
      "-m", "/System/Library/ColorSync/Profiles/sRGB Profile.icc", png_path, "--out",
      srgb_path,
    ],
    root,
  )
  run_ok("sips", ["-s", "format", "bmp", srgb_path, "--out", bmp_path], root)
}

///|
fn check_snake_sample(
  image : BmpImage,
  frame : Json,
  scale : Double,
  x_offset : Double,
  y_offset : Double,
  name : String,
  cell_x : Int32,
  cell_y : Int32,
  expected_r : Int32,
  expected_g : Int32,
  expected_b : Int32,
) -> Unit raise {
  let logical_x = num_field(frame, "x") +
    x_offset +
    10.0 +
    cell_x.to_double() * 21.0 +
    9.5
  let logical_y = num_field(frame, "y") +
    y_offset +
    10.0 +
    cell_y.to_double() * 21.0 +
    9.5
  let pixel_x = (logical_x * scale + 0.5).to_int()
  let pixel_y = (logical_y * scale + 0.5).to_int()
  let (actual_r, actual_g, actual_b) = pixel_rgb(image, pixel_x, pixel_y)
  let max_diff = [
      abs_i(actual_r - expected_r),
      abs_i(actual_g - expected_g),
      abs_i(actual_b - expected_b),
    ]
    .iter()
    .fold(init=0, (best, value) => if value > best { value } else { best })
  require(
    max_diff <= 2,
    "snake raster pixel \{name} mismatch: actual=(\{actual_r},\{actual_g},\{actual_b}) expected=(\{expected_r},\{expected_g},\{expected_b}) logical=(\{logical_x},\{logical_y}) pixel=(\{pixel_x},\{pixel_y})",
  )
}

///|
async fn validate_mac_snake(
  root : String,
  artifact_dir : String,
  evidence : Array[String],
) -> Unit {
  let binary = root + "/dist/mac/snake-semantic"
  require(@fs.exists(binary), "missing \{binary}; build it first")
  let width = 520
  let height = 720
  let port = free_port()
  @async.with_task_group(group => {
    let process = @process.spawn(
      group,
      binary,
      [],
      extra_env=mac_env(port, width, height),
      cwd=root,
      stdout=Discard,
      stderr=Discard,
      no_wait=true,
    )
    let client = connect_agent(port)
    defer client.close()
    require_platform(client, 520.0, 720.0, "mac snake")
    require_semantic_settle(client, "mac snake")

    let scoped = field(
      client.cmd({ "cmd": "ui_tree", "test_id": "snake.board" }),
      "ui_tree",
    )
    let tree = array_field(scoped, "tree")
    require(tree.length() == 1, "snake.board scoped tree missing")
    require(
      string_field(tree[0], "kind") == "raster" &&
      string_field(tree[0], "role") == "image" &&
      string_field(tree[0], "label").contains("Snake board"),
      "snake.board lost raster semantics: \{tree[0].stringify()}",
    )

    let native = client.cmd({ "cmd": "native_layout" })
    let frame = find_frame(native, "snake.board")
    require(
      close_enough(num_field(frame, "w"), 375.0, 0.5) &&
      close_enough(num_field(frame, "h"), 375.0, 0.5),
      "snake.board native frame is not the authored square leaf: \{frame.stringify()}",
    )

    let png_path = artifact_dir + "/mac-snake.png"
    let bmp_path = artifact_dir + "/mac-snake.bmp"
    let capture = capture_png(client, png_path, "mac-snake-capture")
    convert_capture_to_bmp(png_path, bmp_path, root)
    let image = parse_sips32_bmp(@fs.read_binary(bmp_path))
    let scale = num_field(capture, "scale")
    check_snake_sample(
      image, frame, scale, 0.0, 0.0, "head", 8, 8, 126, 231, 135,
    )
    check_snake_sample(
      image, frame, scale, 0.0, 0.0, "middle", 7, 8, 46, 160, 67,
    )
    check_snake_sample(image, frame, scale, 0.0, 0.0, "tail", 6, 8, 46, 160, 67)
    check_snake_sample(
      image, frame, scale, 0.0, 0.0, "checker-even", 0, 0, 21, 27, 43,
    )
    check_snake_sample(
      image, frame, scale, 0.0, 0.0, "checker-odd", 1, 0, 18, 23, 37,
    )
    evidence.push(
      "- macOS semantic snake raster: viewport=`520x720` board=`\{geometry_text(frame)}` raster_pixels=`5/5` screenshot=`\{png_path}` bmp=`\{bmp_path}`",
    )
    println(
      "mac semantic snake passed: viewport=520x720 board=(\{num_field(frame, "x")},\{num_field(frame, "y")},\{num_field(frame, "w")},\{num_field(frame, "h")}) raster_pixels=5 screenshot=\{png_path}",
    )
    process.cancel()
  })
}

///|
async fn validate_mac_virtualprobe(
  root : String,
  artifact_dir : String,
  evidence : Array[String],
) -> Unit {
  let binary = root + "/dist/mac/virtualprobe-semantic"
  require(@fs.exists(binary), "missing \{binary}; build it first")
  let width = 520
  let height = 720
  let port = free_port()
  @async.with_task_group(group => {
    let process = @process.spawn(
      group,
      binary,
      [],
      extra_env=mac_env(port, width, height),
      cwd=root,
      stdout=Discard,
      stderr=Discard,
      no_wait=true,
    )
    let client = connect_agent(port)
    defer client.close()
    require_platform(client, 520.0, 720.0, "mac virtualprobe")
    require_semantic_settle(client, "mac virtualprobe")

    let state = field(client.cmd({ "cmd": "state" }), "state")
    require(
      string_field(state, "demo") == "virtualprobe",
      "unexpected virtualprobe state: \{state.stringify()}",
    )
    require(
      num_field(state, "viewport_events") >= 1.0,
      "virtualprobe never received a host viewport fact: \{state.stringify()}",
    )
    require(
      !close_enough(num_field(state, "viewport_height"), 480.0, 0.1),
      "virtualprobe still uses the pre-layout viewport estimate: \{state.stringify()}",
    )
    let native = client.cmd({ "cmd": "native_layout" })
    let frame = find_frame(native, "probe.list")
    require(
      num_field(frame, "h") > 0.0,
      "probe.list native frame missing: \{native.stringify()}",
    )
    require(
      close_enough(
        num_field(state, "viewport_height"),
        num_field(frame, "h"),
        1.0,
      ),
      "first-layout viewport fact diverged from native scroll geometry: state=\{state.stringify()} frame=\{frame.stringify()}",
    )
    require(
      close_enough(num_field(frame, "y") + num_field(frame, "h"), 720.0, 1.0),
      "probe.list does not fill the remaining macOS root height: \{frame.stringify()}",
    )
    let png_path = artifact_dir + "/mac-virtualprobe.png"
    ignore(capture_png(client, png_path, "mac-virtualprobe-capture"))
    write_json_artifact(
      artifact_dir + "/mac-virtualprobe-state-initial.json",
      state,
    )
    write_json_artifact(
      artifact_dir + "/mac-virtualprobe-native-initial.json",
      native,
    )
    evidence.push(
      "- macOS semantic virtualprobe first-layout viewport: viewport=`520x720` probe.list=`\{geometry_text(frame)}` state_height=`\{num_field(state, "viewport_height")}` events=`\{num_field(state, "viewport_events")}` screenshot=`\{png_path}`",
    )

    // Dynamic resize evidence uses the real windowing path: AppleScript UI
    // scripting changes the NSWindow frame, AppKit sends windowDidResize, the
    // host publishes platform facts, and SwiftUI layout emits viewport facts.
    // There is no debug-only resize shortcut in this validation path.
    let initial_platform = field(client.cmd({ "cmd": "platform" }), "platform")
    let initial_window = mac_window_geometry(root, "virtualprobe-semantic")
    let chrome_height = num_field(initial_window, "h") -
      num_field(initial_platform, "viewport_height")
    require(
      close_enough(
        num_field(initial_window, "w"),
        num_field(initial_platform, "viewport_width"),
        0.5,
      ) &&
      chrome_height >= 0.0 &&
      chrome_height < 80.0,
      "unexpected macOS window/content geometry relationship: window=\{initial_window.stringify()} platform=\{initial_platform.stringify()}",
    )
    let initial_window_w = num_field(initial_window, "w").to_int()
    let initial_window_h = num_field(initial_window, "h").to_int()
    let resized_window_w = initial_window_w + 80
    let resized_window_h = initial_window_h - 120
    let expected_resized_width = resized_window_w.to_double()
    let expected_resized_height = resized_window_h.to_double() - chrome_height
    resize_mac_window(
      root, "virtualprobe-semantic", resized_window_w, resized_window_h,
    )
    let initial_viewport_events = num_field(state, "viewport_events")
    let mut resized_platform = initial_platform
    let mut resized_state = state
    let mut resized_ready = false
    for _ in 0..<50 {
      resized_platform = field(client.cmd({ "cmd": "platform" }), "platform")
      resized_state = field(client.cmd({ "cmd": "state" }), "state")
      if close_enough(
          num_field(resized_platform, "viewport_width"),
          expected_resized_width,
          1.0,
        ) &&
        close_enough(
          num_field(resized_platform, "viewport_height"),
          expected_resized_height,
          1.0,
        ) &&
        num_field(resized_state, "viewport_events") > initial_viewport_events {
        resized_ready = true
        break
      }
      @async.sleep(100)
    }
    require(
      resized_ready,
      "mac virtualprobe did not observe the AppleScript window resize: state=\{resized_state.stringify()} platform=\{resized_platform.stringify()}",
    )
    require_semantic_settle(client, "mac virtualprobe resized")
    let resized_native = client.cmd({ "cmd": "native_layout" })
    let resized_frame = find_frame(resized_native, "probe.list")
    require(
      close_enough(
        num_field(resized_state, "viewport_height"),
        num_field(resized_frame, "h"),
        1.0,
      ),
      "mac resized viewport fact diverged from native scroll geometry: state=\{resized_state.stringify()} frame=\{resized_frame.stringify()}",
    )
    require(
      close_enough(num_field(resized_frame, "w"), expected_resized_width, 1.0) &&
      close_enough(
        num_field(resized_frame, "y") + num_field(resized_frame, "h"),
        expected_resized_height,
        1.0,
      ),
      "mac resized probe.list does not fill the new content geometry: frame=\{resized_frame.stringify()} expected=\{expected_resized_width}x\{expected_resized_height}",
    )
    let resized_png = artifact_dir + "/mac-virtualprobe-resized.png"
    ignore(capture_png(client, resized_png, "mac-virtualprobe-resized-capture"))
    write_json_artifact(
      artifact_dir + "/mac-virtualprobe-state-resized.json",
      resized_state,
    )
    write_json_artifact(
      artifact_dir + "/mac-virtualprobe-native-resized.json",
      resized_native,
    )

    resize_mac_window(
      root, "virtualprobe-semantic", initial_window_w, initial_window_h,
    )
    let resized_viewport_events = num_field(resized_state, "viewport_events")
    let mut restored_platform = resized_platform
    let mut restored_state = resized_state
    let mut restore_ready = false
    for _ in 0..<50 {
      restored_platform = field(client.cmd({ "cmd": "platform" }), "platform")
      restored_state = field(client.cmd({ "cmd": "state" }), "state")
      if close_enough(
          num_field(restored_platform, "viewport_width"),
          num_field(initial_platform, "viewport_width"),
          1.0,
        ) &&
        close_enough(
          num_field(restored_platform, "viewport_height"),
          num_field(initial_platform, "viewport_height"),
          1.0,
        ) &&
        num_field(restored_state, "viewport_events") > resized_viewport_events {
        restore_ready = true
        break
      }
      @async.sleep(100)
    }
    require(
      restore_ready,
      "mac virtualprobe did not observe the original-window restore: state=\{restored_state.stringify()} platform=\{restored_platform.stringify()}",
    )
    require_semantic_settle(client, "mac virtualprobe resize restore")
    let restored_native = client.cmd({ "cmd": "native_layout" })
    let restored_frame = find_frame(restored_native, "probe.list")
    require(
      close_enough(
        num_field(restored_state, "viewport_height"),
        num_field(state, "viewport_height"),
        1.0,
      ) &&
      close_enough(
        num_field(restored_frame, "h"),
        num_field(frame, "h"),
        1.0,
      ),
      "mac viewport geometry did not restore: initial_state=\{state.stringify()} restored_state=\{restored_state.stringify()} initial_frame=\{frame.stringify()} restored_frame=\{restored_frame.stringify()}",
    )
    write_json_artifact(
      artifact_dir + "/mac-virtualprobe-state-restored.json",
      restored_state,
    )
    write_json_artifact(
      artifact_dir + "/mac-virtualprobe-native-restored.json",
      restored_native,
    )
    evidence.push(
      "- macOS semantic virtualprobe dynamic resize: mechanism=`AppleScript System Events AX window resize -> real NSWindow frame update` window_frame=`\{initial_window_w}x\{initial_window_h}->\{resized_window_w}x\{resized_window_h}->\{initial_window_w}x\{initial_window_h}` content_viewport=`\{num_field(initial_platform, "viewport_width")}x\{num_field(initial_platform, "viewport_height")}->\{num_field(resized_platform, "viewport_width")}x\{num_field(resized_platform, "viewport_height")}->\{num_field(restored_platform, "viewport_width")}x\{num_field(restored_platform, "viewport_height")}` state_height=`\{num_field(state, "viewport_height")}->\{num_field(resized_state, "viewport_height")}->\{num_field(restored_state, "viewport_height")}` native_h=`\{num_field(frame, "h")}->\{num_field(resized_frame, "h")}->\{num_field(restored_frame, "h")}` viewport_events=`\{initial_viewport_events}->\{resized_viewport_events}->\{num_field(restored_state, "viewport_events")}` screenshot=`\{resized_png}`",
    )
    println(
      "mac semantic virtualprobe passed: first=\{num_field(state, "viewport_height")} resized=\{num_field(resized_state, "viewport_height")} restored=\{num_field(restored_state, "viewport_height")} viewport_events=\{initial_viewport_events}->\{resized_viewport_events}->\{num_field(restored_state, "viewport_events")} resize_mechanism=applescript_window_frame",
    )
    process.cancel()
  })
}

///|
async fn validate_ios_snake(
  root : String,
  artifact_dir : String,
  evidence : Array[String],
) -> Unit {
  let udid = simulator_udid(root)
  let port = free_port()
  launch_ios_app(root, "snake", port, udid)
  defer @async.protect_from_cancel(() => terminate_ios_app(root, udid))
  let client = connect_agent(port)
  defer client.close()
  let platform = wait_ios_platform(client, "ios snake")
  require_semantic_settle(client, "ios snake")

  let scoped = field(
    client.cmd({ "cmd": "ui_tree", "test_id": "snake.board" }),
    "ui_tree",
  )
  let tree = array_field(scoped, "tree")
  require(tree.length() == 1, "ios snake.board scoped tree missing")
  require(
    string_field(tree[0], "kind") == "raster" &&
    string_field(tree[0], "role") == "image" &&
    string_field(tree[0], "label").contains("Snake board"),
    "ios snake.board lost raster semantics: \{tree[0].stringify()}",
  )

  let native = client.cmd({ "cmd": "native_layout" })
  let frame = find_frame(native, "snake.board")
  require(
    close_enough(num_field(frame, "w"), 375.0, 0.5) &&
    close_enough(num_field(frame, "h"), 375.0, 0.5),
    "ios snake.board native frame is not the authored square leaf: \{frame.stringify()}",
  )

  let png_path = artifact_dir + "/ios-snake.png"
  let bmp_path = artifact_dir + "/ios-snake.bmp"
  let capture = capture_png(client, png_path, "ios-snake-capture")
  convert_capture_to_bmp(png_path, bmp_path, root)
  let image = parse_sips32_bmp(@fs.read_binary(bmp_path))
  let scale = num_field(capture, "scale")
  let x_offset = num_field(platform, "safe_area_leading")
  let y_offset = num_field(platform, "safe_area_top")
  check_snake_sample(
    image, frame, scale, x_offset, y_offset, "head", 8, 8, 126, 231, 135,
  )
  check_snake_sample(
    image, frame, scale, x_offset, y_offset, "middle", 7, 8, 46, 160, 67,
  )
  check_snake_sample(
    image, frame, scale, x_offset, y_offset, "tail", 6, 8, 46, 160, 67,
  )
  check_snake_sample(
    image, frame, scale, x_offset, y_offset, "checker-even", 0, 0, 21, 27, 43,
  )
  check_snake_sample(
    image, frame, scale, x_offset, y_offset, "checker-odd", 1, 0, 18, 23, 37,
  )
  let line = "- iOS semantic snake simulator raster: udid=`\{udid}` viewport=`\{num_field(platform, "viewport_width")}x\{num_field(platform, "viewport_height")}` safe=(\{num_field(platform, "safe_area_top")},\{num_field(platform, "safe_area_bottom")},\{num_field(platform, "safe_area_leading")},\{num_field(platform, "safe_area_trailing")}) board=`\{geometry_text(frame)}` raster_pixels=`5/5` screenshot=`\{png_path}` bmp=`\{bmp_path}`"
  evidence.push(line)
  println(
    "ios semantic snake passed: viewport=\{num_field(platform, "viewport_width")}x\{num_field(platform, "viewport_height")} board=\{geometry_text(frame)} raster_pixels=5 screenshot=\{png_path}",
  )
}

///|
async fn validate_ios_virtualprobe(
  root : String,
  artifact_dir : String,
  evidence : Array[String],
) -> Unit {
  let udid = simulator_udid(root)
  require(
    set_ios_orientation(root, udid, "portrait"),
    "devicectl could not prepare the simulator in portrait orientation",
  )
  let port = free_port()
  launch_ios_app(root, "virtualprobe", port, udid)
  defer @async.protect_from_cancel(() => {
    ignore(set_ios_orientation(root, udid, "portrait"))
    terminate_ios_app(root, udid)
  })
  let client = connect_agent(port)
  defer client.close()
  let portrait_platform = wait_ios_platform(client, "ios virtualprobe portrait")
  require_semantic_settle(client, "ios virtualprobe portrait")

  let mut portrait_state = Json::empty_object()
  for _ in 0..<40 {
    portrait_state = field(client.cmd({ "cmd": "state" }), "state")
    if num_field(portrait_state, "viewport_events") >= 1.0 &&
      !close_enough(num_field(portrait_state, "viewport_height"), 480.0, 0.1) {
      break
    }
    @async.sleep(100)
  }
  require(
    string_field(portrait_state, "demo") == "virtualprobe",
    "unexpected ios virtualprobe state: \{portrait_state.stringify()}",
  )
  require(
    num_field(portrait_state, "viewport_events") >= 1.0,
    "ios virtualprobe never received a host viewport fact: \{portrait_state.stringify()}",
  )
  require(
    !close_enough(num_field(portrait_state, "viewport_height"), 480.0, 0.1),
    "ios virtualprobe still uses the pre-layout viewport estimate: \{portrait_state.stringify()}",
  )
  let portrait_native = client.cmd({ "cmd": "native_layout" })
  let portrait_frame = find_frame(portrait_native, "probe.list")
  require(
    num_field(portrait_frame, "h") > 0.0,
    "ios probe.list native frame missing: \{portrait_native.stringify()}",
  )
  require(
    close_enough(
      num_field(portrait_state, "viewport_height"),
      num_field(portrait_frame, "h"),
      1.0,
    ),
    "ios first-layout viewport fact diverged from native scroll geometry: state=\{portrait_state.stringify()} frame=\{portrait_frame.stringify()}",
  )
  require(
    close_enough(
      num_field(portrait_frame, "w"),
      safe_content_width(portrait_platform),
      1.0,
    ),
    "ios probe.list does not fill the safe content width: platform=\{portrait_platform.stringify()} frame=\{portrait_frame.stringify()}",
  )
  require(
    close_enough(
      num_field(portrait_frame, "y") + num_field(portrait_frame, "h"),
      safe_content_height(portrait_platform),
      1.0,
    ),
    "ios probe.list does not fill the remaining safe content height: platform=\{portrait_platform.stringify()} frame=\{portrait_frame.stringify()}",
  )
  let portrait_png = artifact_dir + "/ios-virtualprobe-portrait.png"
  ignore(capture_png(client, portrait_png, "ios-virtualprobe-portrait-capture"))

  let portrait_viewport_events = num_field(portrait_state, "viewport_events")
  let landscape_set = set_ios_orientation(root, udid, "landscapeLeft")
  let mut landscape_platform = portrait_platform
  let mut landscape_state = portrait_state
  let mut landscape_ready = false
  if landscape_set {
    for _ in 0..<50 {
      landscape_platform = field(client.cmd({ "cmd": "platform" }), "platform")
      landscape_state = field(client.cmd({ "cmd": "state" }), "state")
      if num_field(landscape_platform, "viewport_width") >
        num_field(landscape_platform, "viewport_height") &&
        num_field(landscape_state, "viewport_events") > portrait_viewport_events {
        landscape_ready = true
        break
      }
      @async.sleep(100)
    }
  }
  require_semantic_settle(client, "ios virtualprobe landscape")
  let landscape_native = client.cmd({ "cmd": "native_layout" })
  let landscape_frame = find_frame(landscape_native, "probe.list")
  let landscape_png = artifact_dir + "/ios-virtualprobe-landscape.png"
  ignore(
    capture_png(client, landscape_png, "ios-virtualprobe-landscape-capture"),
  )
  let landscape_viewport_events = num_field(landscape_state, "viewport_events")

  let restored = set_ios_orientation(root, udid, "portrait")
  let mut restored_platform = landscape_platform
  let mut restored_state = landscape_state
  let mut restore_ready = false
  if restored {
    for _ in 0..<50 {
      restored_platform = field(client.cmd({ "cmd": "platform" }), "platform")
      restored_state = field(client.cmd({ "cmd": "state" }), "state")
      if num_field(restored_platform, "viewport_width") <
        num_field(restored_platform, "viewport_height") &&
        num_field(restored_state, "viewport_events") > landscape_viewport_events {
        restore_ready = true
        break
      }
      @async.sleep(100)
    }
  }

  require(
    landscape_set, "devicectl could not rotate the simulator to landscape",
  )
  require(restored, "devicectl could not restore the simulator to portrait")
  require(
    landscape_ready,
    "ios virtualprobe did not observe the landscape viewport update: state=\{landscape_state.stringify()} platform=\{landscape_platform.stringify()}",
  )
  require(
    close_enough(
      num_field(landscape_platform, "viewport_width"),
      num_field(portrait_platform, "viewport_height"),
      1.0,
    ) &&
    close_enough(
      num_field(landscape_platform, "viewport_height"),
      num_field(portrait_platform, "viewport_width"),
      1.0,
    ),
    "ios rotation did not swap host viewport dimensions: portrait=\{portrait_platform.stringify()} landscape=\{landscape_platform.stringify()}",
  )
  require(
    close_enough(
      num_field(landscape_state, "viewport_height"),
      num_field(landscape_frame, "h"),
      1.0,
    ),
    "ios landscape viewport fact diverged from native scroll geometry: state=\{landscape_state.stringify()} frame=\{landscape_frame.stringify()}",
  )
  require(
    close_enough(
      num_field(landscape_frame, "w"),
      safe_content_width(landscape_platform),
      1.0,
    ) &&
    close_enough(
      num_field(landscape_frame, "y") + num_field(landscape_frame, "h"),
      safe_content_height(landscape_platform),
      1.0,
    ),
    "ios landscape probe.list does not fill safe content geometry: platform=\{landscape_platform.stringify()} frame=\{landscape_frame.stringify()}",
  )
  require(
    restore_ready,
    "ios virtualprobe did not observe the portrait restore: state=\{restored_state.stringify()} platform=\{restored_platform.stringify()}",
  )
  require(
    close_enough(
      num_field(restored_state, "viewport_height"),
      num_field(portrait_state, "viewport_height"),
      1.0,
    ),
    "ios viewport height did not return after rotation restore: portrait=\{portrait_state.stringify()} restored=\{restored_state.stringify()}",
  )

  evidence.push(
    "- iOS semantic virtualprobe first-layout viewport: udid=`\{udid}` viewport=`\{num_field(portrait_platform, "viewport_width")}x\{num_field(portrait_platform, "viewport_height")}` safe_content=`\{safe_content_width(portrait_platform)}x\{safe_content_height(portrait_platform)}` probe.list=`\{geometry_text(portrait_frame)}` state_height=`\{num_field(portrait_state, "viewport_height")}` events=`\{num_field(portrait_state, "viewport_events")}` screenshot=`\{portrait_png}`",
  )
  evidence.push(
    "- iOS semantic virtualprobe resize/update: landscape_viewport=`\{num_field(landscape_platform, "viewport_width")}x\{num_field(landscape_platform, "viewport_height")}` landscape_probe=`\{geometry_text(landscape_frame)}` landscape_state_height=`\{num_field(landscape_state, "viewport_height")}` restored_state_height=`\{num_field(restored_state, "viewport_height")}` viewport_events=`\{portrait_viewport_events}->\{landscape_viewport_events}->\{num_field(restored_state, "viewport_events")}` screenshot=`\{landscape_png}`",
  )
  println(
    "ios semantic virtualprobe passed: first_viewport=\{num_field(portrait_state, "viewport_height")} landscape_viewport=\{num_field(landscape_state, "viewport_height")} restored_viewport=\{num_field(restored_state, "viewport_height")} screenshots=\{portrait_png},\{landscape_png}",
  )
}

///|
async fn validate_ios_horizontal_geometry(
  root : String,
  artifact_dir : String,
  evidence : Array[String],
) -> Unit {
  let udid = simulator_udid(root)
  require(
    set_ios_orientation(root, udid, "portrait"),
    "devicectl could not prepare the simulator in portrait orientation",
  )
  let port = free_port()
  launch_ios_app(root, "applegeometry", port, udid)
  defer @async.protect_from_cancel(() => {
    ignore(set_ios_orientation(root, udid, "portrait"))
    terminate_ios_app(root, udid)
  })
  let client = connect_agent(port)
  defer client.close()
  let portrait_platform = wait_ios_platform(
    client, "ios applegeometry portrait",
  )
  require_semantic_settle(client, "ios applegeometry portrait")

  let mut portrait_state = Json::empty_object()
  for _ in 0..<40 {
    portrait_state = field(client.cmd({ "cmd": "state" }), "state")
    if num_field(portrait_state, "horizontal_viewport_events") >= 1.0 &&
      close_enough(
        num_field(portrait_state, "horizontal_viewport_height"),
        120.0,
        0.5,
      ) {
      break
    }
    @async.sleep(100)
  }
  require(
    string_field(portrait_state, "demo") == "applegeometry",
    "unexpected ios applegeometry state: \{portrait_state.stringify()}",
  )
  require(
    num_field(portrait_state, "horizontal_viewport_events") >= 1.0,
    "ios horizontal scroller never received a viewport fact: \{portrait_state.stringify()}",
  )
  let portrait_native = client.cmd({ "cmd": "native_layout" })
  let portrait_frame = find_frame(portrait_native, "applegeometry.strip")
  require(
    close_enough(num_field(portrait_frame, "h"), 120.0, 0.5) &&
    close_enough(
      num_field(portrait_state, "horizontal_viewport_height"),
      num_field(portrait_frame, "h"),
      0.5,
    ),
    "ios horizontal viewport fact is not the native cross-axis height: state=\{portrait_state.stringify()} frame=\{portrait_frame.stringify()}",
  )
  require(
    close_enough(
      num_field(portrait_frame, "w"),
      safe_content_width(portrait_platform),
      1.0,
    ),
    "ios horizontal strip does not fill portrait safe width: platform=\{portrait_platform.stringify()} frame=\{portrait_frame.stringify()}",
  )
  let portrait_png = artifact_dir + "/ios-applegeometry-portrait.png"
  ignore(
    capture_png(client, portrait_png, "ios-applegeometry-portrait-capture"),
  )
  let initial_viewport_events = num_field(
    portrait_state, "horizontal_viewport_events",
  )

  let landscape_set = set_ios_orientation(root, udid, "landscapeLeft")
  let mut landscape_platform = portrait_platform
  let mut landscape_frame = portrait_frame
  let mut landscape_observed = false
  if landscape_set {
    for _ in 0..<50 {
      landscape_platform = field(client.cmd({ "cmd": "platform" }), "platform")
      let native = client.cmd({ "cmd": "native_layout" })
      landscape_frame = find_frame(native, "applegeometry.strip")
      if num_field(landscape_platform, "viewport_width") >
        num_field(landscape_platform, "viewport_height") &&
        num_field(landscape_frame, "w") > num_field(portrait_frame, "w") + 100.0 {
        landscape_observed = true
        break
      }
      @async.sleep(100)
    }
  }
  require_semantic_settle(client, "ios applegeometry landscape")
  let landscape_state = field(client.cmd({ "cmd": "state" }), "state")
  let landscape_png = artifact_dir + "/ios-applegeometry-landscape.png"
  ignore(
    capture_png(client, landscape_png, "ios-applegeometry-landscape-capture"),
  )

  let restored = set_ios_orientation(root, udid, "portrait")
  let mut restored_platform = landscape_platform
  let mut restored_frame = landscape_frame
  let mut restore_observed = false
  if restored {
    for _ in 0..<50 {
      restored_platform = field(client.cmd({ "cmd": "platform" }), "platform")
      let native = client.cmd({ "cmd": "native_layout" })
      restored_frame = find_frame(native, "applegeometry.strip")
      if num_field(restored_platform, "viewport_width") <
        num_field(restored_platform, "viewport_height") &&
        close_enough(
          num_field(restored_frame, "w"),
          num_field(portrait_frame, "w"),
          1.0,
        ) {
        restore_observed = true
        break
      }
      @async.sleep(100)
    }
  }
  let restored_state = field(client.cmd({ "cmd": "state" }), "state")

  require(
    landscape_set, "devicectl could not rotate the simulator to landscape",
  )
  require(restored, "devicectl could not restore the simulator to portrait")
  require(
    landscape_observed,
    "ios horizontal strip did not observe the landscape resize: platform=\{landscape_platform.stringify()} frame=\{landscape_frame.stringify()}",
  )
  require(
    close_enough(num_field(landscape_frame, "h"), 120.0, 0.5) &&
    close_enough(
      num_field(landscape_state, "horizontal_viewport_height"),
      120.0,
      0.5,
    ),
    "ios horizontal viewport height changed during rotation: state=\{landscape_state.stringify()} frame=\{landscape_frame.stringify()}",
  )
  require(
    num_field(landscape_state, "horizontal_viewport_events") ==
    initial_viewport_events,
    "ios horizontal width resize incorrectly emitted a viewport-height fact: initial_events=\{initial_viewport_events} landscape=\{landscape_state.stringify()}",
  )
  require(
    close_enough(
      num_field(landscape_frame, "w"),
      safe_content_width(landscape_platform),
      1.0,
    ),
    "ios horizontal strip does not fill landscape safe width: platform=\{landscape_platform.stringify()} frame=\{landscape_frame.stringify()}",
  )
  require(
    restore_observed,
    "ios horizontal strip did not observe the portrait restore: platform=\{restored_platform.stringify()} frame=\{restored_frame.stringify()}",
  )
  require(
    num_field(restored_state, "horizontal_viewport_events") ==
    initial_viewport_events,
    "ios horizontal rotation restore incorrectly emitted a viewport-height fact: restored=\{restored_state.stringify()}",
  )

  evidence.push(
    "- iOS semantic horizontal-scroll cross-axis viewport: udid=`\{udid}` portrait_strip=`\{geometry_text(portrait_frame)}` landscape_strip=`\{geometry_text(landscape_frame)}` viewport_fact=`\{num_field(landscape_state, "horizontal_viewport_height")}` viewport_events_constant=`\{initial_viewport_events}->\{num_field(landscape_state, "horizontal_viewport_events")}->\{num_field(restored_state, "horizontal_viewport_events")}` screenshots=`\{portrait_png},\{landscape_png}`",
  )
  println(
    "ios horizontal geometry passed: strip_width=\{num_field(portrait_frame, "w")}->\{num_field(landscape_frame, "w")}->\{num_field(restored_frame, "w")} viewport_fact=\{num_field(landscape_state, "horizontal_viewport_height")} events=\{num_field(restored_state, "horizontal_viewport_events")}",
  )
}

///|
async fn validate_mac_controlled_input(
  root : String,
  artifact_dir : String,
  evidence : Array[String],
) -> Unit {
  let binary = root + "/dist/mac/reminder-semantic"
  require(@fs.exists(binary), "missing \{binary}; build it first")
  let width = 520
  let height = 720
  let port = free_port()
  @async.with_task_group(group => {
    let process = @process.spawn(
      group,
      binary,
      [],
      extra_env=mac_env(port, width, height),
      cwd=root,
      stdout=Discard,
      stderr=Discard,
      no_wait=true,
    )
    let client = connect_agent(port)
    defer client.close()
    require_platform(client, 520.0, 720.0, "mac reminder controlled input")
    require_semantic_settle(client, "mac reminder controlled input initial")

    let initial_state = field(client.cmd({ "cmd": "state" }), "state")
    require(
      string_field(initial_state, "demo") == "reminder" &&
      num_field(initial_state, "draft_len") == 0.0,
      "unexpected initial reminder state: \{initial_state.stringify()}",
    )
    let initial_reminders = num_field(initial_state, "reminders").to_int()
    write_json_artifact(
      artifact_dir + "/mac-reminder-input-state-initial.json",
      initial_state,
    )

    let initial_native = client.cmd({ "cmd": "native_layout" })
    let input_frame = find_frame(initial_native, "reminder.composer.input")
    require(
      num_field(input_frame, "w") > 0.0 &&
      num_field(input_frame, "h") > 0.0,
      "reminder composer input native frame missing: \{initial_native.stringify()}",
    )
    let platform = field(client.cmd({ "cmd": "platform" }), "platform")
    let window = mac_window_geometry(root, "reminder-semantic")
    let chrome_height = num_field(window, "h") -
      num_field(platform, "viewport_height")
    require(
      chrome_height >= 0.0 && chrome_height < 80.0,
      "unexpected reminder window/content geometry relationship: window=\{window.stringify()} platform=\{platform.stringify()}",
    )
    let click_x = num_field(window, "x") +
      num_field(input_frame, "x") +
      num_field(input_frame, "w") / 2.0
    let click_y = num_field(window, "y") +
      chrome_height +
      num_field(input_frame, "y") +
      num_field(input_frame, "h") / 2.0
    let click_helper = ensure_mac_click_helper(root, artifact_dir)
    run_ok(
      "osascript",
      [
        "-e",
        "tell application \"System Events\" to set frontmost of process \"reminder-semantic\" to true",
      ],
      root,
    )
    @async.sleep(150)
    run_ok(
      click_helper,
      [click_x.to_int().to_string(), click_y.to_int().to_string()],
      root,
    )
    @async.sleep(150)

    // Paste is still real host input here: the key events go to the focused
    // native NSTextField through the macOS keyboard/input pipeline. Paste is
    // deliberately used instead of literal ASCII key events because this host
    // account has a Chinese IME input source active; raw ASCII keystrokes are
    // legitimately consumed as marked text rather than committed input.
    set_mac_clipboard(root, "orbit")
    mac_key_code(root, "key code 9 using command down")
    let typed_tree = wait_controlled_text(
      client, "orbit", "mac reminder real paste",
    )
    ignore(wait_reminder_model(client, 5, initial_reminders, "mac reminder typed model"))
    let native_typed = mac_text_field_value(root, "reminder-semantic")
    require(
      native_typed == "orbit",
      "native macOS text field does not contain the typed controlled value: `\{native_typed}`",
    )
    write_json_artifact(
      artifact_dir + "/mac-reminder-input-tree-typed.json",
      typed_tree,
    )

    // Paste one more character and press Return in the same automation burst.
    // The reset therefore races a just-emitted native echo instead of being a
    // trivial quiescent-field clear. The expected causal outcome is that the
    // app's authoritative empty value wins and the stale/pending echo does not
    // reappear in the native control.
    set_mac_clipboard(root, "x")
    mac_paste_then_return(root)
    let reset_state = wait_reminder_model(
      client, 0, initial_reminders + 1, "mac reminder authoritative reset",
    )
    let reset_tree = wait_controlled_text(
      client, "", "mac reminder authoritative reset",
    )
    require_semantic_settle(client, "mac reminder controlled input reset")
    let native_reset = mac_text_field_value(root, "reminder-semantic")
    require(
      native_reset == "",
      "authoritative reset did not win in the native macOS text field: `\{native_reset}`",
    )
    write_json_artifact(
      artifact_dir + "/mac-reminder-input-state-reset.json",
      reset_state,
    )
    write_json_artifact(
      artifact_dir + "/mac-reminder-input-tree-reset.json",
      reset_tree,
    )
    let png_path = artifact_dir + "/mac-reminder-controlled-input.png"
    ignore(capture_png(client, png_path, "mac-reminder-controlled-input-capture"))
    evidence.push(
      "- macOS semantic reminder controlled input: input=`real synthesized host input: CGEvent mouse click + System Events Cmd+V/Return into native NSTextField; no debug ui_input` typed=`orbit` native_typed=`\{native_typed}` reset_race=`paste x + Return in one burst` final_native=`empty` reminders=`\{initial_reminders}->\{num_field(reset_state, "reminders")}` draft_len=`5->0` screenshot=`\{png_path}`",
    )
    println(
      "mac controlled input passed: real_paste=orbit native_typed=\{native_typed} reset=native_empty reminders=\{initial_reminders}->\{num_field(reset_state, "reminders")} input_path=cgevent_click_plus_system_events_keyboard",
    )
    process.cancel()
  })
}

///|
async fn validate_ios_music(
  root : String,
  artifact_dir : String,
  evidence : Array[String],
) -> Unit {
  let udid = simulator_udid(root)
  require(
    set_ios_orientation(root, udid, "portrait"),
    "devicectl could not prepare the simulator in portrait orientation",
  )
  let port = free_port()
  launch_ios_app(root, "music", port, udid)
  defer @async.protect_from_cancel(() => {
    ignore(set_ios_orientation(root, udid, "portrait"))
    terminate_ios_app(root, udid)
  })
  let client = connect_agent(port)
  defer client.close()
  ignore(wait_ios_platform(client, "ios music"))
  require_semantic_settle(client, "ios music initial")

  let mut initial_state = Json::empty_object()
  for _ in 0..<40 {
    initial_state = field(client.cmd({ "cmd": "state" }), "state")
    if string_field(initial_state, "demo") == "music" &&
      !close_enough(
        num_field(initial_state, "playlist_viewport_height"),
        480.0,
        0.1,
      ) {
      break
    }
    @async.sleep(100)
  }
  require(
    string_field(initial_state, "demo") == "music",
    "unexpected ios music state: \{initial_state.stringify()}",
  )
  let track_count = num_field(initial_state, "tracks").to_int()
  require(
    track_count >= 100,
    "ios music fixture lost its large library: \{initial_state.stringify()}",
  )
  write_json_artifact(
    artifact_dir + "/ios-music-state-initial.json",
    initial_state,
  )

  let initial_native = client.cmd({ "cmd": "native_layout" })
  write_json_artifact(
    artifact_dir + "/ios-music-native-initial.json",
    initial_native,
  )
  let playlist_frame = find_frame(initial_native, "music.playlist.scroll")
  require(
    num_field(playlist_frame, "w") > 0.0 &&
    num_field(playlist_frame, "h") > 0.0,
    "ios music playlist native frame missing: \{initial_native.stringify()}",
  )
  require(
    close_enough(
      num_field(initial_state, "playlist_viewport_height"),
      num_field(playlist_frame, "h"),
      1.0,
    ),
    "ios music playlist viewport fact diverged from native scroll geometry: state=\{initial_state.stringify()} frame=\{playlist_frame.stringify()}",
  )

  let initial_tree = client.cmd({ "cmd": "ui_tree", "test_id": "music.playlist" })
  write_json_artifact(
    artifact_dir + "/ios-music-tree-initial.json",
    initial_tree,
  )
  let initial_ids = tree_test_ids(initial_tree, "music.track.")
  require(
    initial_ids.length() > 0,
    "ios music playlist materialized no rows initially",
  )
  require(
    initial_ids.length() < 45 && initial_ids.length() < track_count,
    "ios music playlist is not bounded/materializing too much of the library: rows=\{initial_ids.length()} tracks=\{track_count}",
  )
  require(
    contains_string(initial_ids, "music.track.0"),
    "ios initial music playlist window does not contain row zero",
  )
  let initial_native_ids = native_test_ids(initial_native, "music.track.")
  require(
    same_string_set(initial_ids, initial_native_ids),
    "ios initial semantic/native materialized row sets diverged: semantic=\{initial_ids.length()} native=\{initial_native_ids.length()}",
  )
  require_native_fixed_pitch_rows(
    initial_native, initial_ids, playlist_frame, "ios initial music",
  )

  let mbm_version = mobilebuildmcp_available(root)
  let use_real_touch = mbm_version != ""
  let input_kind = if use_real_touch {
    "real_touch_mobilebuildmcp"
  } else {
    "semantic_ui_scroll"
  }
  let input_detail = if use_real_touch {
    "real synthesized touch input via mobilebuildmcp " +
    mbm_version +
    " ui-automation snapshot-ui/swipe (AXe backend) into the booted iOS simulator; no debug ui_scroll"
  } else {
    "semantic debug ui_scroll only; mobilebuildmcp CLI unavailable, so no real touch injection"
  }
  let target_offset = 500.0
  let mut after_state = Json::empty_object()
  if use_real_touch {
    let snapshot = mobilebuildmcp_json(
      root,
      [
        "ui-automation", "snapshot-ui", "--simulator-id", udid, "--output", "json",
        "--verbose",
      ],
      "ios music runtime snapshot",
    )
    write_json_artifact(
      artifact_dir + "/ios-music-runtime-snapshot.json",
      snapshot,
    )
    let swipe_ref = find_playlist_swipe_ref(snapshot, playlist_frame)
    require(
      swipe_ref != "",
      "mobilebuildmcp runtime snapshot did not expose a playlist swipe reference",
    )
    let swipe = mobilebuildmcp_json(
      root,
      [
        "ui-automation", "swipe", "--simulator-id", udid, "--within-element-ref",
        swipe_ref, "--direction", "up", "--distance", "0.55", "--output", "json",
      ],
      "ios music real playlist swipe",
    )
    write_json_artifact(artifact_dir + "/ios-music-real-swipe.json", swipe)
    let action = field(field(swipe, "data"), "action")
    require(
      string_field(action, "type") == "swipe" &&
      string_field(action, "direction") == "up",
      "mobilebuildmcp did not report the expected playlist swipe action: \{swipe.stringify()}",
    )
    after_state = wait_music_real_scroll(client, "ios music real touch scroll")
  } else {
    ignore(
      client.cmd({
        "cmd": "ui_scroll",
        "test_id": "music.playlist.scroll",
        "offset": target_offset,
      }),
    )
    require_semantic_settle(client, "ios music semantic scroll")
    after_state = field(client.cmd({ "cmd": "state" }), "state")
  }
  require_semantic_settle(client, "ios music post-scroll")
  after_state = field(client.cmd({ "cmd": "state" }), "state")
  write_json_artifact(
    artifact_dir + "/ios-music-state-after-scroll.json",
    after_state,
  )
  let after_offset = num_field(after_state, "playlist_scroll_offset")
  if use_real_touch {
    require(
      after_offset >= 300.0,
      "ios music real touch swipe did not scroll the native playlist: \{after_state.stringify()}",
    )
  } else {
    require(
      close_enough(after_offset, target_offset, 0.1),
      "ios music semantic scroll intent did not update playlist readback state: \{after_state.stringify()}",
    )
  }
  let after_tree = client.cmd({ "cmd": "ui_tree", "test_id": "music.playlist" })
  write_json_artifact(
    artifact_dir + "/ios-music-tree-after-scroll.json",
    after_tree,
  )
  let after_ids = tree_test_ids(after_tree, "music.track.")
  require(
    after_ids.length() > 0 && after_ids.length() < 45,
    "ios music playlist lost bounded materialization after scroll: rows=\{after_ids.length()} input=\{input_kind}",
  )
  require(
    !contains_string(after_ids, "music.track.0"),
    "ios music playlist window did not move after scroll; row zero is still materialized (input=\{input_kind})",
  )
  let (first_after_index, last_after_index) = music_index_bounds(after_ids)
  require(
    first_after_index > 0 && last_after_index >= first_after_index,
    "ios music post-scroll row window has invalid indexes: first=\{first_after_index} last=\{last_after_index} input=\{input_kind}",
  )
  if !use_real_touch {
    require(
      contains_string(after_ids, "music.track.8"),
      "ios music semantic playlist window does not contain the expected first overscan row after offset 500",
    )
  }
  let after_native = client.cmd({ "cmd": "native_layout" })
  write_json_artifact(
    artifact_dir + "/ios-music-native-after-scroll.json",
    after_native,
  )
  let after_native_ids = native_test_ids(after_native, "music.track.")
  require(
    same_string_set(after_ids, after_native_ids),
    "ios post-scroll semantic/native materialized row sets diverged: semantic=\{after_ids.length()} native=\{after_native_ids.length()} input=\{input_kind}",
  )
  let after_playlist_frame = find_frame(after_native, "music.playlist.scroll")
  require(
    close_enough(
      num_field(after_state, "playlist_viewport_height"),
      num_field(after_playlist_frame, "h"),
      1.0,
    ),
    "ios post-scroll playlist viewport fact diverged from native scroll geometry: state=\{after_state.stringify()} frame=\{after_playlist_frame.stringify()}",
  )
  require_native_fixed_pitch_rows(
    after_native, after_ids, after_playlist_frame, "ios post-scroll music",
  )
  let png_path = artifact_dir + "/ios-music.png"
  ignore(capture_png(client, png_path, "ios-music-capture"))
  evidence.push(
    "- iOS semantic music fixed-pitch playlist: input=`\{input_detail}` udid=`\{udid}` tracks=`\{track_count}` rows=`\{initial_ids.length()}->\{after_ids.length()}` window=`row0->row\{first_after_index}+` viewport=`\{num_field(initial_state, "playlist_viewport_height")}/native_h=\{num_field(playlist_frame, "h")}` offset=`\{after_offset}` semantic_native_rows=`exact-set` pitch=`50pt` screenshot=`\{png_path}`",
  )
  println(
    "ios semantic music passed: tracks=\{track_count} rows=\{initial_ids.length()}->\{after_ids.length()} native_sets=exact viewport=\{num_field(after_state, "playlist_viewport_height")}/native_h=\{num_field(after_playlist_frame, "h")} offset=\{after_offset} input=\{input_kind} screenshot=\{png_path}",
  )

}

///|
async fn write_evidence(
  artifact_dir : String,
  evidence : Array[String],
) -> Unit {
  let md = StringBuilder()
  md.write_string("# Apple host validation evidence\n\n")
  md.write_string(
    "Generated by `moon run -q --target native scripts/cmd/host_validate`.\n\n",
  )
  for line in evidence {
    md.write_string(line + "\n")
  }
  @fs.write_text(
    artifact_dir + "/apple-evidence.md",
    md.to_string(),
    create_mode=@fs.CreateMode::CreateOrTruncate,
  )
}

///|
async fn main {
  let root = @env.current_dir().unwrap_or(".")
  require(
    @fs.exists(root + "/core") && @fs.exists(root + "/hosts"),
    "run from the dengui repository root",
  )
  let artifact_dir = root + "/dist/host-validation"
  @fs.mkdir(artifact_dir, recursive=true, allow_existing=true)
  let evidence = []
  validate_mac_snake(root, artifact_dir, evidence)
  validate_mac_virtualprobe(root, artifact_dir, evidence)
  validate_mac_controlled_input(root, artifact_dir, evidence)
  validate_ios_snake(root, artifact_dir, evidence)
  validate_ios_virtualprobe(root, artifact_dir, evidence)
  validate_ios_horizontal_geometry(root, artifact_dir, evidence)
  validate_ios_music(root, artifact_dir, evidence)
  write_evidence(artifact_dir, evidence)
  println(
    "host validation passed: mac/ios raster + viewport/resize + horizontal geometry + controlled input + music row-window validation",
  )
}
