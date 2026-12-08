///|
using @lib {
  connect_agent,
  require,
  field,
  num_field,
  string_field,
}

///|
fn one_value(matches : @argparse.Matches, name : String) -> String {
  match matches.values.get(name) {
    Some(values) if values.length() > 0 => values[0]
    _ => ""
  }
}

///|
fn object_keys(json : Json) -> Array[String] {
  match json {
    Object(obj) => {
      let keys = []
      for key, _ in obj.iter2() {
        keys.push(key)
      }
      keys
    }
    _ => []
  }
}

///|
fn events_from_trace_file(json : Json) -> Json {
  match json {
    Array(_) => json
    _ => field(json, "events")
  }
}

///|
fn expect_state_from_trace_file(json : Json) -> Json {
  match json {
    Object(_) => field(json, "expect_state")
    _ => Json::empty_object()
  }
}

///|
fn trace_file_json(events : Json) -> String {
  Json::object({
    "format": "dengui-trace-v1",
    "boundary": "semantic_intent_only",
    "events": events,
  }).stringify()
}

///|
async fn capture(port : Int32, seconds : Int32, out : String) -> Unit {
  let client = connect_agent(port)
  defer client.close()
  ignore(client.cmd({ "cmd": "trace_start" }))
  @async.sleep(seconds * 1000)
  let stopped = client.cmd({ "cmd": "trace_stop" })
  let events = field(stopped, "events")
  @fs.write_text(
    out,
    trace_file_json(events),
    create_mode=@fs.CreateMode::CreateOrTruncate,
  )
  println("captured trace to \{out}")
}

///|
/// Replay one persistent trace through the runtime's semantic-intent replay
/// path. Raw coordinate/key input remains audit-only; this tool intentionally
/// does not bypass that boundary.
async fn replay(port : Int32, file : String) -> Unit {
  let parsed = @json.parse(@fs.read_text(file))
  let events = events_from_trace_file(parsed)
  let client = connect_agent(port)
  defer client.close()
  let result = client.cmd({ "cmd": "trace_replay", "events": events })
  require(
    num_field(result, "replayed") > 0.0,
    "trace replayed no semantic intents: \{result.stringify()}",
  )
  require(
    num_field(result, "failed") == 0.0,
    "trace semantic intent dispatch failed: \{result.stringify()}",
  )
  ignore(client.cmd({ "cmd": "wait_settle", "timeout_ms": 1500 }))
  let expected = expect_state_from_trace_file(parsed)
  let state = field(client.cmd({ "cmd": "state" }), "state")
  for key in object_keys(expected) {
    require(
      field(state, key).stringify() == field(expected, key).stringify(),
      "trace state mismatch for \{key}: expected \{field(expected, key).stringify()}, got \{field(state, key).stringify()}",
    )
  }
  println(
    "replayed \{num_field(result, "replayed")} semantic intents from \{file}; skipped \{num_field(result, "skipped")}",
  )
}

///|
fn json_has_string_field(json : Json, key : String) -> Bool {
  field(json, key) is String(_)
}

///|
fn json_has_num_field(json : Json, key : String) -> Bool {
  field(json, key) is Number(_, ..)
}

///|
fn replayable_semantic_request(cmd : String, request : Json) -> Bool {
  guard request is Object(_) else { return false }
  if string_field(request, "cmd") != cmd ||
    string_field(request, "test_id") == "" {
    return false
  }
  match cmd {
    "ui_input" => json_has_string_field(request, "text")
    "ui_scroll" => json_has_num_field(request, "offset")
    "ui_viewport" => json_has_num_field(request, "height")
    _ => true
  }
}

///|
async fn check(file : String) -> Unit {
  let parsed = @json.parse(@fs.read_text(file))
  require(
    string_field(parsed, "format") == "dengui-trace-v1",
    "trace file is not dengui-trace-v1",
  )
  require(
    string_field(parsed, "boundary") == "semantic_intent_only",
    "trace file does not declare the semantic-intent boundary",
  )
  let events = match events_from_trace_file(parsed) {
    Array(items) => items
    _ => []
  }
  let semantic_commands = [
    "ui_tap", "ui_input", "ui_submit", "ui_hover", "ui_scroll", "ui_viewport",
  ]
  let audit_commands = [
    "input", "submit", "key", "tap", "wheel", "input_focused",
  ]
  let mut count = 0
  let mut audit_only = 0
  for event in events {
    let cmd = string_field(event, "cmd")
    let request = field(event, "request")
    if semantic_commands.contains(cmd) {
      require(
        replayable_semantic_request(cmd, request),
        "trace semantic intent is not replayable: \{event.stringify()}",
      )
      count = count + 1
    } else {
      require(
        audit_commands.contains(cmd),
        "trace event is outside the v1 input capture format: \{cmd}",
      )
      require(
        request is Object(_),
        "trace audit event missing original request: \{event.stringify()}",
      )
      audit_only = audit_only + 1
    }
  }
  require(count > 0, "trace file has no replayable events")
  println(
    "trace file \{file} valid: \{count} semantic intents, \{audit_only} audit-only inputs",
  )
}

