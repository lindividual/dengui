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
  let pre = @bridge.snapshot()
  assert_true(pre.contains("\"ok\":false"))
  assert_true(@bridge.dispatch("{}").contains("\"ok\":false"))
  assert_true(@bridge.resolve(1, "{}").contains("\"ok\":false"))
  assert_true(@bridge.set_env("{}").contains("\"ok\":false"))
  assert_true(@bridge.debug("{}").contains("\"ok\":false"))
  assert_true(@bridge.read_rows("rows", 0, 1, 1).contains("\"ok\":false"))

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

  let sliced = @core.Core::with_slices(
    mini_spec(),
    {
      "count": @core.Slice::select(fn(m, _) { m.value }, fn(v) {
        Json::number(v.to_double())
      }),
    },
    mirror=true,
  )
  @bridge.register_core(sliced)
  assert_true(@bridge.snapshot().contains("\"count\":0"))
  assert_true(@bridge.dispatch("{\"type\":\"bump\"}").contains("\"count\":1"))
  assert_eq(sliced.model().value, 1)
  let lazy_core = @core.Core::with_slices(mini_spec(), {
    "rows": @core.Slice::rows(fn(m, _) { m.value }, count=fn(_) { 10 }, item=fn(
      k,
      i,
    ) {
      Json(k + i)
    }),
  })
  @bridge.register_core(lazy_core)
  ignore(@bridge.snapshot())
  assert_true(@bridge.read_rows("rows", 2, 2, 1).contains("\"items\":[2,3]"))
  ignore(@bridge.dispatch("{\"type\":\"bump\"}"))
  assert_true(@bridge.read_rows("rows", 2, 2, 1).contains("\"ok\":false"))
  assert_true(@bridge.read_rows("rows", 2, 2, 2).contains("\"items\":[3,4]"))
  for
    (offset, limit, generation) in [
      (2, 2, 2),
      (2, 2, 1),
      (-1, 1, 2),
      (10, 3, 2),
    ] {
    assert_eq(
      @bridge.read_rows_value("rows", offset, limit, generation).stringify(),
      @bridge.read_rows("rows", offset, limit, generation),
    )
  }
}
