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
  run_ok,
  choose_adb,
}

///|
fn root_dir() -> String {
  let root = @env.current_dir().unwrap_or(".")
  root
}

///|
fn semantic_target(target : String) -> Bool {
  target.has_suffix("semantic") || target == "android-compose"
}

///|
fn expected_os(target : String) -> String {
  if target.has_prefix("mac") {
    "macos"
  } else if target.has_prefix("ios") {
    "ios"
  } else {
    "android"
  }
}

///|
fn mac_path(root : String, target : String, demo : String) -> String {
  if target == "mac-semantic" {
    root + "/dist/mac/" + demo + "-semantic"
  } else {
    root + "/dist/mac/" + demo
  }
}

///|
fn ios_path(root : String, target : String, demo : String) -> String {
  if target == "ios-semantic" {
    root + "/dist/ios/" + demo + "-semantic/dengui-demo.app"
  } else {
    root + "/dist/ios/" + demo + "/dengui-demo.app"
  }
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
    "expected exactly one booted simulator unless --udid is given",
  )
  string_field(devices[0], "udid")
}

///|
async fn verify_android_accessibility_tree(adb : String, root : String) -> Unit {
  run_ok(
    adb,
    ["shell", "uiautomator", "dump", "/sdcard/dengui-window.xml"],
    root,
  )
  let xml = run_capture(adb, ["shell", "cat", "/sdcard/dengui-window.xml"], root)
  require(
    xml.contains("resource-id=\"reminder.composer.add\""),
    "platform accessibility tree lost the composer test tag",
  )
  require(
    xml.contains(
      "content-desc=\"Add reminder, Add the entered reminder\"",
    ),
    "platform accessibility tree lost composer label/hint",
  )
  require(
    xml.contains("content-desc=\"Today, Show reminders in Today\""),
    "platform accessibility tree lost sidebar label/hint",
  )
  require(
    xml.contains("content-desc=\"Mark complete,"),
    "platform accessibility tree lost reminder completion labels",
  )
}

///|
async fn verify_android_file(adb : String, device_path : String) -> Unit {
  let result = @process.run(
    adb,
    ["shell", "test", "-s", device_path],
    stdout=Discard,
    stderr=Discard,
    accepted_exit_code=code => code == 0 || code == 1,
  )
  require(result.exit_code == 0, "capture missing on device: \{device_path}")
}

