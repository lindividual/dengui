///|
fn[Model, Event] detached(
  core : @core.Core[Model, Event],
  request : @core.HostRequest,
) -> String {
  let step = match request {
    Snapshot => core.snapshot()
    Dispatch(event) =>
      match core.dispatch_json(event) {
        Ok(step) => step
        Err(message) =>
          return Json::object({
            "version": 2,
            "ok": false,
            "error": Json(message),
          }).stringify()
      }
    Resolve(id, json) => core.resolve(id, json)
    SetEnvironment(env) => core.set_env_json(env)
  }
  step.to_json_value().stringify()
}

///|
fn wire_runtime(mirror : Bool) -> @core.Core[PropModel, PropEvent] {
  let base = prop_spec()
  let spec = {
    ..base,
    init: () => {
      (base.init)().and_effect(
        @core.effect_timer_after(10, _ => Some(Bump)).with_timeout(20, () => {
          Some(Tick)
        }),
      )
    },
    view_slices: (m, _) => {
      let values : Map[String, Json] = Map([])
      if m.counter % 2 == 0 {
        values["a\u0000/\"🌙"] = if m.counter % 4 == 0 {
          Json::null()
        } else {
          Json::object({ "escaped": Json("\u0007\\\n\t") })
        }
      }
      values
    },
    decode_event: json => {
      match json {
        True => Ok(ToggleSub(true))
        False => Ok(ToggleSub(false))
        String(room) => Ok(SwitchRoom(room))
        _ => (base.decode_event)(json)
      }
    },
  }
  @core.Core::with_slices(
    spec,
    {
      "z\n\\\"": @core.Slice::select((m, _) => m.room, Json::string),
      "rows": @core.Slice::interactive_rows(
        (m, env) => (m.counter, env.locale),
        count=_ => 1000000,
        item=(_, address) => {
          Ok({
            value: address.event("open"),
            action: Some(("open", { "type": "bump" })),
          })
        },
      ),
    },
    mirror~,
  )
}

///|
test "host steps match detached bytes across cold calls, removal, rows, effects and trace" {
  let row =
    #|{"$dengui_row":{"key":"rows","generation":1,"index":999999,"id":"open"}}
  let bump = "{\"type\":\"bump\"}"
  let cases : Array[@core.HostRequest] = [
    Snapshot,
    Snapshot,
    Dispatch(row),
    Dispatch(row),
    Resolve(1, "true"),
    Resolve(2, "stale"),
    Dispatch("true"),
    Dispatch("\"a\\n\\\"🌳\""),
    Dispatch("false"),
    Dispatch(bump),
    Dispatch(bump),
    Dispatch("[true, \"a\", false]"),
    Dispatch("[]"),
    Dispatch("[true, null]"),
    SetEnvironment("{\"locale\":\"zh\",\"viewport_width\":380}"),
    SetEnvironment("invalid"),
    Dispatch("bad JSON"),
    Dispatch("{\"type\":\"unknown\\n\\\"\"}"),
    Resolve(-1, "null"),
  ]
  for mirror in [true, false] {
    for
      first in [
        @core.Snapshot,
        Dispatch(bump),
        SetEnvironment("{}"),
        Resolve(1, "{}"),
      ] {
      let a = wire_runtime(mirror)
      let b = wire_runtime(mirror)
      assert_eq(a.host_step(first), detached(b, first))
      ignore(a.debug_command("{\"cmd\":\"trace_start\"}"))
      for request in cases {
        let encoded = a.host_step(request)
        assert_eq(encoded, detached(b, request))
        ignore(@json.parse(encoded))
      }
      ignore(a.debug_command("{\"cmd\":\"trace_stop\"}"))
      let reply = parse_obj(a.debug_command("{\"cmd\":\"trace_replay\"}"))
      assert_eq(reply["verified"], Json(true))
      assert_eq(reply["view_model"], a.view_model())
    }
  }
}

///|
test "quickcheck host replies stay byte-identical for arbitrary keys, values and edits" {
  @qc.quick_check_fn(
    fn(input : (String, Array[Int32])) {
      let (key, ops) = input
      let spec = prop_spec()
      let make = () => {
        @core.Core::with_slices(
          spec,
          Map([
            (
              key,
              @core.Slice::select((m, _) => (m.room, m.counter), k => Json(k)),
            ),
          ]),
          mirror=true,
        )
      }
      let a = make()
      let b = make()
      for n in ops {
        let req : @core.HostRequest = match n & 7 {
          0 => Snapshot
          1 => SetEnvironment(Json::object({ "locale": Json(key) }).stringify())
          2 =>
            Dispatch(
              Json::object({ "type": "search", "q": Json(key) }).stringify(),
            )
          3 => Dispatch("{\"type\":\"cancel_search\"}")
          4 => Resolve((n & 15) + 1, "{}")
          5 => Dispatch(key)
          _ => Dispatch("{\"type\":\"bump\"}")
        }
        if a.host_step(req) != detached(b, req) {
          return false
        }
      }
      true
    },
    max_success=100,
    max_size=24,
  )
}

