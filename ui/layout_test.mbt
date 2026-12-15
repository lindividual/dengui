///|
test "invalid presentations are atomic and removal closes even a matching static sheet" {
  let session = @ui.UiSession::new()
  let sheet : @ui.UiSheet = {
    id: "post",
    title: Literal("Post"),
    sections: [],
  }
  let page = @ui.ui_page("home", Literal("Home"), [])
  let detail = page.present_sheet(sheet, on_dismiss=42)
  assert_true(page.screen.sheets.is_empty())
  assert_eq(session.present_layout(detail), Ok(()))
  for
    bad in [
      Json::null(),
      { "id": "missing", "on_dismiss": { "event": 5 } },
      { "id": "post", "on_dismiss": {} },
      { "id": "post", "on_dismiss": { "event": 1, "other": 2 } },
    ] {
    let next = detail.to_json_value()
    guard next is Object(fields) else { fail("expected a page") }
    fields["presentation"] = bad
    assert_true(session.present_json(next) is Err(_))
    assert_true(
      session.command({ "cmd": "state" }) is { "sheet": "post", "rev": 1, .. },
    )
  }
  let state = session.command({ "cmd": "dismiss", "rev": 1 })
  assert_true(state is { "event_json": { "event": 42, .. }, "sheet": Null, .. })
  assert_eq(session.present_json(detail.to_json_value()), Ok(()))
  assert_eq(session.present(detail.screen), Ok(()))
  assert_true(session.command({ "cmd": "state" }) is { "sheet": Null, .. })
}

///|
fn adaptive_page() -> @ui.UiLayout {
  let sections = Array::makei(4, i => {
    @ui.ui_section("s\{i}", [
      Button(@ui.ui_button("b\{i}", Literal("Go"), @ui.ui_event(i))),
    ])
  })
  @ui.ui_page("feed", Literal("News"), [
    @ui.stack([sections[0]], motion=@ui.motion(180, [Fade, Scale(97)])),
    @ui.stack([]),
    @ui.grid(
      sections[1:].to_owned(),
      columns=3,
      min_column=240,
      motion=@ui.motion(300, [Rise(8), Rise(4)], curve=Linear),
    ),
  ])
}

///|
test "layout query honors the content cap, gap, font scale and reduced motion" {
  let s = @ui.UiSession::new()
  let page = adaptive_page()
  let raw = page.to_json_value()
  assert_eq(@ui.UiScreen::from_json_value(raw), Ok(page.screen))
  assert_eq(s.present_json(raw), Ok(()))
  let before = s.inspect_ui()
  for
    (width, cols) in [(1, 1), (531, 1), (532, 2), (791, 2), (792, 3), (4096, 3)] {
    let result = s.command(
      Json::object({ "cmd": "layout", "width": Json(width) }),
    )
    guard result
      is {
        "groups": [
          {
            "sections": ["s0"],
            "columns": 1,
            "motion": { "scale": 97, "fade": true, .. },
            ..
          },
          {
            "sections": ["s1", "s2", "s3"],
            "columns": n,
            "motion": { "rise": 4, "curve": "Linear", .. },
            ..
          },
        ],
        ..
      } else {
      fail(result.stringify())
    }
    assert_eq(n, Json(cols))
  }
  let scaled = s.command({
    "cmd": "layout",
    "width": 4096,
    "font_scale": 1.5,
    "reduce_motion": true,
  })
  assert_true(
    scaled
    is {
      "groups": [
        { "motion": { "ms": 0, .. }, .. },
        { "columns": 2, "motion": { "ms": 0, .. }, .. },
      ],
      ..
    },
  )
  for
    cmd in [
      Json::object({ "cmd": "layout" }),
      { "cmd": "layout", "width": -1 },
      { "cmd": "layout", "width": 800, "font_scale": 0 },
      { "cmd": "layout", "width": 800, "reduce_motion": "no" },
    ] {
    assert_true(s.command(cmd) is { "ok": false, .. })
  }
  assert_eq(s.inspect_ui(), before)
  assert_true(
    s.command({ "cmd": "activate", "rev": 1, "id": "b3" })
    is { "event_json": { "event": 3, .. }, .. },
  )
  s.clear()
  assert_true(
    s.command({ "cmd": "layout", "width": 800 }) is { "ok": false, .. },
  )
}