///|
async fn verify_agent_infrastructure(
  client : AgentClient,
  target : String,
  demo : String,
  adb : String,
) -> Unit {
  let settle = client.cmd({ "cmd": "wait_settle", "timeout_ms": 1500 })
  require(
    bool_field(settle, "settled"),
    "app did not settle: \{settle.stringify()}",
  )
  let expected_scope = if semantic_target(target) {
    "dirty_plus_output_ack_plus_native_geometry"
  } else {
    "dirty_plus_output_ack"
  }
  require(
    string_field(settle, "scope") == expected_scope,
    "unexpected settle scope: \{settle.stringify()}",
  )
  if semantic_target(target) {
    let geometry = field(settle, "native_geometry")
    require(
      bool_field(geometry, "tracked"),
      "semantic geometry untracked: \{settle.stringify()}",
    )
    require(
      num_field(geometry, "flushed_output_seq") >=
      num_field(geometry, "latest_output_seq"),
      "native geometry flush is behind output: \{settle.stringify()}",
    )
  }
  require(
    num_field(settle, "pending_output") == 0.0,
    "output still pending: \{settle.stringify()}",
  )
  let output = field(settle, "output")
  require(
    num_field(output, "acknowledged") >= 1.0,
    "no output commit acknowledged: \{settle.stringify()}",
  )

  let perf_response = client.cmd({ "cmd": "perf" })
  let perf = field(perf_response, "perf")
  let performance = field(perf, "performance")
  require(
    num_field(field(performance, "frame_pull_duration"), "count") >= 1.0,
    "perf has no pull samples: \{perf.stringify()}",
  )
  require(
    num_field(field(performance, "output_ack_latency"), "count") >= 1.0,
    "perf has no ack samples: \{perf.stringify()}",
  )
  require(
    field(performance, "payload_bytes") is Object(_),
    "perf missing payload sizes: \{perf.stringify()}",
  )
  require(
    field(performance, "output_items") is Object(_),
    "perf missing output item counts: \{perf.stringify()}",
  )
  require(
    !(field(perf, "events") is Array(_)),
    "perf should stay low-token: \{perf.stringify()}",
  )

  if semantic_target(target) {
    let missing = client.cmd({
      "cmd": "ui_tree",
      "test_id": "smoke.definitely.missing",
    })
    require(
      array_field(field(missing, "ui_tree"), "tree").length() == 0,
      "scoped ui_tree for missing id should be empty: \{missing.stringify()}",
    )
    let shallow = client.cmd({ "cmd": "ui_tree", "depth": 0 })
    let shallow_tree = array_field(field(shallow, "ui_tree"), "tree")
    require(
      shallow_tree.length() > 0,
      "depth-scoped ui_tree is empty: \{shallow.stringify()}",
    )
    for node in shallow_tree {
      require(
        field(node, "truncated_children") is Number(_, ..) ||
        array_field(node, "children").length() == 0,
        "depth 0 should cut or expose leaf roots only: \{node.stringify()}",
      )
    }
    let first_diff = client.cmd({ "cmd": "ui_diff" })
    require(
      bool_field(first_diff, "ok"),
      "ui_diff failed: \{first_diff.stringify()}",
    )
    let quiet_diff = client.cmd({ "cmd": "ui_diff" })
    require(
      array_field(field(quiet_diff, "diff"), "changes").length() == 0,
      "ui_diff without intervening action should be empty: \{quiet_diff.stringify()}",
    )
  }

  let layout_response = client.cmd({
    "cmd": "layout",
    "width": 640,
    "height": 480,
  })
  let layout = field(layout_response, "layout")
  require(
    string_field(layout, "backend") == "semantic",
    "unexpected layout backend: \{layout.stringify()}",
  )
  let viewport = field(layout, "viewport")
  require(
    num_field(viewport, "width") == 640.0 &&
    num_field(viewport, "height") == 480.0,
    "layout ignored requested viewport: \{layout.stringify()}",
  )
  let roots = array_field(layout, "tree")
  require(roots.length() > 0, "layout tree is empty: \{layout.stringify()}")
  let nodes = []
  for root in roots {
    walk_nodes(root, nodes)
  }
  require(
    nodes
    .iter()
    .any(node => string_field(node, "test_id").has_prefix(demo + ".")),
    "layout tree has no \{demo} test-id geometry",
  )
  let root = roots[0]
  require(
    num_field(root, "w") > 0.0 && num_field(root, "h") > 0.0,
    "layout root has empty bounds: \{root.stringify()}",
  )

  if semantic_target(target) {
    let native_response = client.cmd({ "cmd": "native_layout" })
    let native = field(native_response, "native_layout")
    require(
      string_field(native, "coordinate_space") == "root_view_logical_points",
      "unexpected native geometry coordinate space: \{native.stringify()}",
    )
    require(
      num_field(native, "revision") >= 1.0,
      "native geometry never flushed: \{native.stringify()}",
    )
    require(
      array_field(native, "frames").length() > 0,
      "native geometry has no test-id frames: \{native.stringify()}",
    )
  }

  let capture = if target == "android-compose" {
    client.cmd({ "cmd": "screenshot", "request_id": "smoke-capture" })
  } else {
    client.cmd({
      "cmd": "screenshot",
      "path": "/tmp/dengui-smoke-\{target}-\{demo}.png",
      "request_id": "smoke-capture",
    })
  }
  let capture_info = field(capture, "capture")
  require(
    string_field(capture, "request_id") == "smoke-capture",
    "capture lost request id: \{capture.stringify()}",
  )
  require(
    field(capture, "command_seq") is Number(_, ..),
    "capture bypassed command ordering: \{capture.stringify()}",
  )
  require(
    num_field(capture_info, "width") > 0.0 &&
    num_field(capture_info, "height") > 0.0,
    "capture has empty bounds: \{capture_info.stringify()}",
  )
  if target == "android-compose" {
    verify_android_file(adb, string_field(capture_info, "path"))
  } else {
    let capture_path = "/tmp/dengui-smoke-\{target}-\{demo}.png"
    require(@fs.exists(capture_path), "capture missing: \{capture_path}")
    require(
      @fs.file_size(capture_path) > 1000L,
      "capture empty: \{capture_path}",
    )
  }
}

