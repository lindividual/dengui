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
async fn validate_mac_snake(root : String, artifact_dir : String) -> Unit {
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
    println(
      "mac semantic virtualprobe passed: viewport_fact=\{num_field(state, "viewport_height")} native_h=\{num_field(frame, "h")} viewport_events=\{num_field(state, "viewport_events")} screenshot=\{png_path}",
    )
    process.cancel()
  })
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
  validate_mac_snake(root, artifact_dir)
  validate_mac_virtualprobe(root, artifact_dir)
  println(
    "host validation passed: mac-semantic snake raster + virtualprobe viewport",
  )
}