///|
test "host_step matches detached bytes for control chars, quotes, slashes and unicode keys" {
  let keys = ["", "plain", "a\"b\\c/d", "月光🌙\tline\nnext\r"]
  for code in 0..<32 {
    keys.push(code.unsafe_to_char().to_string() + "k")
  }
  let spec = prop_spec()
  for key in keys {
    let make = () => {
      @core.Core::with_slices(
        spec,
        Map([(key, @core.Slice::select((m, _) => m.counter, n => Json(n)))]),
        mirror=true,
      )
    }
    let a = make()
    let b = make()
    assert_eq(a.host_step(Snapshot), detached(b, Snapshot))
    assert_eq(
      a.host_step(Dispatch("{\"type\":\"bump\"}")),
      detached(b, Dispatch("{\"type\":\"bump\"}")),
    )
    assert_eq(a.host_step(Dispatch(key)), detached(b, Dispatch(key)))
  }
}

///|
test "mirrored patches need a full initial slice and a full view_model on every step" {
  let make = () => {
    let render = (n : Int32) => Json::object({ "count": Json(n) })
    let slice = @core.Slice::select_with_patch(
      (m : PropModel, _) => m.counter,
      n => n,
      render,
      n => render(n).stringify(),
      (_, n, _) => {
        let patch = Json::object({ "$values": render(n) })
        Patch(patch, patch.stringify())
      },
    )
    @core.Core::with_slices(prop_spec(), Map([("counter", slice)]), mirror=true)
  }
  for snapshot_first in [false, true] {
    let a = make()
    let b = make()
    if snapshot_first {
      assert_eq(a.host_step(Snapshot), detached(b, Snapshot))
    }
    for _ in 0..<2 {
      let bump = @core.HostRequest::Dispatch("{\"type\":\"bump\"}")
      assert_eq(a.host_step(bump), detached(b, bump))
    }
  }
}

///|
test "select_with_wire matches select parity across contramap and interleaved dispatch" {
  let spec = prop_spec()
  let encode_json = (pair : (String, Int32)) => {
    Json::object({ "room": Json(pair.0), "counter": Json(pair.1) })
  }
  let encode_wire = (pair : (String, Int32)) => encode_json(pair).stringify()
  let make_wire = (mirror : Bool) => {
    let base = @core.Slice::select_with_wire(
      (m : (String, Int32), _) => m,
      encode_json,
      encode_wire,
    )
    @core.Core::with_slices(
      spec,
      Map([("wire", base.contramap(m => (m.room, m.counter)))]),
      mirror~,
    )
  }
  let make_plain = (mirror : Bool) => {
    @core.Core::with_slices(
      spec,
      Map([
        (
          "wire",
          @core.Slice::select((m, _) => (m.room, m.counter), encode_json),
        ),
      ]),
      mirror~,
    )
  }
  for mirror in [false, true] {
    let a = make_wire(mirror)
    let b = make_plain(mirror)
    assert_eq(a.host_step(Snapshot), detached(b, Snapshot))
    assert_eq(
      a.host_step(Dispatch("{\"type\":\"bump\"}")),
      detached(b, Dispatch("{\"type\":\"bump\"}")),
    )
    // Unchanged slice on second snapshot / no-op env update
    assert_eq(a.host_step(Snapshot), detached(b, Snapshot))
    assert_eq(
      a.host_step(
        Dispatch("{\"type\":\"search\",\"q\":\"月\\\"光\\\\🌙\"}"),
      ),
      detached(
        b,
        Dispatch("{\"type\":\"search\",\"q\":\"月\\\"光\\\\🌙\"}"),
      ),
    )
    // Interleaved typed dispatch uses normal Json path (wire_only restored)
    let typed = a.dispatch(Bump)
    let ref_typed = b.dispatch(Bump)
    assert_eq(typed.to_json_value(), ref_typed.to_json_value())
    if mirror {
      assert_eq(a.view_model(), b.view_model())
    }
    assert_eq(a.host_step(Snapshot), detached(b, Snapshot))
  }
}
