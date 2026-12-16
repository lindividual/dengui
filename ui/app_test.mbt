///|
test "a typed application skips equivalent updates and keeps selectors independent" {
  let mut rendered = 0
  let extra : Map[String, @core.Slice[String]] = {
    "empty": @core.Slice::select((model, _) => model == "", Json::boolean),
  }
  let runtime : @core.Core[String, String] = @ui.app(
    init=() => @core.pure(""),
    update=(value, _) => @core.pure(value),
    view=(model, env) => {
      rendered += 1
      let field = @ui.text_field("name", Literal("Name"), model)
      @ui.ui_page(
        "profile",
        Literal(if env.is_compact() { "Small" } else { "Large" }),
        [@ui.stack([@ui.ui_section("info", [field])])],
      )
    },
    on_input=(id, input) => {
      match (id, input) {
        ("name", Text(value)) => Ok(value)
        _ => Err("bad field")
      }
    },
    key="profile",
    slices=extra,
  )
  assert_eq(extra.length(), 1)
  let initial = runtime.snapshot()
  assert_true(
    initial.slices.contains("profile") && initial.slices.contains("empty"),
  )
  assert_eq(rendered, 1)
  assert_eq(runtime.dispatch("").changed_slices, [])
  assert_eq(rendered, 1)
  let session = @ui.UiSession::new()
  assert_eq(session.present_json(initial.slices["profile"]), Ok(()))
  let edit = session.command({
    "cmd": "edit",
    "rev": 1,
    "id": "name",
    "value": "月",
  })
  guard edit is { "event_json": event, .. } else { fail("missing edit") }
  guard runtime.dispatch_json(event.stringify()) is Ok(step) else {
    fail("invalid edit")
  }
  assert_eq(step.slices["empty"], Json(false))
  assert_eq(runtime.model(), "月")
  assert_eq(rendered, 2)
  assert_true(runtime.dispatch_json("{\"event\":\"Moon\"}") is Ok(_))
  assert_eq(rendered, 3)
  assert_eq(runtime.model(), "Moon")
  let before = runtime.environment().is_compact()
  let width = if before { 1000 } else { 320 }
  let step = runtime.set_env_json(
    Json::object({ "viewport_width": Json(width) }).stringify(),
  )
  assert_eq(step.changed_slices, ["profile"])
  assert_eq(rendered, 4)
}

///|
// Large application models can hold resources that should never be compared
// or retained by a presentation cache. Only the page input derives Eq.
priv struct BackgroundJob {
  label : String
  ticks : Int32
  format : (Int32) -> String
}

///|
test "a page selects its dependencies independently of the model and subscriptions" {
  let mut views = 0
  let mut ticks = 0
  let runtime : @core.Core[BackgroundJob, Int32] = @ui.app_with_selector(
    init=() => {
      @core.pure({ label: "Initial", ticks: 0, format: n => "Job \{n}", })
    },
    update=(delta, m) => {
      if delta > 0 {
        @core.pure({ ..m, ticks: m.ticks + delta, })
      } else {
        @core.pure({ ..m, label: (m.format)(m.ticks), })
      }
    },
    select=(m, env) => (m.label, env.locale),
    view=input => {
      views += 1
      @ui.ui_page("jobs", Literal(input.0 + input.1), [])
    },
    key="profile",
    subscriptions=(m, _) => {
      if m.ticks > 0 {
        [@core.sub_network("net", _ => None)]
      } else {
        []
      }
    },
    slices={
      "ticks": @core.Slice::select((m, _) => m.ticks, value => {
        ticks += 1
        Json(value)
      }),
    },
  )
  let first = runtime.snapshot()
  assert_eq(first.changed_slices, ["profile", "ticks"])
  let step = runtime.dispatch(3)
  assert_eq(step.changed_slices, ["ticks"])
  assert_eq(step.active_subscriptions, 1)
  assert_eq(step.sub_ops.length(), 1)
  assert_eq((views, ticks), (1, 2))
  for width in 700..<800 {
    let env = { ..runtime.environment(), viewport_width: width.to_double(), }
    assert_false(runtime.set_env(env).changed)
  }
  assert_eq((views, ticks), (1, 2))
  let step = runtime.dispatch(0)
  assert_eq(step.changed_slices, ["profile"])
  assert_eq((views, ticks), (2, 2))
  let step = runtime.set_env({ ..runtime.environment(), locale: "zh", })
  assert_eq(step.changed_slices, ["profile"])
  assert_true(
    step.slices["profile"] is { "$values": { "$title": "Job 3zh", .. }, .. },
  )
  assert_true(runtime.slice_raw("profile") is Some(full) && full.contains("Job 3zh"))
  assert_eq((views, ticks), (3, 2))
}
