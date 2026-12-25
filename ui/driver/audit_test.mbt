///|
fn auditing_core() -> @core.Core[Int32, Int32] {
  @ui.app(
    init=() => {
      @core.with_effect(
        0,
        @core.effect_db_migrate(
          [@core.db_migration(1, [@core.db_stmt("private schema")])],
          on_result=Some(_ => None),
        ),
      )
    },
    update=(_, count) => {
      @core.with_effect(
        count,
        @core.effect_db_query("private query", params=["private parameter"], _ => {
          None
        }),
      )
    },
    subscriptions=(_, _) => [@core.sub_network("private key", _ => None)],
    view=(_, _) => {
      @ui.ui_page("audit", Literal("Records"), [
        @ui.stack([
          @ui.ui_section("actions", [
            Button(@ui.ui_button("read", Literal("Read"), @ui.ui_event(1))),
          ]),
        ]),
      ])
    },
  )
}

///|
test "audit reports a cross-step overlap without exposing request contents" {
  let report = @driver.run(auditing_core(), [
    {
      "cmd": "audit",
      "expect": { "passed": true, "settled": false, "pending_effects": 1 },
    },
    { "cmd": "activate", "id": "read", "rev": "current" },
    {
      "cmd": "audit",
      "expect": {
        "passed": false,
        "pending_effects": 2,
        "active_subscriptions": 1,
        "conflict_count": 1,
        "conflicts": [
          { "migration_id": 1, "operation_id": 3, "kind": "db.query" },
        ],
      },
    },
    {
      "cmd": "resolve",
      "rev": "current",
      "id": 3,
      "kind": "db.query",
      "result": {},
    },
    {
      "cmd": "resolve",
      "rev": "current",
      "id": 1,
      "kind": "db.migrate",
      "result": {},
    },
    {
      "cmd": "audit",
      "expect": { "settled": true, "passed": false, "pending_effects": 0 },
    },
    { "cmd": "audit", "expect": { "passed": true } },
  ])
  guard report is { "ok": false, "failed_step": 6, "steps": Array(steps), .. } else {
    fail(report.stringify())
  }
  assert_true(
    steps[6]
    is {
      "ok": false,
      "passed": false,
      "settled": true,
      "conflicts": [{ "kind": "db.query", .. }],
      ..
    },
  )
  assert_false(report.stringify().contains("private"))
}

///|
test "audit is bounded and read-only, and an ordered migration stays clean" {
  let driver = @driver.Driver::new(auditing_core()).unwrap()
  for _ in 0..<35 {
    guard driver.command({ "cmd": "state" }) is { "rev": rev, .. } else {
      fail("missing revision")
    }
    assert_true(
      driver.command({ "cmd": "activate", "rev": rev, "id": "read" })
      is { "ok": true, .. },
    )
  }
  let first = driver.command({ "cmd": "audit" })
  assert_eq(first, driver.command({ "cmd": "audit" }))
  assert_true(
    first is { "conflict_count": 35, "conflicts": Array(items), .. } &&
    items.length() == 32,
  )
  let good = @driver.run(auditing_core(), [
    {
      "cmd": "resolve",
      "rev": "current",
      "id": 1,
      "kind": "db.migrate",
      "result": {},
    },
    { "cmd": "activate", "rev": "current", "id": "read" },
    {
      "cmd": "audit",
      "expect": { "passed": true, "conflict_count": 0, "conflicts": [] },
    },
  ])
  assert_true(good is { "ok": true, .. }, msg=good.stringify())
}

///|
test "driver exposes simulate_host_var and audits custom_slots and effects" {
  let core : @core.Core[Int32, Int32] = @ui.app(
    init=() => @core.pure(0),
    update=(d, n) => @core.pure(n + d),
    view=(_, _) => {
      let parallax = @ui.ui_host_binding(
        Scroll(id="feed", channel="offset_y"),
        @ui.ui_host_interpolate([(0.0, 1.0), (200.0, 0.2)]),
        Opacity,
      )
      let time_uniform = @ui.ui_host_binding(
        Clock(id="bg", channel="elapsed_sec"),
        @ui.ui_host_clamp(scale=1.0, offset=0.0, min=0.0, max=60.0),
        ShaderUniform("u_time"),
      )
      let hero = @ui.custom_slot(
          "wave_canvas",
          "wave_data",
          Literal("Audio waveform"),
          ratio=2.0,
        )
        .bind_host_vars([parallax])
        .effect(
          "liquid_glass",
          uniforms=[@ui.ui_uniform_float("u_blur", 8.0)],
          bindings=[time_uniform],
        )
      @ui.ui_page("studio", Literal("Studio"), [@ui.compose("hero_sec", hero)])
    },
  )
  let report = @driver.run(core, [
    {
      "cmd": "simulate_host_var",
      "vars": { "scroll:feed:offset_y": 100.0, "clock:bg:elapsed_sec": 3.0 },
      "expect": {
        "targets": [
          {
            "source": "scroll:feed:offset_y",
            "target": "opacity",
            "value": 0.6,
          },
          {
            "source": "clock:bg:elapsed_sec",
            "target": "uniform:u_time",
            "value": 3.0,
            "effect_id": "liquid_glass",
          },
        ],
      },
    },
    {
      "cmd": "audit",
      "expect": {
        "passed": true,
        "effects": [{ "id": "liquid_glass", "bindings_count": 1 }],
        "custom_slots": [
          {
            "id": "wave_canvas",
            "slice": "wave_data",
            "ratio": 2.0,
            "has_fallback": true,
            "fallback": "Audio waveform",
          },
        ],
      },
    },
  ])
  assert_true(report is { "ok": true, .. }, msg=report.stringify())
}
