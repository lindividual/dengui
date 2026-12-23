///|
test "DGW2 string table, BVAL, and Core::host_step_binary_v2 round-trip" {
  let spec : @core.AppSpec[Int32, String] = @core.AppSpec::new(
    init=fn() { @core.pure(0) },
    update=fn(ev, n) {
      match ev {
        "inc" => @core.pure(n + 1)
        "fx" =>
          @core.with_effects(n + 1, [
            @core.effect(
              "storage.get",
              Json::object({ "key": Json::string("k") }),
              on_result=Some(fn(_) { None }),
            ),
          ])
        _ => @core.pure(n)
      }
    },
    view_model=fn(n, _) { Json::object({ "step": Json(n) }) },
    decode_event=fn(raw) {
      match raw {
        { "event": String("inc" | "fx" as s), .. } => Ok(s)
        _ => Err("bad event")
      }
    },
  )
  let core = @core.Core::with_slices(spec, {
    "meta": @core.Slice::select(
      fn(n, _) { n },
      fn(n) {
        Json::object({
          "label": Json::string("step-\{n}"),
          "ratio": Json::number(n.to_double() * 0.5),
          "ok": Json::boolean(n > 0),
        })
      },
    ),
  })

  let snap = core.host_step_binary_v2(Snapshot)
  guard @core.decode_step_dgw2(snap) is Ok(f1) else {
    fail("failed to decode DGW2 snapshot")
  }
  assert_true(f1.ok && f1.changed)
  assert_eq(f1.rev, 1)
  assert_eq(f1.view_model, Some(Json::object({ "step": Json(0) })))
  assert_true(f1.slices.length() == 1)
  assert_true(
    f1.slices[0]
    is Value(
      "meta",
      { "label": "step-0", "ratio": Number(0.0, ..), "ok": False, .. }
    ),
  )

  let fx = core.host_step_binary_v2(Dispatch("{\"event\":\"fx\"}"))
  guard @core.decode_step_dgw2(fx) is Ok(f2) else {
    fail("failed to decode DGW2 effect step")
  }
  assert_eq(f2.rev, 2)
  assert_eq(f2.pending_effects, 1)
  assert_eq(f2.effects.length(), 1)
  assert_true(f2.effects[0] is { "kind": "storage.get", .. })

  let err = core.host_step_binary_v2(Dispatch("{\"bad\":true}"))
  guard @core.decode_step_dgw2(err) is Ok(f3) else {
    fail("failed to decode DGW2 error")
  }
  assert_false(f3.ok)
  assert_eq(f3.error, Some("bad event"))
}