///|
async fn wait_platform(client : AgentClient, target : String) -> Json {
  let expected = expected_os(target)
  let deadline = @async.now() + 2000L
  let mut latest = Json::empty_object()
  while @async.now() < deadline {
    latest = client.cmd({ "cmd": "platform" })
    let platform = field(latest, "platform")
    if string_field(platform, "os") == expected {
      return platform
    }
    @async.sleep(100)
  }
  fail("wrong platform os: \{field(latest, "platform").stringify()}")
}


///|
fn center_x(frame : Json) -> Double {
  num_field(frame, "x") + num_field(frame, "w") / 2.0
}

///|
fn center_y(frame : Json) -> Double {
  num_field(frame, "y") + num_field(frame, "h") / 2.0
}

///|
fn require_frame(frames : Map[String, Json], test_id : String) -> Json raise {
  let frame = frames.get(test_id).unwrap_or(Json::empty_object())
  require(
    num_field(frame, "w") > 0.0 && num_field(frame, "h") > 0.0,
    "native geometry is missing \{test_id}",
  )
  frame
}

///|
async fn run_todo_geometry_smoke(
  client : AgentClient,
  target : String,
  platform : Json,
) -> Unit {
  if !semantic_target(target) {
    return
  }
  let native = field(client.cmd({ "cmd": "native_layout" }), "native_layout")
  let frames = native_frames_by_id(native)
  let done_toggle = require_frame(frames, "todo.item.1.toggle")
  let checkmark = require_frame(frames, "todo.item.1.checkmark")
  let open_toggle = require_frame(frames, "todo.item.2.toggle")
  let ring_inner = require_frame(frames, "todo.item.2.ring.inner")

  require(
    (num_field(done_toggle, "w") - 22.0).abs() < 1.0 &&
    (num_field(done_toggle, "h") - 22.0).abs() < 1.0,
    "done toggle lost its 22px footprint: \{done_toggle.stringify()}",
  )
  require(
    (center_x(done_toggle) - center_x(checkmark)).abs() < 1.0,
    "overlay center alignment drifted horizontally: toggle=\{done_toggle.stringify()} checkmark=\{checkmark.stringify()}",
  )
  require(
    ((center_y(done_toggle) - 1.0) - center_y(checkmark)).abs() < 1.25,
    "offset checkmark is not optically centered: toggle=\{done_toggle.stringify()} checkmark=\{checkmark.stringify()}",
  )
  require(
    (center_x(open_toggle) - center_x(ring_inner)).abs() < 0.75 &&
    (center_y(open_toggle) - center_y(ring_inner)).abs() < 0.75,
    "overlay ring is not centered: toggle=\{open_toggle.stringify()} inner=\{ring_inner.stringify()}",
  )

  if target == "ios-semantic" {
    // The debug socket can accept commands before the first SwiftUI layout.
    // The initial platform snapshot is therefore often the pre-window seed;
    // wait for the host's asynchronous fact revision instead of asserting on
    // that stale first response.
    let mut current_platform = platform
    let deadline = @async.now() + 2500L
    while @async.now() < deadline {
      current_platform = field(client.cmd({ "cmd": "platform" }), "platform")
      if num_field(current_platform, "safe_area_top") > 0.0 &&
        num_field(current_platform, "safe_area_bottom") > 0.0 {
        break
      }
      @async.sleep(100)
    }
    let safe_top = num_field(current_platform, "safe_area_top")
    let safe_bottom = num_field(current_platform, "safe_area_bottom")
    let viewport_height = num_field(current_platform, "viewport_height")
    require(
      safe_top > 0.0 && safe_bottom > 0.0,
      "iOS host did not report real safe-area facts: \{current_platform.stringify()}",
    )
    let composer = require_frame(frames, "todo.composer.input")
    let composer_bottom = num_field(composer, "y") + num_field(composer, "h")
    let safe_content_height = viewport_height - safe_top - safe_bottom
    require(
      composer_bottom <= safe_content_height + 1.0,
      "composer enters the bottom safe area: bottom=\{composer_bottom} safe_content_height=\{safe_content_height} composer=\{composer.stringify()}",
    )
  }
}

