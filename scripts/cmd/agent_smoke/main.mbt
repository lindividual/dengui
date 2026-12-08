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
}

///|
async fn run_todo_smoke(client : AgentClient) -> Unit {
  let pong = client.cmd({ "cmd": "ping" })
  require(bool_field(pong, "pong"), "ping did not return pong=true")

  let settled0 = client.cmd({ "cmd": "wait_settle", "timeout_ms": 5000 })
  require(
    bool_field(settled0, "settled"),
    "initial hydration did not settle: \{settled0.stringify()}",
  )

  let vm0 = field(client.cmd({ "cmd": "view_model" }), "view_model")
  require(bool_field(vm0, "hydrated"), "todo view_model was not hydrated")

  ignore(client.cmd({ "cmd": "view_model_diff" }))
  ignore(client.cmd({ "cmd": "trace_start" }))

  let unique = "Smoke item"
  ignore(
    client.cmd({
      "cmd": "dispatch",
      "event": { "type": "edit_draft", "text": unique },
    }),
  )
  let added = client.cmd({ "cmd": "dispatch", "event": { "type": "add" } })
  let step_vm = field(field(added, "step"), "view_model")
  require(
    string_field(step_vm, "toast").contains(unique),
    "toast did not confirm added item",
  )

  let wait_added = client.cmd({
    "cmd": "wait_for",
    "path": "items",
    "contains": unique,
    "timeout_ms": 3000,
  })
  require(bool_field(wait_added, "matched"), "added item missing in view_model")

  // Locate the newly added item's ID and toggle it
  let items = array_field(
    field(client.cmd({ "cmd": "view_model" }), "view_model"),
    "items",
  )
  let mut added_id = -1
  for item in items {
    if string_field(item, "title") == unique {
      added_id = num_field(item, "id").to_int()
    }
  }
  require(added_id > 0, "could not find added item id")

  ignore(
    client.cmd({
      "cmd": "dispatch",
      "event": { "type": "toggle", "id": added_id },
    }),
  )
  ignore(
    client.cmd({
      "cmd": "dispatch",
      "event": { "type": "set_filter", "filter": "done" },
    }),
  )
  let done_wait = client.cmd({
    "cmd": "wait_for",
    "path": "items",
    "contains": unique,
    "timeout_ms": 3000,
  })
  require(
    bool_field(done_wait, "matched"),
    "toggled item did not appear under done filter",
  )

  ignore(
    client.cmd({ "cmd": "dispatch", "event": { "type": "clear_completed" } }),
  )

  // Wait for toast timer + storage.set effects to settle
  let settled1 = client.cmd({ "cmd": "wait_settle", "timeout_ms": 6000 })
  require(
    bool_field(settled1, "settled"),
    "post-mutation effects did not settle: \{settled1.stringify()}",
  )

  let diff = client.cmd({ "cmd": "view_model_diff" })
  require(
    array_field(diff, "changes").length() > 0,
    "view_model_diff reported no changes",
  )

  let stop = client.cmd({ "cmd": "trace_stop" })
  require(num_field(stop, "count") > 0.0, "trace recorded zero entries")

  let replay = client.cmd({ "cmd": "trace_replay" })
  require(
    array_field(replay, "errors").length() == 0,
    "trace_replay reported errors: \{replay.stringify()}",
  )
}

///|
async fn main {
  let command = @argparse.Command(
    "agent-smoke",
    flags=[@argparse.FlagArg("connect", long="connect")],
    options=[
      @argparse.OptionArg("port", long="port"),
      @argparse.OptionArg("binary", long="binary"),
    ],
    about="End-to-end smoke test for dengui v2 shells over loopback TCP",
  )
  let matches = command.parse()
  let connect_only = matches.flags.get("connect").unwrap_or(false)
  let has_port = match matches.values.get("port") {
    Some(values) if values.length() > 0 => Some(@string.parse_int(values[0]))
    _ => None
  }
  if connect_only {
    let port = match has_port {
      Some(p) => p
      None => fail("--connect requires --port <port>")
    }
    let client = connect_agent(port)
    defer client.close()
    run_todo_smoke(client)
    println("agent smoke passed: external port \{port}")
    return
  }
  let root = @env.current_dir().unwrap_or(".")
  let binary = match matches.values.get("binary") {
    Some(values) if values.length() > 0 => values[0]
    _ => root + "/dist/mac/todo"
  }
  require(
    @fs.exists(binary),
    "missing \{binary}; build it first with ./hosts/macos/build.sh",
  )
  let port = match has_port {
    Some(p) => p
    None => free_port()
  }
  @async.with_task_group(group => {
    let process = @process.spawn(
      group,
      binary,
      [],
      extra_env=Map([("DENGUI_DEBUG_PORT", port.to_string())]),
      cwd=root,
      stdout=Discard,
      stderr=Discard,
      no_wait=true,
    )
    let client = connect_agent(port)
    defer client.close()
    run_todo_smoke(client)
    process.cancel()
  })
  println("agent smoke passed: macos todo")
}