///|
test "invalid layouts fail atomically and legacy presentations drop stale layout" {
  let s = @ui.UiSession::new()
  let page = adaptive_page()
  let query : Json = { "cmd": "layout", "width": 1000 }
  assert_eq(s.present_json(page.to_json_value()), Ok(()))
  let before = s.command(query)
  guard page.to_json_value() is Object(obj) else { fail("missing screen") }
  for
    bad in [
      Json::array([]),
      Json::null(),
      { "not": "an array" },
      [
        {
          "columns": 42,
          "min_column": 240,
          "count": 4,
          "motion": Json(@ui.motion(100, [])),
        },
      ],
    ] {
    obj["layout"] = bad
    assert_true(s.present_json(Json::object(obj)) is Err(_))
    assert_eq(s.command(query), before)
  }
  obj.remove("style")
  assert_true(s.present_json(Json::object(obj)) is Err(_))
  assert_true(s.present_json(Json::null()) is Err(_))
  assert_eq(s.present_json(page.screen.to_json_value()), Ok(()))
  assert_true(s.command(query) is { "groups": [{ "columns": 1, .. }], .. })
  assert_eq(s.present_json(page.screen.styled(page.style)), Ok(()))
  assert_true(s.command(query) is { "groups": [{ "columns": 2, .. }], .. })
  assert_eq(s.present(page.screen), Ok(()))
  assert_true(s.command(query) is { "ok": false, .. })
}

///|
test "typed page layout agrees with the wire and survives section edits" {
  let page = adaptive_page()
  let typed = @ui.UiSession::new()
  let wire = @ui.UiSession::new()
  assert_eq(typed.present_layout(page), Ok(()))
  assert_eq(wire.present_json(page.to_json_value()), Ok(()))
  let query : Json = { "cmd": "layout", "width": 1024, "font_scale": 1.5 }
  let expected = wire.command(query)
  assert_eq(typed.command(query), expected)
  page.screen.sections[0] = page.screen.sections[1]
  assert_true(typed.present_layout(page) is Err(_))
  page.screen.sections.clear()
  assert_true(typed.present_layout(page) is Err(_))
  assert_eq(typed.command(query), expected)
}

///|
test "motion bounds and screen-wide opt out" {
  let effect = @ui.motion(4500, [Rise(-999), Scale(999)])
  assert_eq((effect.ms, effect.rise, effect.scale), (1000, -128, 150))
  let page = @ui.ui_page(
    "feed",
    Literal("News"),
    [@ui.grid(adaptive_page().screen.sections, columns=0, motion=effect)],
    style={ ..@ui.UiStyle::default(), motion_ms: 0, },
  )
  assert_true(
    page.to_json_value()
    is { "layout": [{ "columns": 1, "motion": { "ms": 0, .. }, .. }], .. },
  )
  let session = @ui.UiSession::new()
  assert_eq(session.present_json(page.to_json_value()), Ok(()))
}

///|
test "page row source validation is atomic for typed and wire pages" {
  let page = @ui.ui_page("p", Literal("Page"), [], rows="items")
  let session = @ui.UiSession::new()
  assert_true(session.present_layout(page) is Ok(_))
  assert_true(
    session.present_layout(@ui.ui_page("bad", Literal("Bad"), [], rows=""))
    is Err(_),
  )
  guard page.to_json_value() is Object(payload) else { fail("no payload") }
  for bad in [Json::null(), Json(1), Json(""), Json(true)] {
    payload["row_source"] = bad
    assert_true(session.present_json(Json::object(payload)) is Err(_))
  }
  assert_true(
    session.command({ "cmd": "state" })
    is { "rev": 1, "row_source": "items", .. },
  )
  assert_true(
    session.present_json(@ui.ui_page("p", Literal("Page"), []).to_json_value())
    is Ok(_),
  )
  assert_false(
    session.command({ "cmd": "state" }).stringify().contains("row_source"),
  )
}

