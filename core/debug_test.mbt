///|
priv struct DebugTestModel {
  items : Array[String]
  status : String
}

///|
priv enum DebugTestEvent {
  AddItem(String)
  Fetch
  Fetched(String)
}

///|
fn debug_test_spec() -> @core.AppSpec[DebugTestModel, DebugTestEvent] {
  @core.AppSpec::new(
    init=fn() { @core.pure({ items: ["alpha"], status: "idle", }) },
    update=fn(ev, m) {
      match ev {
        AddItem(s) => {
          let next = m.items.copy()
          next.push(s)
          @core.pure({ ..m, items: next, })
        }
        Fetch =>
          @core.with_effect(
            { ..m, status: "loading", },
            @core.effect_storage_get("k", fn(res) {
              match res {
                String(v) => Some(Fetched(v))
                _ => Some(Fetched("empty"))
              }
            }),
          )
        Fetched(v) => @core.pure({ ..m, status: "done:" + v, })
      }
    },
    view_model=fn(m, env) {
      Json::object({
        "items": Json::array(m.items.map(Json::string)),
        "status": Json::string(m.status),
        "compact": Json::boolean(env.is_compact()),
      })
    },
    decode_event=fn(json) {
      guard json is Object(obj) else { return Err("expected object") }
      match obj.get("type") {
        Some(String("add")) =>
          match obj.get("text") {
            Some(String(t)) => Ok(AddItem(t))
            _ => Err("missing text")
          }
        Some(String("fetch")) => Ok(Fetch)
        _ => Err("unknown event")
      }
    },
  )
}

///|
fn parse_obj(s : String) -> Map[String, Json] raise {
  let j = @json.parse(s)
  guard j is Object(obj) else { fail("expected JSON object: " + s) }
  obj
}

///|
test "debug commands cover view_model, diff, settle, wait_for, trace and replay" {
  let core = @core.Core::new(debug_test_spec())
  ignore(core.snapshot())

  let ping = parse_obj(core.debug_command("{\"cmd\":\"ping\"}"))
  assert_eq(ping.get("ok"), Some(Json::boolean(true)))
  assert_eq(ping.get("pong"), Some(Json::boolean(true)))

  let diff1 = parse_obj(core.debug_command("{\"cmd\":\"view_model_diff\"}"))
  assert_eq(diff1.get("ok"), Some(Json::boolean(true)))

  ignore(core.debug_command("{\"cmd\":\"trace_start\"}"))
  let d1 = parse_obj(
    core.debug_command(
      "{\"cmd\":\"dispatch\",\"event\":{\"type\":\"add\",\"text\":\"beta\"}}",
    ),
  )
  assert_eq(d1.get("ok"), Some(Json::boolean(true)))

  let diff2 = parse_obj(core.debug_command("{\"cmd\":\"view_model_diff\"}"))
  let diff2_str = Json::object(diff2).stringify()
  assert_true(diff2_str.contains("items.1"))
  assert_true(diff2_str.contains("beta"))

  ignore(
    core.debug_command("{\"cmd\":\"dispatch\",\"event\":{\"type\":\"fetch\"}}"),
  )
  let settle1 = parse_obj(core.debug_command("{\"cmd\":\"settle\"}"))
  assert_eq(settle1.get("settled"), Some(Json::boolean(false)))
  assert_eq(settle1.get("pending_effects"), Some(Json::number(1.0)))

  let pending = parse_obj(core.debug_command("{\"cmd\":\"pending_effects\"}"))
  assert_true(Json::object(pending).stringify().contains("storage.get"))

  ignore(core.debug_command("{\"cmd\":\"resolve\",\"id\":1,\"result\":\"ok\"}"))
  let settle2 = parse_obj(core.debug_command("{\"cmd\":\"wait_settle\"}"))
  assert_eq(settle2.get("settled"), Some(Json::boolean(true)))

  let wait_eq = parse_obj(
    core.debug_command(
      "{\"cmd\":\"wait_for\",\"path\":\"status\",\"equals\":\"done:ok\"}",
    ),
  )
  assert_eq(wait_eq.get("matched"), Some(Json::boolean(true)))

  let wait_idx = parse_obj(
    core.debug_command(
      "{\"cmd\":\"wait_for\",\"path\":\"items.1\",\"contains\":\"bet\"}",
    ),
  )
  assert_eq(wait_idx.get("matched"), Some(Json::boolean(true)))

  ignore(
    core.debug_command("{\"cmd\":\"set_env\",\"env\":{\"viewport_width\":375}}"),
  )
  let env_res = parse_obj(core.debug_command("{\"cmd\":\"env\"}"))
  assert_true(Json::object(env_res).stringify().contains("\"compact\":true"))

  let stats = parse_obj(core.debug_command("{\"cmd\":\"stats\"}"))
  assert_eq(stats.get("dispatches"), Some(Json::number(2.0)))
  assert_eq(stats.get("resolves"), Some(Json::number(1.0)))

  let stop = parse_obj(core.debug_command("{\"cmd\":\"trace_stop\"}"))
  assert_eq(stop.get("count"), Some(Json::number(4.0)))

  let replay = parse_obj(core.debug_command("{\"cmd\":\"trace_replay\"}"))
  assert_eq(replay.get("ok"), Some(Json::boolean(true)))
  assert_eq(replay.get("verified"), Some(Json::boolean(true)))
  assert_eq(replay.get("replayed"), Some(Json::number(4.0)))
  assert_eq(replay.get("pending_effects"), Some(Json::number(0.0)))
  let replay_vm = Json::object(replay).stringify()
  assert_true(replay_vm.contains("done:ok"))
  assert_true(replay_vm.contains("beta"))
}

