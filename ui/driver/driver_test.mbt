///|
fn runtime() -> @core.Core[String, String] {
  @ui.app(
    init=() => @core.pure("initial field value"),
    update=(next, _) => @core.pure(next),
    on_input=(id, input) => {
      match (id, input) {
        ("label", Text(value)) if value != "reject" => Ok(value)
        _ => Err("rejected")
      }
    },
    view=(value, env) => {
      let edit = @ui.text_field("label", Literal("Name"), value)
      let button = @ui.ui_button(
        "save",
        Literal("Save"),
        @ui.ui_event("event body", confirm={
          title: Literal("Save?"),
          body: None,
          confirm_label: Literal("Save"),
          cancel_label: None,
          destructive: false,
        }),
      )
      @ui.ui_page(
        "edit",
        Literal(if env.is_compact() { "Phone" } else { "Window" }),
        [
          @ui.grid(
            [
              @ui.ui_section("form", [edit]),
              @ui.ui_section("actions", [Button(button)]),
            ],
            motion=@ui.motion(200, [Fade]),
          ),
        ],
      )
    },
  )
}

///|
test "step expectations check fields, arrays and escaped names without copying secrets" {
  let app = runtime()
  let result = @driver.run(app, [
    { "cmd": "state", "expect": { "screen": "edit", "sheet": Json::null() } },
    {
      "cmd": "layout",
      "width": 900,
      "expect": { "groups": [{ "columns": 2 }] },
    },
    {
      "cmd": "layout",
      "width": 390,
      "expect": { "groups": [{ "columns": 2 }] },
    },
    { "cmd": "edit", "rev": "current", "id": "label", "value": "must not run" },
  ])
  assert_true(
    result
    is {
      "ok": false,
      "failed_step": 2,
      "steps": [_, _, { "ok": false, "mismatch": "/groups/0/columns", .. }],
      ..
    },
  )
  assert_eq(app.model(), "initial field value")
  guard @driver.Driver::new(runtime()) is Ok(d) else { fail("app") }
  let bad = d.command({
    "cmd": "control",
    "id": "label",
    "expect": { "value": "private probe" },
  })
  assert_true(bad is { "ok": false, "mismatch": "/value", .. })
  assert_false(bad.stringify().contains("initial field value"))
  assert_false(bad.stringify().contains("private probe"))
  assert_true(
    d.command({ "cmd": "state", "expect": { "missing~/field": Json::null() } })
    is { "mismatch": "/missing~0~1field", .. },
  )
  assert_true(
    d.command({ "cmd": "content", "expect": { "items": [] } })
    is { "mismatch": "/items", .. },
  )
  assert_true(
    d.command({ "cmd": "activate", "id": "save", "rev": 1, "expect": [] })
    is { "ok": false, "rev": 1, .. },
  )
  assert_true(
    d.command({ "cmd": "state", "expect": { "confirm": Json::null() } })
    is { "ok": true, .. },
  )
  assert_true(
    d.command({ "cmd": "activate", "id": "save", "rev": 0, "expect": {} })
    is { "ok": false, .. },
  )
}

///|
test "post-dispatch revisions, typed edits and payload-free content" {
  let app = runtime()
  guard @driver.Driver::new(app) is Ok(d) else { fail("no screen") }
  let first = d.command({ "cmd": "content" })
  assert_false(first.stringify().contains("initial field value"))
  assert_false(first.stringify().contains("event body"))
  assert_false(first.stringify().contains("event_json"))
  assert_true(first is { "items": [_, _], .. })
  assert_true(
    d.command({ "cmd": "edit", "rev": 1, "id": "label", "value": "你好" })
    is { "ok": true, "rev": 3, .. },
  )
  assert_eq(app.model(), "你好")
  assert_true(
    d.command({ "cmd": "control", "id": "label" }) is { "value": "你好", .. },
  )
  assert_true(
    d.command({ "cmd": "activate", "rev": 2, "id": "save" })
    is { "ok": false, .. },
  )
  assert_true(
    d.command({ "cmd": "activate", "rev": 3, "id": "save" })
    is { "confirm": Object(_), "rev": 4, .. },
  )
  assert_eq(app.model(), "你好")
  let confirmed = d.command({ "cmd": "confirm", "rev": 4 })
  assert_true(confirmed is { "rev": 6, "event_json"? : None, .. })
  assert_eq(app.model(), "event body")
  assert_true(
    d.command({ "cmd": "edit", "id": "label", "rev": 6, "value": "reject" })
    is { "ok": false, "rev": 7, .. },
  )
  assert_eq(app.model(), "event body")
  assert_true(@driver.Driver::new(app) is Err(_))
  assert_true(@driver.Driver::new(runtime(), key="missing") is Err(_))
}

