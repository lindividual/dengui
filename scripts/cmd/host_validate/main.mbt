///|
using @lib {
  type AgentClient,
  require,
  field,
  bool_field,
  num_field,
  string_field,
  array_field,
  connect_agent,
  free_port,
  run_capture,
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
    evidence.push(
      "- macOS semantic virtualprobe first-layout viewport: viewport=`520x720` probe.list=`\{geometry_text(frame)}` state_height=`\{num_field(state, "viewport_height")}` events=`\{num_field(state, "viewport_events")}` screenshot=`\{png_path}`",
    )
    println(
      "mac semantic virtualprobe passed: viewport_fact=\{num_field(state, "viewport_height")} native_h=\{num_field(frame, "h")} viewport_events=\{num_field(state, "viewport_events")} screenshot=\{png_path}",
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
  validate_ios_snake(root, artifact_dir, evidence)
  validate_ios_virtualprobe(root, artifact_dir, evidence)
  validate_ios_horizontal_geometry(root, artifact_dir, evidence)
  write_evidence(artifact_dir, evidence)
  println(
    "host validation passed: mac/ios semantic snake raster + virtualprobe viewport/resize + horizontal cross-axis geometry",
  )
}
