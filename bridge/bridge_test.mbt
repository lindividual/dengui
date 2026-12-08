///|
priv struct MiniModel {
  value : Int32
}

///|
priv enum MiniEvent {
  Bump
  Ask
  Answered(Int32)
}

///|
fn mini_spec() -> @core.AppSpec[MiniModel, MiniEvent] {
  @core.AppSpec::new(
    init=fn() { @core.pure({ value: 0, }) },
    update=fn(ev, m) {
      match ev {
        Bump => @core.pure({ value: m.value + 1, })
        Ask =>
          @core.with_effect(
            m,
            @core.effect_storage_get("mini", fn(res) {
              match res {
                Number(n, ..) => Some(Answered(n.to_int()))
                _ => None
              }
            }),
          )
        Answered(n) => @core.pure({ value: n, })
      }
    },
    view_model=fn(m, env) {
      Json::object({
        "value": Json::number(m.value.to_double()),
        "compact": Json::boolean(env.is_compact()),
      })
    },
    decode_event=fn(json) {
      guard json is Object(obj) else { return Err("expected object") }
      match obj.get("type") {
        Some(String("bump")) => Ok(Bump)
        Some(String("ask")) => Ok(Ask)
        _ => Err("unknown event")
      }
    },
  )
}

///|
test "bridge unregistered returns error json and registered routes round trips" {
  // Before registration, calls must return structured error JSON cleanly.
  let pre = @bridge.snapshot()
  assert_true(pre.contains("\"ok\":false"))

  let _ = @bridge.register(mini_spec())
  let snap = @bridge.snapshot()
  assert_true(snap.contains("\"rev\":1"))
  assert_true(snap.contains("\"value\":0"))

  let d1 = @bridge.dispatch("{\"type\":\"bump\"}")
  assert_true(d1.contains("\"value\":1"))

  let bad = @bridge.dispatch("{\"type\":\"invalid\"}")
  assert_true(bad.contains("\"ok\":false"))

  let d2 = @bridge.dispatch("{\"type\":\"ask\"}")
  assert_true(d2.contains("\"pending_effects\":1"))

  let r1 = @bridge.resolve(1, "42")
  assert_true(r1.contains("\"value\":42"))
  assert_true(r1.contains("\"pending_effects\":0"))

  let env_res = @bridge.set_env("{\"viewport_width\":375}")
  assert_true(env_res.contains("\"compact\":true"))

  let dbg = @bridge.debug("{\"cmd\":\"ping\"}")
  assert_true(dbg.contains("\"pong\":true"))
}