///|
async fn run_smoke(
  client : AgentClient,
  target : String,
  demo : String,
  adb : String,
) -> Unit {
  let pong = client.cmd({ "cmd": "ping" })
  require(
    num_field(pong, "pong") == 1.0,
    "bad ping response: \{pong.stringify()}",
  )

  let platform = wait_platform(client, target)
  require(
    string_field(platform, "backend") ==
    (if semantic_target(target) { "semantic" } else { "canvas" }),
    "wrong backend: \{platform.stringify()}",
  )

  verify_agent_infrastructure(client, target, demo, adb)

  if demo == "todo" {
    run_todo_geometry_smoke(client, target, platform)
  }

  if demo == "chat" {
    run_chat_smoke(client)
    return
  }
  if demo == "reminder" {
    run_reminder_smoke(client, target, adb)
    return
  }

  let tree_response = client.cmd({ "cmd": "ui_tree" })
  let tree_text = field(tree_response, "ui_tree").stringify()
  for test_id in ["todo.composer.input", "todo.composer.add"] {
    require(tree_text.contains(test_id), "ui_tree is missing \{test_id}")
  }

  let state = field(client.cmd({ "cmd": "state" }), "state")
  require(
    string_field(state, "demo") == "todo",
    "unexpected initial state: \{state.stringify()}",
  )
  require(
    num_field(state, "items") == 3.0,
    "expected 3 initial items: \{state.stringify()}",
  )

  client.cmd({
    "cmd": "ui_input",
    "test_id": "todo.composer.input",
    "text": "agent smoke submit",
  })
  |> ignore
  if semantic_target(target) {
    let typed_diff = client.cmd({ "cmd": "ui_diff" })
    let changes = array_field(field(typed_diff, "diff"), "changes")
    require(
      changes
      .iter()
      .any(change => change.stringify().contains("agent smoke submit")),
      "ui_diff did not surface the typed input: \{typed_diff.stringify()}",
    )
  }
  let matched = client.cmd({
    "cmd": "wait_for",
    "test_id": "todo.composer.input",
    "text": "agent smoke submit",
    "timeout_ms": 1200,
  })
  require(
    bool_field(matched, "matched"),
    "composer input did not land: \{matched.stringify()}",
  )
  client.cmd({ "cmd": "ui_submit", "test_id": "todo.composer.input" }) |> ignore
  let added = client.cmd({
    "cmd": "wait_for",
    "test_id": "todo.item.4.toggle",
    "timeout_ms": 1500,
  })
  require(
    bool_field(added, "matched"),
    "submit did not create item 4: \{added.stringify()}",
  )

  client.cmd({
    "cmd": "ui_input",
    "test_id": "todo.composer.input",
    "text": "agent smoke tap",
  })
  |> ignore
  client.cmd({ "cmd": "ui_tap", "test_id": "todo.composer.add" }) |> ignore
  let added = client.cmd({
    "cmd": "wait_for",
    "test_id": "todo.item.5.toggle",
    "timeout_ms": 1500,
  })
  require(
    bool_field(added, "matched"),
    "button tap did not create item 5: \{added.stringify()}",
  )

  let state = field(client.cmd({ "cmd": "state" }), "state")
  require(
    num_field(state, "items") == 5.0,
    "expected 5 items after actions: \{state.stringify()}",
  )
  require(
    num_field(state, "draft_len") == 0.0,
    "composer was not authoritatively reset: \{state.stringify()}",
  )

  if !semantic_target(target) {
    let frame = field(client.cmd({ "cmd": "frame" }), "frame")
    require(
      array_field(frame, "commands").length() > 0,
      "canvas frame has no draw commands",
    )
  }
}

