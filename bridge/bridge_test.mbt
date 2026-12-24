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
  // Before registration, calls must return structured error JSON/binary cleanly.
  let pre = @bridge.snapshot()
  assert_true(pre.contains("\"ok\":false"))
  assert_true(@bridge.dispatch("{}").contains("\"ok\":false"))
  assert_true(@bridge.resolve(1, "{}").contains("\"ok\":false"))
  assert_true(@bridge.set_env("{}").contains("\"ok\":false"))
  assert_true(@bridge.debug("{}").contains("\"ok\":false"))
  assert_true(@bridge.read_rows("rows", 0, 1, 1).contains("\"ok\":false"))
  guard @core.decode_step_dgw2(@bridge.snapshot_bin()) is Ok(pre_snap_bin) else {
    fail("expected valid unregistered binary snapshot")
  }
  assert_true(!pre_snap_bin.ok)
  guard @core.decode_step_dgw2(@bridge.dispatch_bin(b"{}")) is Ok(pre_disp_bin) else {
    fail("expected valid unregistered binary dispatch")
  }
  assert_true(!pre_disp_bin.ok)
  guard @core.decode_step_dgw2(@bridge.resolve_bin(1, b"{}")) is Ok(pre_res_bin) else {
    fail("expected valid unregistered binary resolve")
  }
  assert_true(!pre_res_bin.ok)
  guard @core.decode_step_dgw2(@bridge.set_env_bin(b"{}")) is Ok(pre_env_bin) else {
    fail("expected valid unregistered binary set_env")
  }
  assert_true(!pre_env_bin.ok)
  guard @core.decode_row_page_binary(@bridge.read_rows_bin("rows", 0, 1, 1))
    is Ok(pre_rows_bin) else {
    fail("expected valid unregistered binary read_rows")
  }
  assert_true(!pre_rows_bin.ok)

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

  // Binary DGW2 bridge parity checks
  let bin_core = @core.Core::with_slices(mini_spec(), {
    "count": @core.Slice::select(fn(m, _) { m.value }, fn(v) {
      Json::number(v.to_double())
    }),
    "rows": @core.Slice::rows(fn(m, _) { m.value }, count=fn(_) { 5 }, item=fn(
      k,
      i,
    ) {
      Json(k + i)
    }),
  })
  @bridge.register_core(bin_core)
  guard @core.decode_step_dgw2(@bridge.snapshot_bin()) is Ok(bsnap) else {
    fail("expected valid binary snapshot")
  }
  assert_true(bsnap.ok)
  assert_eq(bsnap.rev, 1)
  assert_true(bsnap.changed)
  guard @core.decode_step_dgw2(
    @bridge.dispatch_bin(@utf8.encode("{\"type\":\"bump\"}")),
  )
    is Ok(bd1) else {
    fail("expected valid binary dispatch")
  }
  assert_true(bd1.ok)
  assert_eq(bd1.rev, 2)
  assert_true(bd1.changed)
  guard @core.decode_step_dgw2(
    @bridge.dispatch_bin(@utf8.encode("{\"type\":\"bad\"}")),
  )
    is Ok(b_err) else {
    fail("expected valid binary error frame")
  }
  assert_true(!b_err.ok)
  guard @core.decode_row_page_binary(@bridge.read_rows_bin("rows", 1, 2, 2))
    is Ok(bpage) else {
    fail("expected valid binary row page")
  }
  assert_true(bpage.ok)
  assert_eq(bpage.offset, 1)
  assert_eq(bpage.total, 5)
  assert_eq(bpage.next_offset, Some(3))
  assert_eq(bpage.items.length(), 2)
  guard @core.decode_step_dgw2(
    @bridge.dispatch_bin(@utf8.encode("{\"type\":\"ask\"}")),
  )
    is Ok(b_ask) else {
    fail("expected valid binary ask")
  }
  assert_true(b_ask.ok)
  assert_eq(b_ask.pending_effects, 1)
  guard @core.decode_step_dgw2(@bridge.resolve_bin(1, @utf8.encode("42")))
    is Ok(b_res) else {
    fail("expected valid binary resolve")
  }
  assert_true(b_res.ok)
  assert_eq(b_res.pending_effects, 0)
  guard @core.decode_step_dgw2(
    @bridge.set_env_bin(@utf8.encode("{\"viewport_width\":375}")),
  )
    is Ok(b_env) else {
    fail("expected valid binary set_env")
  }
  assert_true(b_env.ok)
  // Invalid UTF-8 inputs must fail closed with binary error frames.
  guard @core.decode_step_dgw2(@bridge.dispatch_bin(b"\xff\xfe"))
    is Ok(b_bad_utf8_d) else {
    fail("expected valid binary error frame for invalid dispatch utf8")
  }
  assert_true(!b_bad_utf8_d.ok)
  guard @core.decode_step_dgw2(@bridge.resolve_bin(1, b"\xff\xfe"))
    is Ok(b_bad_utf8_r) else {
    fail("expected valid binary error frame for invalid resolve utf8")
  }
  assert_true(!b_bad_utf8_r.ok)
  guard @core.decode_step_dgw2(@bridge.set_env_bin(b"\xff\xfe"))
    is Ok(b_bad_utf8_e) else {
    fail("expected valid binary error frame for invalid set_env utf8")
  }
  assert_true(!b_bad_utf8_e.ok)
}