///|
/// Mount a checked-in trace's app in-process behind the semantic shell, with
/// no host, window or socket. Only apps with a pure TEA model are listed.
fn register_headless_app(app : String) -> Unit raise {
  match app {
    "virtualprobe" => {
      let model : Ref[@virtualprobe.VirtualProbeModel] = {
        val: @virtualprobe.VirtualProbeModel::new(),
      }
      @shell.register_state_provider(fn() {
        @virtualprobe.virtualprobe_state_json(model.val)
      })
      ignore(
        @shell.register_semantic_app(
          fn() { @virtualprobe.virtualprobe_view(model.val) },
          fn(msg) {
            model.val = @virtualprobe.virtualprobe_update(msg, model.val)
          },
        ),
      )
    }
    _ => fail("replay-headless has no headless harness for app \{app}")
  }
}

///|
fn debug_command(request : Json) -> Json raise {
  @json.parse(@shell.handle_debug_command(request.stringify()))
}

///|
/// Replay a persistent trace in-process through the same `trace_replay`
/// debug command a live host serves. Semantic intents are dispatched by
/// test_id; raw coordinate/key events must be skipped (audit-only), and the
/// resulting model must match the fixture's `headless_expect_state`.
async fn replay_headless(file : String) -> Unit {
  let parsed = @json.parse(@fs.read_text(file))
  register_headless_app(string_field(parsed, "app"))
  // A host pulls the initial ops before any input; mirror that so semantic
  // actions resolve against a mounted tree.
  ignore(@shell.semantic_ops_json())
  let events = match events_from_trace_file(parsed) {
    Array(items) => items
    _ => []
  }
  let mut expected_replayed = 0
  for event in events {
    if replayable_semantic_request(
        string_field(event, "cmd"),
        field(event, "request"),
      ) {
      expected_replayed = expected_replayed + 1
    }
  }
  require(
    expected_replayed > 0,
    "trace file has no replayable semantic intents",
  )
  let expected_skipped = events.length() - expected_replayed
  let result = debug_command({
    "cmd": "trace_replay",
    "events": Json::array(events),
  })
  require(
    string_field(result, "mode") == "semantic_intent_only",
    "headless replay did not run in semantic-intent-only mode: \{result.stringify()}",
  )
  require(
    num_field(result, "replayed") == expected_replayed.to_double() &&
    num_field(result, "failed") == 0.0 &&
    num_field(result, "skipped") == expected_skipped.to_double(),
    "headless replay expected \{expected_replayed} replayed / \{expected_skipped} skipped / 0 failed, got \{result.stringify()}",
  )
  ignore(@shell.semantic_ops_json())
  let expected = field(parsed, "headless_expect_state")
  let keys = object_keys(expected)
  require(keys.length() > 0, "trace file has no headless_expect_state")
  let state = field(debug_command({ "cmd": "state" }), "state")
  for key in keys {
    require(
      field(state, key).stringify() == field(expected, key).stringify(),
      "headless state mismatch for \{key}: expected \{field(expected, key).stringify()}, got \{field(state, key).stringify()}",
    )
  }
  println(
    "headless replay of \{file}: \{expected_replayed} semantic intents dispatched, \{expected_skipped} audit-only skipped, \{keys.length()} state fields matched",
  )
}

///|
async fn main {
  let command = @argparse.Command(
    "trace-tool",
    options=[
      @argparse.OptionArg("port", long="port"),
      @argparse.OptionArg("seconds", long="seconds", default_values=["10"]),
      @argparse.OptionArg("out", long="out"),
      @argparse.OptionArg("file", long="file"),
    ],
    positionals=[@argparse.PositionArg("mode")],
    about="Capture or replay persistent dengui semantic-intent traces",
    arg_required_else_help=true,
  )
  let matches = command.parse()
  let mode = one_value(matches, "mode")
  if mode == "check" {
    let file = one_value(matches, "file")
    require(file != "", "check requires --file")
    check(file)
    return
  }
  if mode == "replay-headless" {
    let file = one_value(matches, "file")
    require(file != "", "replay-headless requires --file")
    replay_headless(file)
    return
  }
  let port = @string.parse_int(one_value(matches, "port"))
  if mode == "capture" {
    let out = one_value(matches, "out")
    require(out != "", "capture requires --out")
    capture(port, @string.parse_int(one_value(matches, "seconds")), out)
  } else if mode == "replay" {
    let file = one_value(matches, "file")
    require(file != "", "replay requires --file")
    replay(port, file)
  } else {
    fail(
      "unsupported mode \{mode}; expected check, replay-headless, capture or replay",
    )
  }
}
