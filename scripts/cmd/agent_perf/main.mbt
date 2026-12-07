///|
using @lib {
  type AgentClient,
  require,
  field,
  bool_field,
  string_field,
  connect_agent,
  free_port,
  run_ok,
  choose_adb,
}

///|
fn action_for(demo : String, index : Int32) -> Json raise {
  if demo == "todo" {
    { "cmd": "ui_tap", "test_id": "todo.item.1.toggle" }
  } else if demo == "reminder" {
    { "cmd": "ui_tap", "test_id": "reminder.item.1.toggle" }
  } else if demo == "chat" {
    {
      "cmd": "ui_input",
      "test_id": "chat.composer.input",
      "text": "perf draft \{index}",
    }
  } else {
    fail("unsupported demo \{demo}")
  }
}

///|
async fn run_perf(
  client : AgentClient,
  demo : String,
  actions : Int32,
  burst : Bool,
) -> Json {
  let initial = client.cmd({
    "cmd": "wait_settle",
    "timeout_ms": 3000,
    "interval_ms": 2,
  })
  require(
    bool_field(initial, "settled"),
    "app did not initially settle: \{initial.stringify()}",
  )
  client.cmd({ "cmd": "paint_reset" }) |> ignore

  let started = @async.now()
  for index in 0..<actions {
    client.cmd(action_for(demo, index)) |> ignore
    if !burst {
      let settled = client.cmd({
        "cmd": "wait_settle",
        "timeout_ms": 1500,
        "interval_ms": 2,
      })
      require(
        bool_field(settled, "settled"),
        "app did not settle after action \{index}: \{settled.stringify()}",
      )
    }
  }
  let final_settle = client.cmd({
    "cmd": "wait_settle",
    "timeout_ms": 3000,
    "interval_ms": 2,
  })
  let wall_ms = (@async.now() - started).to_double()
  require(
    bool_field(final_settle, "settled"),
    "app did not finally settle: \{final_settle.stringify()}",
  )
  let perf = field(client.cmd({ "cmd": "perf" }), "perf")
  {
    "type": "dengui_agent_perf",
    "version": 1,
    "demo": demo,
    "actions": actions,
    "burst": burst,
    "wall_ms": wall_ms,
    "actions_per_second": if wall_ms > 0.0 {
      actions.to_double() / (wall_ms / 1000.0)
    } else {
      0.0
    },
    "settle_scope": string_field(final_settle, "scope"),
    "perf": perf,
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
async fn run_mac_perf(
  root : String,
  target : String,
  demo : String,
  port : Int32,
  actions : Int32,
  burst : Bool,
) -> Json {
  let binary = mac_path(root, target, demo)
  require(@fs.exists(binary), "missing \{binary}; build it first")
  let result = Ref::{ val: Json::null(), }
  @async.with_task_group(group => {
    let process = @process.spawn(
      group,
      binary,
      [],
      extra_env=Map([
        ("DENGUI_DEBUG_PORT", port.to_string()),
        ("DENGUI_TITLE", "dengui \{target} \{demo} perf"),
      ]),
      cwd=root,
      stdout=Discard,
      stderr=Discard,
      no_wait=true,
    )
    let client = connect_agent(port)
    defer client.close()
    result.val = run_perf(client, demo, actions, burst)
    process.cancel()
  })
  result.val
}

///|
async fn run_android_perf(
  root : String,
  demo : String,
  port : Int32,
  actions : Int32,
  burst : Bool,
) -> Json {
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
  let result = run_perf(client, demo, actions, burst)
  @process.run(
    adb,
    ["shell", "am", "force-stop", "ai.dengui.compose"],
    stdout=Discard,
    stderr=Discard,
    cwd=root,
    accepted_exit_code=_ => true,
  )
  |> ignore
  result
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
    "agent-perf",
    flags=[@argparse.FlagArg("burst", long="burst")],
    options=[
      @argparse.OptionArg("actions", long="actions", default_values=["20"]),
      @argparse.OptionArg("port", long="port"),
      @argparse.OptionArg("out", long="out"),
    ],
    positionals=[@argparse.PositionArg("target"), @argparse.PositionArg("demo")],
    about="Drive a deterministic agent-visible workload and report frame health",
    arg_required_else_help=true,
  )
  let matches = command.parse()
  let target = one_value(matches, "target")
  let demo = one_value(matches, "demo")
  require(
    ["mac-semantic", "mac-canvas", "android-compose"].contains(target),
    "unsupported target \{target}",
  )
  require(
    ["todo", "chat", "reminder"].contains(demo),
    "unsupported demo \{demo}",
  )
  let root = @env.current_dir().unwrap_or(".")
  require(
    @fs.exists(root + "/core") && @fs.exists(root + "/hosts"),
    "run from the dengui repository root",
  )
  let port_text = one_value(matches, "port")
  let port = if port_text == "" {
    free_port()
  } else {
    @string.parse_int(port_text)
  }
  let actions = @string.parse_int(one_value(matches, "actions"))
  let burst = matches.flags.get("burst").unwrap_or(false)
  let result = if target == "android-compose" {
    run_android_perf(root, demo, port, actions, burst)
  } else {
    run_mac_perf(root, target, demo, port, actions, burst)
  }
  let with_target = match result {
    Object(obj) => {
      obj["target"] = Json::string(target)
      Json::object(obj)
    }
    _ => result
  }
  let line = with_target.stringify()
  let out = one_value(matches, "out")
  if out != "" {
    let parent = @path.Path(out).dirname().to_string()
    if parent != "." && parent != "" {
      @fs.mkdir(parent, recursive=true, allow_existing=true)
    }
    @fs.write_text(
      out,
      line + "\n",
      append=true,
      create_mode=@fs.CreateMode::OpenOrCreate,
    )
  }
  println(line)
}