///|
async fn run_chat_smoke(client : AgentClient) -> Unit {
  let tree_response = client.cmd({ "cmd": "ui_tree" })
  let tree_text = field(tree_response, "ui_tree").stringify()
  for test_id in ["chat.composer.input", "chat.composer.send"] {
    require(tree_text.contains(test_id), "ui_tree is missing \{test_id}")
  }

  let settle = client.cmd({ "cmd": "wait_settle", "timeout_ms": 1500 })
  require(
    bool_field(settle, "settled"),
    "app did not settle: \{settle.stringify()}",
  )
  let state = field(client.cmd({ "cmd": "state" }), "state")
  require(
    string_field(state, "demo") == "chat",
    "unexpected initial state: \{state.stringify()}",
  )
  require(
    num_field(state, "messages") == 2.0,
    "expected 2 initial messages: \{state.stringify()}",
  )
  client.cmd({
    "cmd": "ui_scroll",
    "test_id": "chat.messages",
    "offset": 32.5,
  })
  |> ignore
  let scrolled = field(client.cmd({ "cmd": "state" }), "state")
  require(
    num_field(scrolled, "scroll_offset") == 32.5,
    "ui_scroll did not update chat scroll readback state: \{scrolled.stringify()}",
  )

  client.cmd({
    "cmd": "ui_input",
    "test_id": "chat.composer.input",
    "text": "agent smoke chat",
  })
  |> ignore
  let matched = client.cmd({
    "cmd": "wait_for",
    "test_id": "chat.composer.input",
    "text": "agent smoke chat",
    "timeout_ms": 1200,
  })
  require(
    bool_field(matched, "matched"),
    "chat input did not land: \{matched.stringify()}",
  )
  client.cmd({ "cmd": "ui_submit", "test_id": "chat.composer.input" }) |> ignore
  let state = field(client.cmd({ "cmd": "state" }), "state")
  require(
    num_field(state, "messages") == 3.0,
    "submit did not append chat message: \{state.stringify()}",
  )
  require(
    num_field(state, "draft_len") == 0.0,
    "chat composer was not reset: \{state.stringify()}",
  )

  client.cmd({
    "cmd": "ui_input",
    "test_id": "chat.composer.input",
    "text": "agent smoke send tap",
  })
  |> ignore
  client.cmd({ "cmd": "ui_tap", "test_id": "chat.composer.send" }) |> ignore
  let state = field(client.cmd({ "cmd": "state" }), "state")
  require(
    num_field(state, "messages") == 4.0,
    "send tap did not append chat message: \{state.stringify()}",
  )
  require(
    num_field(state, "draft_len") == 0.0,
    "chat composer was not reset after tap: \{state.stringify()}",
  )
}

///|
fn native_frames_by_id(native : Json) -> Map[String, Json] {
  let frames = Map([])
  for frame in array_field(native, "frames") {
    frames[string_field(frame, "test_id")] = frame
  }
  frames
}

