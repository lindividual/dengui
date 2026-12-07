///|
using @lib {bool_field, connect_agent, choose_adb}

///|
async fn main {
  let args = @env.args()
  let demo = if args.length() > 1 { args[1] } else { "todo" }
  let root = @env.current_dir().unwrap_or(".")
  let adb = choose_adb()
  let local_port = 45879
  @process.run(
    adb,
    ["forward", "tcp:\{local_port}", "tcp:9879"],
    stdout=Discard,
    stderr=Discard,
    cwd=root,
  )
  |> ignore
  let client = connect_agent(
    local_port,
    timeout_ms=30000,
    retry_interval_ms=1000,
  )
  defer client.close()

  let platform = client.cmd({ "cmd": "platform" })
  println("platform: \{platform.stringify()}")
  let settle = client.cmd({ "cmd": "wait_settle", "timeout_ms": 4000 })
  println("settle: \{settle.stringify()}")
  if !bool_field(settle, "settled") {
    fail("never settled")
  }
  let state = client.cmd({ "cmd": "state" })
  println("state: \{state.stringify()}")
  let tap = client.cmd({ "cmd": "ui_tap", "test_id": "\{demo}.item.1.toggle" })
  println("tap: \{tap.stringify()}")
  client.cmd({ "cmd": "wait_settle", "timeout_ms": 4000 }) |> ignore
  let state2 = client.cmd({ "cmd": "state" })
  println("state after tap: \{state2.stringify()}")
  if state2 == state {
    fail("tap did not change state")
  }
  let shot = client.cmd_allow_failure({ "cmd": "screenshot" })
  println("screenshot supported: \{bool_field(shot, "ok")}")
  println("android smoke passed")
}
