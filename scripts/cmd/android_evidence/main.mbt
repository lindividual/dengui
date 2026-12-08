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
fn min_double(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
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
async fn write_json_artifact(path : String, json : Json) -> Unit {
  @fs.write_text(
    path,
    json.stringify() + "\n",
    create_mode=@fs.CreateMode::CreateOrTruncate,
  )
}

///|
async fn write_text_artifact(path : String, text : String) -> Unit {
  @fs.write_text(path, text, create_mode=@fs.CreateMode::CreateOrTruncate)
}

///|
async fn read_state(client : AgentClient) -> Json {
  field(client.cmd({ "cmd": "state" }), "state")
}

///|
async fn require_semantic_settle(
  client : AgentClient,
  context : String,
) -> Unit {
  let settle = client.cmd({ "cmd": "wait_settle", "timeout_ms": 4000 })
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
async fn connect_android_agent(
  adb : String,
  root : String,
  port : Int32,
) -> AgentClient {
  let first : AgentClient? = try
    Some(connect_agent(port, timeout_ms=6000))
  catch {
    _ => None
  } noraise {
    client => client
  }
  match first {
    Some(client) => client
    None => {
      run_ok(adb, ["forward", "tcp:\{port}", "tcp:9879"], root)
      connect_agent(port, timeout_ms=10000)
    }
  }
}

///|
async fn require_android_platform(
  client : AgentClient,
  context : String,
) -> Json {
  let mut platform = field(client.cmd({ "cmd": "platform" }), "platform")
  for _ in 0..<10 {
    if string_field(platform, "os") != "android" {
      @async.sleep(150)
      platform = field(client.cmd({ "cmd": "platform" }), "platform")
    }
  }
  require(
    string_field(platform, "os") == "android" &&
    string_field(platform, "backend") == "semantic" &&
    string_field(platform, "host") == "android-compose",
    "\{context} platform/backend mismatch: \{platform.stringify()}",
  )
  platform
}

///|
fn platform_scale(platform : Json) -> Double {
  num_field(field(platform, "screen"), "scale")
}

///|
fn physical_text(value : Double, scale : Double) -> String {
  (value * scale + 0.5).to_int().to_string()
}

///|
async fn swipe_logical(
  adb : String,
  root : String,
  scale : Double,
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  duration_ms : Int32,
) -> Unit {
  run_ok(
    adb,
    [
      "shell",
      "input",
      "swipe",
      physical_text(x1, scale),
      physical_text(y1, scale),
      physical_text(x2, scale),
      physical_text(y2, scale),
      duration_ms.to_string(),
    ],
    root,
  )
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
async fn capture_debug_png(
  client : AgentClient,
  adb : String,
  root : String,
  artifact_dir : String,
  name : String,
) -> Json {
  let response = client.cmd({
    "cmd": "screenshot",
    "request_id": "android-\{name}-capture",
  })
  write_json_artifact(artifact_dir + "/" + name + "-capture.json", response)
  let capture = field(response, "capture")
  require(
    num_field(capture, "width") > 0.0 &&
    num_field(capture, "height") > 0.0 &&
    num_field(capture, "scale") > 0.0,
    "\{name} capture has invalid geometry: \{response.stringify()}",
  )
  let device_path = string_field(capture, "path")
  require(device_path != "", "\{name} capture did not report a device path")
  let png_path = artifact_dir + "/" + name + "-view.png"
  run_ok(adb, ["pull", device_path, png_path], root)
  require(@fs.exists(png_path), "pulled capture missing: \{png_path}")
  convert_capture_to_bmp(
    png_path,
    artifact_dir + "/" + name + "-view.bmp",
    root,
  )
  capture
}

///|
async fn capture_adb_screencap(
  adb : String,
  root : String,
  artifact_dir : String,
  name : String,
) -> Unit {
  let result = @process.run(
    adb,
    ["exec-out", "screencap", "-p"],
    stdout=Collect,
    stderr=Collect,
    cwd=root,
    accepted_exit_code=code => code == 0,
  )
  let bytes = result.stdout_binary()
  require(
    bytes.length() > 1000,
    "adb screencap returned too little data: \{bytes.length()} bytes",
  )
  let png_path = artifact_dir + "/" + name + "-screencap.png"
  @fs.write_binary(
    png_path,
    bytes,
    create_mode=@fs.CreateMode::CreateOrTruncate,
  )
  convert_capture_to_bmp(
    png_path,
    artifact_dir + "/" + name + "-screencap.bmp",
    root,
  )
}

///|
priv struct BmpImage {
  bytes : Bytes
  width : Int32
  height : Int32
  data_offset : Int32
  top_down : Bool
}

///|
fn byte_at(bytes : Bytes, offset : Int32) -> Int32 {
  bytes[offset].to_int()
}

///|
fn u32le(bytes : Bytes, offset : Int32) -> Int64 {
  byte_at(bytes, offset).to_int64() +
  byte_at(bytes, offset + 1).to_int64() * 256L +
  byte_at(bytes, offset + 2).to_int64() * 65536L +
  byte_at(bytes, offset + 3).to_int64() * 16777216L
}

///|
fn i32le(bytes : Bytes, offset : Int32) -> Int32 {
  let unsigned = u32le(bytes, offset)
  let signed = if unsigned >= 2147483648L {
    unsigned - 4294967296L
  } else {
    unsigned
  }
  signed.to_int()
}

///|
fn expect_bytes(
  bytes : Bytes,
  offset : Int32,
  expected : Array[Int32],
  label : String,
) -> Unit raise {
  for i, value in expected {
    require(
      byte_at(bytes, offset + i) == value,
      "unexpected BMP \{label} at byte \{offset + i}",
    )
  }
}

///|
fn parse_sips32_bmp(bytes : Bytes) -> BmpImage raise {
  require(bytes.length() >= 138, "BMP capture is too small")
  require(byte_at(bytes, 0) == 66, "BMP capture missing B signature")
  require(byte_at(bytes, 1) == 77, "BMP capture missing M signature")
  let data_offset = u32le(bytes, 10).to_int()
  let dib_size = u32le(bytes, 14).to_int()
  require(dib_size >= 108, "BMP capture lacks bitfield masks")
  let width = i32le(bytes, 18)
  let signed_height = i32le(bytes, 22)
  let top_down = signed_height < 0
  let height = if top_down { -signed_height } else { signed_height }
  require(width > 0 && height > 0, "BMP capture has empty dimensions")
  require(
    byte_at(bytes, 26) == 1 && byte_at(bytes, 27) == 0,
    "BMP planes must be 1",
  )
  require(
    byte_at(bytes, 28) == 32 && byte_at(bytes, 29) == 0,
    "BMP capture must be 32-bit",
  )
  require(u32le(bytes, 30) == 3L, "BMP capture must use bitfields")
  expect_bytes(bytes, 54, [0, 0, 255, 0], "red mask")
  expect_bytes(bytes, 58, [0, 255, 0, 0], "green mask")
  expect_bytes(bytes, 62, [255, 0, 0, 0], "blue mask")
  expect_bytes(bytes, 66, [0, 0, 0, 255], "alpha mask")
  let needed = data_offset.to_int64() +
    width.to_int64() * height.to_int64() * 4L
  require(
    bytes.length().to_int64() >= needed,
    "BMP capture is truncated: length=\{bytes.length()} needed=\{needed}",
  )
  { bytes, width, height, data_offset, top_down, }
}

///|
fn pixel_rgb(
  image : BmpImage,
  x : Int32,
  y : Int32,
) -> (Int32, Int32, Int32) raise {
  require(
    x >= 0 && x < image.width && y >= 0 && y < image.height,
    "pixel sample out of bounds: x=\{x} y=\{y} width=\{image.width} height=\{image.height}",
  )
  let row = if image.top_down { y } else { image.height - 1 - y }
  let offset = image.data_offset + row * image.width * 4 + x * 4
  (
    byte_at(image.bytes, offset + 2),
    byte_at(image.bytes, offset + 1),
    byte_at(image.bytes, offset),
  )
}

///|
fn check_snake_sample(
  image : BmpImage,
  frame : Json,
  scale : Double,
  source : String,
  name : String,
  cell_x : Int32,
  cell_y : Int32,
  expected_r : Int32,
  expected_g : Int32,
  expected_b : Int32,
) -> Unit raise {
  let viewport = 375.0
  let frame_w = num_field(frame, "w")
  let frame_h = num_field(frame, "h")
  let factor = min_double(frame_w / viewport, frame_h / viewport)
  let painted_w = viewport * factor
  let painted_h = viewport * factor
  let x_offset = (frame_w - painted_w) / 2.0
  let y_offset = (frame_h - painted_h) / 2.0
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
    "snake \{source} raster pixel \{name} mismatch: actual=(\{actual_r},\{actual_g},\{actual_b}) expected=(\{expected_r},\{expected_g},\{expected_b}) logical=(\{logical_x},\{logical_y}) pixel=(\{pixel_x},\{pixel_y})",
  )
}

///|
fn check_snake_pixels(
  image : BmpImage,
  frame : Json,
  scale : Double,
  source : String,
) -> Unit raise {
  check_snake_sample(image, frame, scale, source, "head", 8, 8, 126, 231, 135)
  check_snake_sample(image, frame, scale, source, "middle", 7, 8, 46, 160, 67)
  check_snake_sample(image, frame, scale, source, "tail", 6, 8, 46, 160, 67)
  check_snake_sample(
    image, frame, scale, source, "checker-even", 0, 0, 21, 27, 43,
  )
  check_snake_sample(
    image, frame, scale, source, "checker-odd", 1, 0, 18, 23, 37,
  )
}

///|
async fn validate_snake(root : String, artifact_dir : String) -> Unit {
  let port = free_port()
  let adb = launch_android_demo(root, "snake", port)
  defer @async.protect_from_cancel(() => stop_android_demo(adb, root))
  let client = connect_android_agent(adb, root, port)
  defer client.close()
  let platform = require_android_platform(client, "android snake")
  require_semantic_settle(client, "android snake")

  let state_response = client.cmd({ "cmd": "state" })
  write_json_artifact(artifact_dir + "/snake-state.json", state_response)
  require(
    string_field(field(state_response, "state"), "demo") == "snake",
    "unexpected snake state: \{state_response.stringify()}",
  )
  let scoped_response = client.cmd({
    "cmd": "ui_tree",
    "test_id": "snake.board",
  })
  write_json_artifact(artifact_dir + "/snake-ui-tree.json", scoped_response)
  let tree = array_field(field(scoped_response, "ui_tree"), "tree")
  require(tree.length() == 1, "snake.board scoped tree missing")
  require(
    string_field(tree[0], "kind") == "raster" &&
    string_field(tree[0], "role") == "image" &&
    string_field(tree[0], "label").contains("Snake board"),
    "snake.board lost raster semantics: \{tree[0].stringify()}",
  )

  let native = client.cmd({ "cmd": "native_layout" })
  write_json_artifact(artifact_dir + "/snake-native-layout.json", native)
  let frame = find_frame(native, "snake.board")
  require(
    num_field(frame, "w") > 0.0 && num_field(frame, "h") > 0.0,
    "snake.board native frame missing: \{native.stringify()}",
  )
  require(
    close_enough(num_field(frame, "w") / num_field(frame, "h"), 1.0, 0.08),
    "snake.board native frame is not approximately square: \{frame.stringify()}",
  )

  let capture = capture_debug_png(client, adb, root, artifact_dir, "snake")
  let view_image = parse_sips32_bmp(
    @fs.read_binary(artifact_dir + "/snake-view.bmp"),
  )
  check_snake_pixels(
    view_image,
    frame,
    num_field(capture, "scale"),
    "view-capture",
  )

  capture_adb_screencap(adb, root, artifact_dir, "snake")
  let screen_image = parse_sips32_bmp(
    @fs.read_binary(artifact_dir + "/snake-screencap.bmp"),
  )
  check_snake_pixels(
    screen_image,
    frame,
    platform_scale(platform),
    "adb-screencap",
  )
  println(
    "android snake passed: raster semantic leaf, native frame=(\{num_field(frame, "x")},\{num_field(frame, "y")},\{num_field(frame, "w")},\{num_field(frame, "h")}), pixels=5 view + 5 screencap, artifacts=\{artifact_dir}",
  )
}

///|
async fn validate_virtualprobe(root : String, artifact_dir : String) -> Unit {
  let port = free_port()
  let adb = launch_android_demo(root, "virtualprobe", port)
  defer @async.protect_from_cancel(() => stop_android_demo(adb, root))
  let client = connect_android_agent(adb, root, port)
  defer client.close()
  let platform = require_android_platform(client, "android virtualprobe")
  require_semantic_settle(client, "android virtualprobe initial")

  let initial_response = client.cmd({ "cmd": "state" })
  write_json_artifact(
    artifact_dir + "/virtualprobe-state-initial.json",
    initial_response,
  )
  let initial_state = field(initial_response, "state")
  require(
    string_field(initial_state, "demo") == "virtualprobe",
    "unexpected virtualprobe state: \{initial_state.stringify()}",
  )
  require(
    num_field(initial_state, "viewport_events") >= 1.0,
    "virtualprobe never received a vertical host viewport fact: \{initial_state.stringify()}",
  )
  require(
    !close_enough(num_field(initial_state, "viewport_height"), 480.0, 0.1),
    "virtualprobe still uses the pre-layout vertical estimate: \{initial_state.stringify()}",
  )
  let initial_native = client.cmd({ "cmd": "native_layout" })
  write_json_artifact(
    artifact_dir + "/virtualprobe-native-initial.json",
    initial_native,
  )
  let list_frame = find_frame(initial_native, "probe.list")
  require(
    num_field(list_frame, "h") > 0.0,
    "probe.list native frame missing: \{initial_native.stringify()}",
  )
  require(
    close_enough(
      num_field(initial_state, "viewport_height"),
      num_field(list_frame, "h"),
      1.0,
    ),
    "vertical first-layout viewport fact diverged from native scroll geometry: state=\{initial_state.stringify()} frame=\{list_frame.stringify()}",
  )

  let horizontal_frame = find_frame(initial_native, "probe.horizontal")
  require(
    num_field(horizontal_frame, "w") > 0.0 &&
    num_field(horizontal_frame, "h") > 0.0,
    "probe.horizontal native frame missing: \{initial_native.stringify()}",
  )
  require(
    num_field(initial_state, "horizontal_viewport_events") >= 1.0,
    "virtualprobe never received a horizontal host viewport fact: \{initial_state.stringify()}",
  )
  require(
    close_enough(
      num_field(initial_state, "horizontal_viewport_height"),
      num_field(horizontal_frame, "h"),
      1.0,
    ),
    "horizontal viewport fact diverged from cross-axis height: state=\{initial_state.stringify()} frame=\{horizontal_frame.stringify()}",
  )
  require(
    !close_enough(
      num_field(initial_state, "horizontal_viewport_height"),
      num_field(horizontal_frame, "w"),
      1.0,
    ),
    "horizontal viewport fact is the main-axis width rather than cross-axis height: \{horizontal_frame.stringify()}",
  )

  let scale = platform_scale(platform)
  let x = num_field(list_frame, "x") + num_field(list_frame, "w") / 2.0
  let start_y = num_field(list_frame, "y") + num_field(list_frame, "h") * 0.75
  let end_y = num_field(list_frame, "y") + num_field(list_frame, "h") * 0.25
  swipe_logical(adb, root, scale, x, start_y, x, end_y, 350)
  require_semantic_settle(client, "android virtualprobe vertical swipe")
  let mut scrolled_state = read_state(client)
  for _ in 0..<4 {
    if num_field(scrolled_state, "scroll_offset") <=
      num_field(initial_state, "scroll_offset") {
      @async.sleep(200)
      scrolled_state = read_state(client)
    }
  }
  require(
    num_field(scrolled_state, "scroll_offset") >
    num_field(initial_state, "scroll_offset"),
    "native Android vertical swipe did not produce scroll readback: before=\{initial_state.stringify()} after=\{scrolled_state.stringify()}",
  )
  require(
    num_field(scrolled_state, "scroll_events") >
    num_field(initial_state, "scroll_events"),
    "native Android vertical swipe produced no scroll events: \{scrolled_state.stringify()}",
  )

  let horizontal_y = num_field(horizontal_frame, "y") +
    num_field(horizontal_frame, "h") / 2.0
  let horizontal_start_x = num_field(horizontal_frame, "x") +
    num_field(horizontal_frame, "w") * 0.8
  let horizontal_end_x = num_field(horizontal_frame, "x") +
    num_field(horizontal_frame, "w") * 0.2
  swipe_logical(
    adb, root, scale, horizontal_start_x, horizontal_y, horizontal_end_x, horizontal_y,
    350,
  )
  require_semantic_settle(client, "android virtualprobe horizontal swipe")
  let mut horizontal_state = read_state(client)
  for _ in 0..<4 {
    if num_field(horizontal_state, "horizontal_scroll_offset") <=
      num_field(initial_state, "horizontal_scroll_offset") {
      @async.sleep(200)
      horizontal_state = read_state(client)
    }
  }
  require(
    num_field(horizontal_state, "horizontal_scroll_offset") >
    num_field(initial_state, "horizontal_scroll_offset"),
    "native Android horizontal swipe did not produce scroll readback: \{horizontal_state.stringify()}",
  )
  require(
    num_field(horizontal_state, "horizontal_scroll_events") >
    num_field(initial_state, "horizontal_scroll_events"),
    "native Android horizontal swipe produced no scroll events: \{horizontal_state.stringify()}",
  )

  let after_response = client.cmd({ "cmd": "state" })
  write_json_artifact(
    artifact_dir + "/virtualprobe-state-after-swipes.json",
    after_response,
  )
  let after_native = client.cmd({ "cmd": "native_layout" })
  write_json_artifact(
    artifact_dir + "/virtualprobe-native-after-swipes.json",
    after_native,
  )
  run_ok(
    adb,
    ["shell", "uiautomator", "dump", "/sdcard/dengui-virtualprobe.xml"],
    root,
  )
  let xml = @process.run(
    adb,
    ["shell", "cat", "/sdcard/dengui-virtualprobe.xml"],
    stdout=Collect,
    stderr=Collect,
    cwd=root,
    accepted_exit_code=code => code == 0,
  ).stdout_text()
  write_text_artifact(artifact_dir + "/virtualprobe-accessibility.xml", xml)
  require(
    xml.contains("resource-id=\"probe.list\"") &&
    xml.contains("resource-id=\"probe.hover\"") &&
    xml.contains("resource-id=\"probe.horizontal\""),
    "platform accessibility tree lost virtualprobe test tags",
  )
  require(
    xml.contains("text=\"probe row "),
    "platform accessibility tree does not expose virtualized row text",
  )
  ignore(capture_debug_png(client, adb, root, artifact_dir, "virtualprobe"))
  println(
    "android virtualprobe passed: vertical_viewport=\{num_field(initial_state, "viewport_height")}/native_h=\{num_field(list_frame, "h")} vertical_offset=\{num_field(scrolled_state, "scroll_offset")} horizontal_viewport=\{num_field(initial_state, "horizontal_viewport_height")}/native_h=\{num_field(horizontal_frame, "h")} horizontal_offset=\{num_field(horizontal_state, "horizontal_scroll_offset")}",
  )
}

///|
fn collect_test_ids(node : Json, prefix : String, out : Array[String]) -> Unit {
  let test_id = string_field(node, "test_id")
  if test_id.has_prefix(prefix) {
    out.push(test_id)
  }
  for child in array_field(node, "children") {
    collect_test_ids(child, prefix, out)
  }
}

///|
fn tree_test_ids(response : Json, prefix : String) -> Array[String] {
  let out : Array[String] = []
  for root_node in array_field(field(response, "ui_tree"), "tree") {
    collect_test_ids(root_node, prefix, out)
  }
  out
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
fn count_native_frames(native : Json, prefix : String) -> Int32 {
  let mut count = 0
  for frame in array_field(field(native, "native_layout"), "frames") {
    if string_field(frame, "test_id").has_prefix(prefix) {
      count = count + 1
    }
  }
  count
}

///|
async fn validate_music(root : String, artifact_dir : String) -> Unit {
  let port = free_port()
  let adb = launch_android_demo(root, "music", port)
  defer @async.protect_from_cancel(() => stop_android_demo(adb, root))
  let client = connect_android_agent(adb, root, port)
  defer client.close()
  let platform = require_android_platform(client, "android music")
  require_semantic_settle(client, "android music initial")

  let initial_response = client.cmd({ "cmd": "state" })
  write_json_artifact(
    artifact_dir + "/music-state-initial.json",
    initial_response,
  )
  let initial_state = field(initial_response, "state")
  require(
    string_field(initial_state, "demo") == "music",
    "unexpected music state: \{initial_state.stringify()}",
  )
  let track_count = num_field(initial_state, "tracks").to_int()
  require(
    track_count >= 100,
    "music fixture lost its large library: \{initial_state.stringify()}",
  )
  let initial_native = client.cmd({ "cmd": "native_layout" })
  write_json_artifact(
    artifact_dir + "/music-native-initial.json",
    initial_native,
  )
  let playlist_frame = find_frame(initial_native, "music.playlist.scroll")
  require(
    num_field(playlist_frame, "h") > 0.0,
    "music playlist native frame missing: \{initial_native.stringify()}",
  )
  require(
    close_enough(
      num_field(initial_state, "playlist_viewport_height"),
      num_field(playlist_frame, "h"),
      1.0,
    ),
    "music playlist viewport fact diverged from Android geometry: state=\{initial_state.stringify()} frame=\{playlist_frame.stringify()}",
  )

  let initial_tree_response = client.cmd({
    "cmd": "ui_tree",
    "test_id": "music.playlist",
  })
  write_json_artifact(
    artifact_dir + "/music-tree-initial.json",
    initial_tree_response,
  )
  let initial_ids = tree_test_ids(initial_tree_response, "music.track.")
  require(
    initial_ids.length() > 0,
    "music playlist materialized no rows initially",
  )
  require(
    initial_ids.length() < 45 && initial_ids.length() < track_count,
    "music playlist is not bounded/materializing too much of the library: rows=\{initial_ids.length()} tracks=\{track_count}",
  )
  require(
    contains_string(initial_ids, "music.track.0"),
    "initial music playlist window does not contain row zero",
  )
  let initial_native_rows = count_native_frames(initial_native, "music.track.")
  require(
    initial_native_rows == initial_ids.length(),
    "initial Compose native row frames do not match the materialized semantic window: native=\{initial_native_rows} semantic=\{initial_ids.length()}",
  )

  let scale = platform_scale(platform)
  let x = num_field(playlist_frame, "x") + num_field(playlist_frame, "w") / 2.0
  let start_y = num_field(playlist_frame, "y") +
    num_field(playlist_frame, "h") * 0.75
  let end_y = num_field(playlist_frame, "y") +
    num_field(playlist_frame, "h") * 0.25
  let mut scrolled_state = initial_state
  for _ in 0..<3 {
    if num_field(scrolled_state, "playlist_scroll_offset") < 150.0 {
      swipe_logical(adb, root, scale, x, start_y, x, end_y, 350)
      require_semantic_settle(client, "android music playlist swipe")
      @async.sleep(250)
      scrolled_state = read_state(client)
    }
  }
  require(
    num_field(scrolled_state, "playlist_scroll_offset") >
    num_field(initial_state, "playlist_scroll_offset"),
    "native Android swipe did not produce music playlist scroll readback: before=\{initial_state.stringify()} after=\{scrolled_state.stringify()}",
  )
  require(
    num_field(scrolled_state, "playlist_scroll_offset") >= 100.0,
    "music playlist swipe moved too little to prove window motion: \{scrolled_state.stringify()}",
  )

  let after_response = client.cmd({ "cmd": "state" })
  write_json_artifact(
    artifact_dir + "/music-state-after-swipe.json",
    after_response,
  )
  let after_tree_response = client.cmd({
    "cmd": "ui_tree",
    "test_id": "music.playlist",
  })
  write_json_artifact(
    artifact_dir + "/music-tree-after-swipe.json",
    after_tree_response,
  )
  let after_ids = tree_test_ids(after_tree_response, "music.track.")
  require(
    after_ids.length() > 0 && after_ids.length() < 45,
    "music playlist lost bounded materialization after swipe: rows=\{after_ids.length()}",
  )
  require(
    !contains_string(after_ids, "music.track.0"),
    "music playlist window did not move after scroll; row zero is still materialized",
  )
  let after_native = client.cmd({ "cmd": "native_layout" })
  write_json_artifact(
    artifact_dir + "/music-native-after-swipe.json",
    after_native,
  )
  let after_native_rows = count_native_frames(after_native, "music.track.")
  require(
    after_native_rows == after_ids.length(),
    "post-scroll Compose native row frames do not match the materialized semantic window: native=\{after_native_rows} semantic=\{after_ids.length()}",
  )
  ignore(capture_debug_png(client, adb, root, artifact_dir, "music"))
  println(
    "android music passed: tracks=\{track_count} initial_rows=\{initial_ids.length()} after_rows=\{after_ids.length()} native_rows=\{initial_native_rows}->\{after_native_rows} viewport=\{num_field(initial_state, "playlist_viewport_height")}/native_h=\{num_field(playlist_frame, "h")} offset=\{num_field(scrolled_state, "playlist_scroll_offset")} row0_moved_out=\{!contains_string(after_ids, "music.track.0")}",
  )
}

///|
async fn main {
  let command = @argparse.Command(
    "android-evidence",
    positionals=[@argparse.PositionArg("mode", default_values=["all"])],
    about="Collect repeatable Android Compose runtime evidence for raster, viewport geometry, and music virtualization",
    arg_required_else_help=false,
  )
  let matches = command.parse()
  let mode = one_value(matches, "mode")
  require(
    ["all", "snake", "virtualprobe", "music"].contains(mode),
    "unsupported mode \{mode}; expected all, snake, virtualprobe, or music",
  )
  let root = @env.current_dir().unwrap_or(".")
  require(
    @fs.exists(root + "/core") && @fs.exists(root + "/hosts"),
    "run from the dengui repository root",
  )
  let artifact_dir = root + "/dist/android-evidence"
  @fs.mkdir(artifact_dir, recursive=true, allow_existing=true)
  if mode == "all" || mode == "snake" {
    validate_snake(root, artifact_dir)
  }
  if mode == "all" || mode == "virtualprobe" {
    validate_virtualprobe(root, artifact_dir)
  }
  if mode == "all" || mode == "music" {
    validate_music(root, artifact_dir)
  }
  println("android evidence completed: mode=\{mode} artifacts=\{artifact_dir}")
}