///|
async fn run_reminder_smoke(
  client : AgentClient,
  target : String,
  adb : String,
) -> Unit {
  let tree_response = client.cmd({ "cmd": "ui_tree" })
  let tree_text = field(tree_response, "ui_tree").stringify()
  for
    test_id in [
      "reminder.sidebar.today", "reminder.sidebar.list.work", "reminder.composer.input",
      "reminder.composer.add", "reminder.item.1.toggle",
    ] {
    require(tree_text.contains(test_id), "ui_tree is missing \{test_id}")
  }
  let tree_nodes = []
  for root in array_field(field(tree_response, "ui_tree"), "tree") {
    walk_nodes(root, tree_nodes)
  }
  require(
    tree_nodes.iter().any(node => string_field(node, "role") == "button"),
    "clickable sidebar/composer rows do not expose button roles",
  )

  if target == "android-compose" {
    verify_android_accessibility_tree(adb, root_dir())
  }

  let state = field(client.cmd({ "cmd": "state" }), "state")
  require(
    string_field(state, "demo") == "reminder",
    "unexpected initial state: \{state.stringify()}",
  )
  require(
    num_field(state, "reminders") == 5.0,
    "expected 5 initial reminders: \{state.stringify()}",
  )
  require(
    string_field(state, "selection") == "today",
    "unexpected initial selection: \{state.stringify()}",
  )

  if semantic_target(target) {
    let native = field(client.cmd({ "cmd": "native_layout" }), "native_layout")
    let frames = native_frames_by_id(native)
    let toggle = frames
      .get("reminder.item.1.toggle")
      .unwrap_or(Json::empty_object())
    let title = frames
      .get("reminder.item.1.title")
      .unwrap_or(Json::empty_object())
    let add = frames
      .get("reminder.composer.add")
      .unwrap_or(Json::empty_object())
    let sidebar = frames.get("reminder.sidebar").unwrap_or(Json::empty_object())
    require(
      (num_field(toggle, "w") - 22.0).abs() < 1.0 &&
      (num_field(toggle, "h") - 22.0).abs() < 1.0,
      "done toggle is not the expected circular hit area: \{toggle.stringify()}",
    )
    require(
      (num_field(toggle, "w") - num_field(toggle, "h")).abs() < 0.5,
      "done toggle is not square: \{toggle.stringify()}",
    )
    require(
      (num_field(toggle, "y") - num_field(title, "y")).abs() < 0.75,
      "done toggle is not aligned to the title line",
    )
    require(
      num_field(title, "x") > num_field(toggle, "x") + num_field(toggle, "w"),
      "title does not start after the done toggle",
    )
    require(
      (num_field(add, "w") - 34.0).abs() < 1.0 &&
      (num_field(add, "h") - 34.0).abs() < 1.0,
      "composer add button is not the expected circular hit area",
    )
    require(
      (num_field(sidebar, "w") - 226.0).abs() < 1.5,
      "sidebar width drifted: \{sidebar.stringify()}",
    )
  }

  client.cmd({
    "cmd": "ui_input",
    "test_id": "reminder.composer.input",
    "text": "Buy coffee beans",
  })
  |> ignore
  let matched = client.cmd({
    "cmd": "wait_for",
    "test_id": "reminder.composer.input",
    "text": "Buy coffee beans",
    "timeout_ms": 1200,
  })
  require(
    bool_field(matched, "matched"),
    "reminder input did not land: \{matched.stringify()}",
  )
  client.cmd({ "cmd": "ui_submit", "test_id": "reminder.composer.input" })
  |> ignore
  let added = client.cmd({
    "cmd": "wait_for",
    "test_id": "reminder.item.6.toggle",
    "timeout_ms": 1500,
  })
  require(
    bool_field(added, "matched"),
    "submit did not create reminder 6: \{added.stringify()}",
  )

  client.cmd({
    "cmd": "ui_input",
    "test_id": "reminder.composer.input",
    "text": "Review launch checklist",
  })
  |> ignore
  client.cmd({ "cmd": "ui_tap", "test_id": "reminder.composer.add" }) |> ignore
  let added = client.cmd({
    "cmd": "wait_for",
    "test_id": "reminder.item.7.toggle",
    "timeout_ms": 1500,
  })
  require(
    bool_field(added, "matched"),
    "add tap did not create reminder 7: \{added.stringify()}",
  )

  let before = field(client.cmd({ "cmd": "state" }), "state")
  client.cmd({ "cmd": "ui_tap", "test_id": "reminder.item.1.toggle" }) |> ignore
  let after_toggle = field(client.cmd({ "cmd": "state" }), "state")
  require(
    num_field(after_toggle, "done") == num_field(before, "done") + 1.0,
    "toggle did not change done count: \{before.stringify()} -> \{after_toggle.stringify()}",
  )

  client.cmd({ "cmd": "ui_tap", "test_id": "reminder.item.2.flag" }) |> ignore
  let after_flag = field(client.cmd({ "cmd": "state" }), "state")
  require(
    num_field(after_flag, "flagged") == num_field(after_toggle, "flagged") + 1.0,
    "flag did not change flagged count",
  )

  client.cmd({ "cmd": "ui_tap", "test_id": "reminder.sidebar.list.work" })
  |> ignore
  let selected = field(client.cmd({ "cmd": "state" }), "state")
  require(
    string_field(selected, "selection") == "Work",
    "sidebar selection did not land: \{selected.stringify()}",
  )
  let work_tree = field(client.cmd({ "cmd": "ui_tree" }), "ui_tree").stringify()
  require(
    work_tree.contains("Send quarterly invoice"),
    "work list is missing work reminder",
  )
  require(
    !work_tree.contains("Pick up milk"),
    "work list still shows grocery reminder",
  )
}

///|
async fn run_mac(
  root : String,
  target : String,
  demo : String,
  port : Int32,
  adb : String,
) -> Unit {
  let binary = mac_path(root, target, demo)
  require(@fs.exists(binary), "missing \{binary}; build it first")
  @async.with_task_group(group => {
    let env = if demo == "reminder" {
      Map([
        ("DENGUI_DEBUG_PORT", port.to_string()),
        ("DENGUI_TITLE", "dengui \{target} smoke"),
        ("DENGUI_WIDTH", "980"),
        ("DENGUI_HEIGHT", "680"),
      ])
    } else {
      Map([
        ("DENGUI_DEBUG_PORT", port.to_string()),
        ("DENGUI_TITLE", "dengui \{target} smoke"),
      ])
    }
    let process = @process.spawn(
      group,
      binary,
      [],
      extra_env=env,
      cwd=root,
      stdout=Discard,
      stderr=Discard,
      no_wait=true,
    )
    let client = connect_agent(port)
    defer client.close()
    run_smoke(client, target, demo, adb)
    process.cancel()
  })
}