///|
test "mid-session trace_start checkpoints state and replay detects rev mismatches or stale resolves" {
  let core = @core.Core::new(debug_test_spec())
  ignore(core.snapshot())

  ignore(
    core.debug_command(
      "{\"cmd\":\"dispatch\",\"event\":{\"type\":\"add\",\"text\":\"pre\"}}",
    ),
  )
  ignore(
    core.debug_command("{\"cmd\":\"dispatch\",\"event\":{\"type\":\"fetch\"}}"),
  )

  let started = parse_obj(core.debug_command("{\"cmd\":\"trace_start\"}"))
  assert_eq(started.get("from_initial"), Some(Json::boolean(false)))
  assert_eq(
    started.get("start_rev"),
    Some(Json::number(core.rev().to_double())),
  )

  ignore(
    core.debug_command("{\"cmd\":\"resolve\",\"id\":1,\"result\":\"mid\"}"),
  )
  ignore(
    core.debug_command(
      "{\"cmd\":\"dispatch\",\"event\":{\"type\":\"add\",\"text\":\"post\"}}",
    ),
  )
  ignore(core.debug_command("{\"cmd\":\"trace_stop\"}"))

  let replay = parse_obj(core.debug_command("{\"cmd\":\"trace_replay\"}"))
  assert_eq(replay.get("verified"), Some(Json::boolean(true)))
  assert_eq(replay.get("errors"), Some(Json::array([])))
  assert_eq(replay.get("replayed"), Some(Json::number(2.0)))
  assert_eq(replay.get("final_rev"), Some(Json::number(core.rev().to_double())))
  let replay_str = Json::object(replay).stringify()
  assert_true(replay_str.contains("pre"))
  assert_true(replay_str.contains("post"))
  assert_true(replay_str.contains("done:mid"))

  let tampered = parse_obj(
    core.debug_command(
      "{\"cmd\":\"trace_replay\",\"entries\":[{\"op\":\"dispatch\",\"event\":{\"type\":\"add\",\"text\":\"x\"},\"rev_after\":999},{\"op\":\"resolve\",\"id\":42,\"result\":{},\"rev_after\":2}]}",
    ),
  )
  assert_eq(tampered.get("verified"), Some(Json::boolean(false)))
  assert_eq(tampered.get("replayed"), Some(Json::number(0.0)))
  guard tampered.get("errors") is Some(Array(errs)) else {
    fail("expected errors array")
  }
  assert_eq(errs.length(), 2)
}