///|
test "viewport reaches the app, layout overrides are read-only and failures stop replay" {
  let app = runtime()
  let result = @driver.run(app, [
    {
      "cmd": "viewport",
      "rev": "current",
      "width": 390,
      "height": 860,
      "font_scale": 1.5,
      "reduce_motion": true,
    },
    { "cmd": "content" },
    { "cmd": "layout" },
    { "cmd": "layout", "width": 1000, "font_scale": 1, "reduce_motion": false },
    { "cmd": "viewport", "width": 940, "rev": 1 },
    {
      "cmd": "edit",
      "id": "label",
      "value": "should not happen",
      "rev": "current",
    },
  ])
  assert_true(
    result
    is {
      "ok": false,
      "steps": [
        { "ok": true, .. },
        { "title": { "text": "Phone", .. }, .. },
        { "groups": [{ "columns": 1, "motion": { "ms": 0, .. }, .. }], .. },
        { "groups": [{ "columns": 2, "motion": { "ms": 200, .. }, .. }], .. },
        { "ok": false, .. },
      ],
      ..
    },
  )
  assert_eq(app.environment().viewport_width, 390)
  assert_eq(app.model(), "initial field value")
}

///|
test "a landscape viewport lays out using the same safe width as the native grid" {
  let app = runtime()
  let result = @driver.run(app, [
    {
      "cmd": "viewport",
      "rev": 1,
      "width": 874,
      "height": 402,
      "safe_area": { "leading": 62, "trailing": 62, "bottom": 21 },
    },
    { "cmd": "layout" },
    {
      "cmd": "viewport",
      "rev": "current",
      "width": 874,
      "safe_area": Json::empty_object(),
    },
    { "cmd": "layout" },
  ])
  assert_true(
    result
    is {
      "ok": true,
      "steps": [
        { "safe_width": 750, "safe_height": 381, .. },
        { "groups": [{ "columns": 1, .. }], .. },
        { "safe_width": 874, "safe_height": 402, .. },
        { "groups": [{ "columns": 2, .. }], .. },
      ],
      ..
    },
  )
  assert_eq(app.environment().safe_width(), 874)
}

///|
test "validate viewport commands and reject invalid initial pages" {
  guard @driver.Driver::new(runtime()) is Ok(d) else { fail("no screen") }
  let bad : Array[Json] = [
    { "cmd": "viewport", "rev": 1 },
    { "cmd": "viewport", "rev": 1, "width": 0 },
    { "cmd": "viewport", "rev": 1, "width": 800, "height": -2 },
    { "cmd": "viewport", "rev": 1, "width": 800, "font_scale": 0 },
    { "cmd": "viewport", "rev": 1, "width": 800, "reduce_motion": 1 },
    { "cmd": "viewport", "rev": 1, "width": 800, "locale": false },
    { "cmd": "viewport", "rev": 1, "width": 800, "locale": "bad tag" },
    { "cmd": "viewport", "rev": 1, "width": 800, "color_scheme": "black" },
    { "cmd": "viewport", "rev": 1, "width": 800, "safe_area": 10 },
    {
      "cmd": "viewport",
      "rev": 1,
      "width": 800,
      "safe_area": { "leading": -1 },
    },
    {
      "cmd": "viewport",
      "rev": 1,
      "width": 800,
      "safe_area": { "leading": 800 },
    },
    { "cmd": "viewport", "rev": 1, "width": 800, "safe_area": { "left": 90 } },
    {
      "cmd": "viewport",
      "rev": 1,
      "width": 800,
      "height": 20,
      "safe_area": { "bottom": 21 },
    },
  ]
  for command in bad {
    assert_true(d.command(command) is { "ok": false, "rev": 1, .. })
  }
  let app : @core.Core[Int32, Int32] = @ui.app(
    init=() => @core.pure(0),
    update=(n, _) => @core.pure(n),
    view=(_, _) => @ui.ui_page("", Literal("Oops"), []),
  )
  assert_true(@driver.run(app, []) is { "ok": false, .. })
}

///|
test "safe size classes, locale and theme survive an interactive resize" {
  let app = runtime()
  guard @driver.Driver::new(app) is Ok(driver) else { fail("initial page") }
  let next = driver.command({
    "cmd": "viewport",
    "rev": 1,
    "width": 625,
    "height": 502,
    "safe_area": { "top": 24, "trailing": 36 },
    "font_scale": 1.6,
    "reduce_motion": true,
    "locale": "zh_Hans_CN",
    "color_scheme": "dark",
  })
  guard next
    is {
      "ok": true,
      "rev": rev,
      "locale": "zh-Hans-CN",
      "color_scheme": "dark",
      "safe_width": 589,
      "safe_height": 478,
      "font_scale": 1.6,
      "reduce_motion": true,
      "horizontal_size_class": "compact",
      "vertical_size_class": "compact",
      ..
    } else {
    fail(next.stringify())
  }
  let env = app.environment()
  assert_eq(env.horizontal_size_class, "compact")
  assert_eq(env.vertical_size_class, "compact")
  assert_true(
    driver.command({
      "cmd": "viewport",
      "width": 1200,
      "height": 900,
      "rev": rev,
    })
    is {
      "locale": "zh-Hans-CN",
      "color_scheme": "dark",
      "font_scale": 1.6,
      "reduce_motion": true,
      "horizontal_size_class": "regular",
      "vertical_size_class": "regular",
      ..
    },
  )
  let wide = app.environment()
  assert_eq(wide.horizontal_size_class, "regular")
  assert_eq(wide.vertical_size_class, "regular")
}