///|
async fn run_ios(
  root : String,
  target : String,
  demo : String,
  port : Int32,
  udid_opt : String,
  adb : String,
) -> Unit {
  let app = ios_path(root, target, demo)
  require(@fs.exists(app), "missing \{app}; build it first")
  let udid = if udid_opt != "" {
    udid_opt
  } else {
    match @env.get_env_var("DENGUI_SIM") {
      Some(value) => value
      None => booted_simulator_udid(root)
    }
  }
  run_ok("xcrun", ["simctl", "install", udid, app], root)
  @process.run(
    "xcrun",
    ["simctl", "terminate", udid, "org.moonbit.dengui.demo"],
    stdout=Discard,
    stderr=Discard,
    cwd=root,
    accepted_exit_code=_ => true,
  )
  |> ignore
  @process.run(
    "xcrun",
    ["simctl", "launch", udid, "org.moonbit.dengui.demo"],
    extra_env=Map([("SIMCTL_CHILD_DENGUI_DEBUG_PORT", port.to_string())]),
    stdout=Collect,
    stderr=Collect,
    cwd=root,
  )
  |> ignore
  let client = connect_agent(port)
  defer client.close()
  run_smoke(client, target, demo, adb)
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
async fn run_android(root : String, demo : String, port : Int32) -> Unit {
  let apk = root + "/dist/android-compose/" + demo + ".apk"
  require(
    @fs.exists(apk),
    "missing \{apk}; build it first with hosts/android-compose/build.sh \{demo} build",
  )
  let adb = choose_adb()
  run_ok(adb, ["wait-for-device"], root)
  run_ok(adb, ["install", "-r", apk], root)
  @process.run(
    adb,
    ["shell", "am", "force-stop", "ai.dengui.compose"],
    stdout=Discard,
    stderr=Discard,
    cwd=root,
    accepted_exit_code=_ => true,
  )
  |> ignore
  run_ok(
    adb,
    ["shell", "am", "start", "-n", "ai.dengui.compose/.MainActivity"],
    root,
  )
  run_ok(adb, ["forward", "tcp:\{port}", "tcp:9879"], root)
  let client = connect_agent(port)
  defer client.close()
  run_smoke(client, "android-compose", demo, adb)
  @process.run(
    adb,
    ["shell", "am", "force-stop", "ai.dengui.compose"],
    stdout=Discard,
    stderr=Discard,
    cwd=root,
    accepted_exit_code=_ => true,
  )
  |> ignore
}

///|
fn one_value(matches : @argparse.Matches, name : String) -> String {
  match matches.values.get(name) {
    Some(values) if values.length() > 0 => values[0]
    _ => ""
  }
}

///|
async fn main {
  let command = @argparse.Command(
    "agent-smoke",
    options=[
      @argparse.OptionArg("udid", long="udid"),
      @argparse.OptionArg("port", long="port"),
    ],
    positionals=[@argparse.PositionArg("target"), @argparse.PositionArg("demo")],
    about="End-to-end smoke test for dengui's loopback agent bridge",
    arg_required_else_help=true,
  )
  let matches = command.parse()
  let target = one_value(matches, "target")
  let demo = one_value(matches, "demo")
  let udid = one_value(matches, "udid")
  let port_text = one_value(matches, "port")
  require(
    [
      "mac-semantic", "mac-canvas", "ios-semantic", "ios-canvas", "android-compose",
    ].contains(target),
    "unsupported target \{target}",
  )
  require(
    ["todo", "chat", "reminder"].contains(demo),
    "unsupported demo \{demo}",
  )
  let root = root_dir()
  require(
    @fs.exists(root + "/core") && @fs.exists(root + "/hosts"),
    "run from the dengui repository root",
  )
  let port = if port_text == "" {
    free_port()
  } else {
    @string.parse_int(port_text)
  }
  let adb = choose_adb()
  if target.has_prefix("mac") {
    run_mac(root, target, demo, port, adb)
  } else if target.has_prefix("ios") {
    run_ios(root, target, demo, port, udid, adb)
  } else {
    run_android(root, demo, port)
  }
  println("agent smoke passed: \{target} \{demo}")
}