///|
test "local replay catches output drift even with matching revision numbers" {
  let mut label = "original"
  let spec = debug_test_spec()
  let core = @core.Core::new({
    ..spec,
    view_slices: fn(_, _) { { "label": Json::string(label) } },
  })
  ignore(core.debug_command("{\"cmd\":\"trace_start\"}"))
  ignore(core.snapshot())
  ignore(core.dispatch(AddItem("x")))
  ignore(core.debug_command("{\"cmd\":\"trace_stop\"}"))
  let first = parse_obj(core.debug_command("{\"cmd\":\"trace_replay\"}"))
  assert_eq(first["verified"], Json::boolean(true))
  assert_eq(first["compared_final_state"], Json::boolean(true))
  label = "different"
  let drift = parse_obj(core.debug_command("{\"cmd\":\"trace_replay\"}"))
  assert_eq(drift["final_rev"], first["final_rev"])
  assert_eq(drift["verified"], Json::boolean(false))
  assert_true(
    drift["errors"].stringify().contains("final state mismatch: slices"),
  )
}

///|
test "debug rejects malformed trace metadata and fractional effect ids without side effects" {
  let core = @core.Core::new(debug_test_spec())
  ignore(core.snapshot())
  ignore(core.dispatch(Fetch))
  let invalid = parse_obj(
    core.debug_command("{\"cmd\":\"resolve\",\"id\":1.9}"),
  )
  assert_eq(invalid["ok"], Json::boolean(false))
  assert_eq(core.pending_effects().length(), 1)
  let bad_shape = parse_obj(
    core.debug_command("{\"cmd\":\"trace_replay\",\"entries\":{}}"),
  )
  assert_eq(bad_shape["ok"], Json::boolean(false))
  let malformed =
    #|{"cmd":"trace_replay","entries":[{"op":"dispatch","event":{"type":"fetch"},"seq":2},{"op":"resolve","id":1.9},{"op":"set_env","env":{},"rev_after":1.5},{"op":"set_env","env":{},"rev_after":"1"},{"op":"typed_dispatch"}]}
  let report = parse_obj(core.debug_command(malformed))
  assert_eq(report["verified"], Json::boolean(false))
  assert_eq(report["replayed"], Json::number(0.0))
  guard report["errors"] is Array(errors) else { fail("missing errors") }
  assert_eq(errors.length(), 5)
  assert_eq(core.pending_effects().length(), 1)
}

///|
test "portable JSON replay rebuilds selectors, without touching the live runtime" {
  let core = @core.Core::with_slices(
    debug_test_spec(),
    {
      "status": @core.Slice::select(fn(m, _) { m.status }, Json::string),
      "compact": @core.Slice::select(fn(_, e) { e.is_compact() }, Json::boolean),
    },
    mirror=true,
  )
  ignore(core.snapshot())
  ignore(core.debug_command("{\"cmd\":\"trace_start\"}"))
  ignore(core.dispatch_json("[{\"type\":\"fetch\"}]"))
  ignore(core.resolve(1, "\"done\""))
  ignore(core.set_env_json("{\"viewport_width\":320}"))
  ignore(core.debug_command("{\"cmd\":\"trace_stop\"}"))
  let exported = parse_obj(core.debug_command("{\"cmd\":\"trace_export\"}"))
  let expected = core.view_model()
  ignore(core.set_env_json("{}"))
  let cmd = Json::object({
    "cmd": Json::string("trace_replay"),
    "entries": exported["entries"],
  })
  let result = parse_obj(core.debug_command(cmd.stringify()))
  assert_eq(result["verified"], Json::boolean(true))
  assert_eq(result["replayed"], Json::number(3.0))
  assert_eq(result["view_model"], expected)
  assert_true(core.view_model() != expected)
}

///|
test "debug command rejects invalid inputs cleanly" {
  let core = @core.Core::new(debug_test_spec())
  let bad_json = parse_obj(core.debug_command("{bad"))
  assert_eq(bad_json.get("ok"), Some(Json::boolean(false)))
  let missing_cmd = parse_obj(core.debug_command("{}"))
  assert_eq(missing_cmd.get("ok"), Some(Json::boolean(false)))
  let unknown = parse_obj(core.debug_command("{\"cmd\":\"nope\"}"))
  assert_eq(unknown.get("ok"), Some(Json::boolean(false)))
  let bad_ev = parse_obj(
    core.debug_command("{\"cmd\":\"dispatch\",\"event\":{\"type\":\"bad\"}}"),
  )
  assert_eq(bad_ev.get("ok"), Some(Json::boolean(false)))
}