///|
test "a detail shares control IDs only with a visible parent" {
  let page = adaptive_page()
  let detail : @ui.UiSheet = {
    id: "post",
    title: Literal("Post"),
    sections: [page.screen.sections[0]],
  }
  let env = @core.Environment::default()
  let present = (width, scale) => {
    page.present_detail(
      detail,
      env={ ..env, viewport_width: width, font_scale: scale, },
      on_dismiss=0,
    )
  }
  let session = @ui.UiSession::new()
  assert_eq(session.present_layout(present(803.99, 1.0)), Ok(()))
  assert_true(session.present_layout(present(804.0, 1.0)) is Err(_))
  assert_true(
    session.present_json(present(804.0, 1.0).to_json_value()) is Err(_),
  )
  assert_true(session.command({ "cmd": "state" }) is { "rev": 1, .. })
  assert_true(
    session.command({ "cmd": "control", "id": "b1" }) is { "ok": false, .. },
  )
  assert_eq(session.present_layout(present(804.0, 1.25)), Ok(()))
  let page = page.present_detail(
    { ..detail, sections: [], },
    env={ ..env, viewport_width: 804.0, },
    on_dismiss=0,
  )
  assert_eq(session.present_layout(page), Ok(()))
  assert_true(
    session.command({ "cmd": "control", "id": "b1" }) is { "ok": true, .. },
  )
  assert_true(
    session.command({ "cmd": "activate", "id": "b1", "rev": 3 })
    is { "split": true, "event_json": { "event": 1, .. }, .. },
  )
  let malformed = page.to_json_value()
  guard malformed is { "presentation": Object(raw), .. } else {
    fail("missing presentation")
  }
  raw["split"] = "true"
  assert_true(session.present_json(malformed) is Err(_))
  assert_true(session.command({ "cmd": "state" }) is { "split": true, .. })
}

///|
test "typed measurement returns safe-relative tracks without touching screen data" {
  let page = adaptive_page()
  let env = {
    ..@core.Environment::default(),
    viewport_width: 872.0,
    safe_area_leading: 52.0,
    safe_area_trailing: 28.0,
    reduce_motion: true,
  }
  guard page.measure(env) is Ok(plan) else { fail("measurement") }
  assert_eq(plan.safe_width, 792)
  assert_eq(plan.content_leading, 16)
  assert_eq(plan.content_width, 760)
  assert_eq(plan.groups[1].row_count, 1)
  assert_eq(plan.groups[1].columns, 3)
  assert_eq(plan.groups[1].motion.ms, 0)
  assert_true(
    plan.section("s2")
    is Some({ group: 1, row: 0, column: 1, leading: 276.0, width: 240.0, }),
  )
  assert_true(plan.section("s4") is None)
  let large = { ..env, font_scale: 1.5, }
  guard page.measure(large) is Ok(two) else { fail("larger type") }
  assert_eq(two.groups[1].row_count, 2)
  assert_true(
    two.section("s3")
    is Some({ group: 1, row: 1, column: 0, leading: 16.0, width: 370.0, }),
  )
  assert_eq(page.style.columns(large, limit=3, min_column=240), 2)
  let huge = { ..env, viewport_width: 1280.0, }
  guard page.measure(huge) is Ok(capped) else { fail("wide") }
  assert_eq(capped.content_leading, 96)
  assert_eq(capped.content_width, 1008)
  let tiny = { ..env, viewport_width: 81.0, }
  guard page.measure(tiny) is Ok(small) else { fail("tiny") }
  assert_eq(small.content_width, 0)
  assert_eq(small.groups[0].columns, 1)
  ignore(page.screen.sections.pop())
  assert_true(page.measure(env) is Err(_))
  assert_eq(plan.groups[1].sections, ["s1", "s2", "s3"])
}

///|
test "measuring a selection divides the safe content into two independent panes" {
  let env = {
    ..@core.Environment::default(),
    viewport_width: 884.0,
    safe_area_leading: 52.0,
    safe_area_trailing: 28.0,
  }
  let detail : @ui.UiSheet = {
    id: "selected",
    title: Literal("Selected"),
    sections: [],
  }
  let page = adaptive_page().present_detail(detail, env~, on_dismiss=0)
  guard page.measure(env) is Ok(plan) else { fail("split") }
  assert_true(plan.split)
  assert_eq(plan.pane_width, 392)
  assert_eq(plan.content_width, 360)
  assert_eq(plan.groups[1].columns, 1)
  let session = @ui.UiSession::new()
  assert_eq(session.present_layout(page), Ok(()))
  assert_true(
    session.command({ "cmd": "layout", "width": 804 })
    is {
      "pane_width": 392,
      "content_leading": 16,
      "content_width": 360,
      "gap": 20,
      "groups": [_, { "columns": 1, "row_count": 3, "column_width": 360, .. }],
      ..
    },
  )
}

///|
test "shared grid boundaries and accessibility preferences" (t : @test.Test) {
  let page = adaptive_page()
  let cases = []
  for
    i, (width, scale) in [
      (320.0, 1.0),
      (531.75, 1.0),
      (532.0, 1.0),
      (531.75, 0.875),
      (532.0, 0.875),
      (791.75, 1.0),
      (792.0, 1.0),
      (793.5, 1.0),
      (651.75, 1.25),
      (652.0, 1.25),
      (971.75, 1.25),
      (972.0, 1.25),
      (1024.0, 1.5),
      (1600.0, 1.0),
      (1600.0, 2.5),
    ] {
    let reduced = i % 2 == 1
    let env = {
      ..@core.Environment::default(),
      viewport_width: width,
      font_scale: scale,
      reduce_motion: reduced,
    }
    guard page.measure(env) is Ok(plan) else { fail("measure") }
    let g = plan.groups[1]
    assert_eq(g.columns, page.style.columns(env, limit=3, min_column=240))
    assert_true(g.columns == 1 || g.column_width >= 240 * scale.max(1))
    let sample : Json = {
      "width": Json(width),
      "font_scale": Json(scale),
      "reduce_motion": Json(reduced),
      "columns": Json(g.columns),
      "column_width": Json(g.column_width),
      "ms": Json(g.motion.ms),
    }
    cases.push(sample)
  }
  let fixture : Json = { "page": page.to_json_value(), "cases": Json(cases) }
  t.writeln(fixture.stringify(indent=2))
  t.snapshot(filename="grid.json")
}

///|
test "ui_page carries validated route projection and portable motion theme" (
  t : @test.Test,
) {
  let nav : @navigation.Navigation[String, String, String] = @navigation.Navigation::new(
      "explore", "home",
    )
    .add_tab("saved", "library")
    .push("detail")
  let routes = @ui.navigation(
    "routes",
    Literal("Sections"),
    [
      @ui.destination("explore", Literal("Explore"), "explore", icon=Home),
      @ui.destination("saved", Literal("Saved"), "saved", icon=Bookmark),
    ],
    selected="explore",
  )
  let theme = @motion.MotionTheme::new(card_ms=460, corner=18)
  let summary = @ui.ui_section("summary", [
    @ui.ui_row("lead", Literal("Reading Story"), subtitle=Literal("Chapter 2")),
  ])
  let default_page = @ui.ui_page(
    "detail",
    Literal("Story"),
    [@ui.stack([summary])],
    navigation=routes,
    route=nav.projection(),
  )
  let default_raw = default_page.to_json_value()
  assert_true(default_raw is { "route": _, .. })
  assert_false(default_raw is { "allows_exit": _, .. })
  assert_false(default_raw is { "motion_theme": _, .. })

  let page = @ui.ui_page(
    "detail",
    Literal("Story"),
    [@ui.stack([summary])],
    navigation=routes,
    route=nav.projection(),
    allows_exit=true,
    motion_theme=theme,
  )
  let session = @ui.UiSession::new()
  assert_eq(session.present_layout(page), Ok(()))
  assert_true(
    session.command({ "cmd": "layout", "width": 390 })
    is {
      "route": { "tab": 0, "path": [1, 3], "retained": [1, 3, 2], .. },
      "allows_exit": true,
      "motion_theme": { "card_ms": 460, "corner": 18, .. },
      ..
    },
  )

  let raw = page.to_json_value()
  assert_eq(session.present_json(raw), Ok(()))

  // Misconfigured typed layout without route
  assert_true(
    session.present_layout(
      @ui.ui_page("bad", Literal("Bad"), [], allows_exit=true),
    )
    is Err(_),
  )

  // Invalid JSON variants must be rejected atomically
  for
    mutate in [
      fn(obj : Map[String, Json]) {
        obj.remove("layout") |> ignore
        obj.remove("navigation") |> ignore
      },
      fn(obj : Map[String, Json]) { obj["route"] = { "path": [] } },
      fn(obj : Map[String, Json]) {
        obj.remove("route") |> ignore
        obj["allows_exit"] = true
      },
      fn(obj : Map[String, Json]) { obj["allows_exit"] = "yes" },
      fn(obj : Map[String, Json]) {
        obj["motion_theme"] = {
          "route_ms": 10,
          "tab_ms": 240,
          "card_ms": 420,
          "fade_ms": 220,
          "press_ms": 75,
          "release_ms": 320,
          "press_percent": 96,
          "parallax_percent": 26,
          "corner": 22,
        }
      },
    ] {
    let bad = page.to_json_value()
    guard bad is Object(fields) else { fail("expected object") }
    mutate(fields)
    assert_true(session.present_json(Json::object(fields)) is Err(_))
  }

  t.writeln(raw.stringify(indent=2))
  t.snapshot(filename="route_page.json")
}
