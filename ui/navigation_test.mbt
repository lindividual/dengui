///|
fn routes(
  env : @core.Environment,
  selected~ : String = "inbox",
) -> @ui.UiLayout {
  let nav = @ui.navigation(
    "routes",
    @ui.UiText::key("nav.label"),
    [
      @ui.destination("inbox", @ui.UiText::key("nav.inbox"), 1, icon=Chat),
      @ui.destination("library", Literal("Library"), 2, icon=Buildings),
      @ui.destination("archive", Literal("Archive"), 3, disabled=true),
    ],
    selected~,
    env~,
  )
  @ui.ui_page(
    "app",
    Literal("Mail"),
    [
      @ui.grid([
        @ui.ui_section("summary", [Divider]),
        @ui.ui_section("messages", [Divider]),
      ]),
    ],
    navigation=nav,
  )
}

///|
test "navigation shares localized actions, keyboard selection and a fallback section" {
  let env = @core.Environment::default()
  let page = routes(env)
  let value = page.to_json_value()
  assert_eq(@ui.audit_safety(page.screen), [])
  assert_eq(@ui.collect_i18n_keys(page.screen), ["nav.label", "nav.inbox"])
  assert_eq(@ui.UiScreen::from_json_value(value), Ok(page.screen))
  let current = @ui.UiSession::new()
  let installed = @ui.UiSession::new()
  assert_eq(current.present_json(value), Ok(()))
  assert_eq(installed.present_layout(page), Ok(()))
  assert_eq(current.inspect_ui(), installed.inspect_ui())
  assert_true(
    current.command({ "cmd": "control", "id": "inbox" })
    is {
      "navigation": {
        "section": "routes",
        "selected": "inbox",
        "rail_width": 0,
        ..
      },
      "control": { "role": "destination", "selected": true, .. },
      ..
    },
  )
  assert_true(
    current.command({ "cmd": "activate", "id": "archive", "rev": 1 })
    is { "ok": false, "rev": 1, .. },
  )
  assert_true(
    current.command({ "cmd": "activate", "id": "library", "rev": 1 })
    is { "event_json": { "event": 2, .. }, .. },
  )
  assert_eq(current.present_layout(routes(env, selected="library")), Ok(()))
  assert_true(
    current.command({ "cmd": "control", "id": "library" })
    is { "control": { "selected": true, .. }, .. },
  )
  assert_true(
    current.command({ "cmd": "activate", "id": "inbox", "rev": 1 })
    is { "ok": false, .. },
  )
  assert_eq(current.present(page.screen), Ok(()))
  assert_true(
    current.command({ "cmd": "control", "id": "library" })
    is { "control": { "role": "button", .. }, .. },
  )
}

///|
test "unsafe navigation is rejected atomically and does not obscure the previous routes" {
  let session = @ui.UiSession::new()
  let env = @core.Environment::default()
  let page = routes(env)
  assert_eq(session.present_layout(page), Ok(()))
  let before = session.inspect_ui()
  for id in ["archive", "missing"] {
    assert_true(session.present_layout(routes(env, selected=id)) is Err(_))
  }
  for
    bad in [
      Json::null(),
      { "section": "other", "selected": "inbox", "rail_width": 208 },
      { "section": "routes", "selected": "inbox", "rail_width": -8 },
      { "section": "routes", "selected": "inbox", "rail_width": 208.5 },
      { "section": "routes", "selected": "inbox", "rail_width": "208" },
      { "section": "routes", "selected": "inbox", "rail_width": 4294967296 },
      { "section": "routes", "selected": "inbox", "rail_width": 321 },
      { "section": "routes", "selected": "archive", "rail_width": 0 },
    ] {
    guard page.to_json_value() is Object(o) else { fail("expected object") }
    o["navigation"] = bad
    assert_true(session.present_json(Json::object(o)) is Err(_))
  }
  for
    replacement in [
      @ui.UiItem::Divider,
      Button(@ui.destination("inbox", Literal("Duplicate"), 0)),
      Button(@ui.destination("other", Literal(" "), 0)),
    ] {
    let invalid = routes(env)
    invalid.screen.sections[0].items[1] = replacement
    assert_true(session.present_layout(invalid) is Err(_))
  }
  assert_eq(before, session.inspect_ui())
}

///|
test "navigation changes at safe width and text scale, preserves split and stays out of grids" {
  let env = {
    ..@core.Environment::default(),
    viewport_width: 1104,
    safe_area_leading: 52,
    safe_area_trailing: 28,
  }
  assert_eq(@ui.navigation_rail_width(env), 208)
  assert_eq(@ui.navigation_rail_width({ ..env, viewport_width: 1103.5, }), 0)
  assert_eq(@ui.navigation_rail_width({ ..env, font_scale: 1.25, }), 0)
  assert_eq(
    @ui.navigation_rail_width({ ..env, viewport_width: 1360, font_scale: 1.25, }),
    260,
  )
  let session = @ui.UiSession::new()
  let page = routes(env)
  assert_eq(session.present_layout(page), Ok(()))
  guard page.measure(env) is Ok(plan) else { fail("navigation metrics") }
  assert_eq(plan.rail_width, 208)
  assert_eq(plan.section("routes"), None)
  assert_true(
    plan.section("messages")
    is Some({ group: 0, row: 0, column: 1, leading: 626, width: 382, }),
  )
  assert_true(
    session.command({ "cmd": "layout", "width": 1023 })
    is {
      "navigation": { "rail_width": 0, .. },
      "content_leading": 16,
      "groups": [{ "sections": ["summary", "messages"], .. }],
      ..
    },
  )
  let sheet : @ui.UiSheet = {
    id: "thread",
    title: Literal("Thread"),
    sections: [
      @ui.ui_section("routes", [
        Button(@ui.destination("close", Literal("Done"), 0)),
      ]),
    ],
  }
  for width in [804.0, 1023, 1024, 1100] {
    let window = { ..env, viewport_width: width + 80, }
    let detail = routes(window).present_detail(sheet, env=window, on_dismiss=4)
    assert_eq(session.present_layout(detail), Ok(()))
    guard detail.measure(window) is Ok(data) else { fail("no metrics") }
    assert_true(data.split && data.content_width >= 360)
    assert_true(
      session.command({ "cmd": "control", "id": "close" })
      is { "control": { "role": "button", .. }, .. },
    )
    assert_true(
      session.command({ "cmd": "control", "id": "library" })
      is { "control": { "role": "destination", .. }, .. },
    )
  }
  assert_eq(
    session.present_layout(page.present_sheet(sheet, on_dismiss=4)),
    Ok(()),
  )
  assert_false(session.inspect_ui().stringify().contains("navigation"))
  assert_true(
    session.command({ "cmd": "control", "id": "library" })
    is { "ok": false, .. },
  )
  assert_true(
    session.command({ "cmd": "control", "id": "close" })
    is { "control": { "role": "button", .. }, .. },
  )
}

///|
fn primary_routes() -> @ui.UiNavigation {
  @ui.navigation(
    "main",
    Literal("Main"),
    [
      @ui.destination("shop", Literal("Shop"), 1),
      @ui.destination("cart", Literal("Cart"), 2),
      @ui.destination("later", Literal("Later"), 3, disabled=true),
    ],
    selected="cart",
  )
}

///|
fn nav_page(nav : @ui.UiNavigation) -> @ui.UiLayout {
  @ui.ui_page(
    "store",
    Literal("Store"),
    [@ui.stack([@ui.ui_section("body", [Divider])])],
    navigation=nav,
  )
}

///|
fn custom_routes() -> @ui.UiNavigation {
  primary_routes()
  .style(TopBar)
  .content(items => {
    @ui.row([
      @ui.text("brand", Literal("Store")),
      @ui.spacer(),
      @ui.row(
        items.map(it => {
          if it.selected {
            it.label().padding(x=8).radius(4)
          } else {
            it.label()
          }
        }),
        gap=10,
      ),
      @ui.item(
        Button(@ui.ui_button("account", Literal("Account"), @ui.ui_event(4))),
      ),
    ])
  })
}

///|
test "custom navigation fixture for all hosts" (t : @test.Test) {
  t.writeln(nav_page(custom_routes()).to_json_value().stringify())
  t.snapshot(filename="navigation_content.json")
}

///|
test "styles preserve routes and recompute space independently of selection" {
  let env : @core.Environment = {
    ..@core.Environment::default(),
    viewport_width: 1200,
  }
  let session = @ui.UiSession::new()
  let styles : Array[(@ui.UiNavigationStyle, Int32)] = [
    (TopBar, 0),
    (BottomBar, 0),
    (Rail, 80),
    (Sidebar, 208),
    (Menu, 0),
    (Tabs, 0),
    (Automatic, 208),
  ]
  for pair in styles {
    let page = nav_page(primary_routes().style(pair.0))
    guard page.measure(env) is Ok(data) else { fail("failed to measure") }
    assert_eq(data.rail_width, pair.1)
    assert_eq(session.present_json(page.to_json_value()), Ok(()))
    assert_true(
      session.command({ "cmd": "control", "id": "cart" })
      is { "control": { "selected": true, .. }, .. },
    )
  }
  assert_eq(
    nav_page(primary_routes()).screen,
    nav_page(primary_routes().style(Sidebar)).screen,
  )
}

///|
test "custom navigation preserves destination actions and accessory roles" {
  let page = nav_page(custom_routes())
  let session = @ui.UiSession::new()
  assert_eq(session.present_layout(page), Ok(()))
  assert_eq(session.present_json(page.to_json_value()), Ok(()))
  assert_true(
    session.command({ "cmd": "control", "id": "account" })
    is { "control": { "role": "button", .. }, .. },
  )
  assert_true(
    session.command({ "cmd": "control", "id": "cart" })
    is { "control": { "role": "destination", "selected": true, .. }, .. },
  )
  assert_true(
    session.command({ "cmd": "activate", "id": "later", "rev": 2 })
    is { "ok": false, .. },
  )
  assert_true(
    session.command({ "cmd": "activate", "id": "shop", "rev": 2 })
    is { "event_json": { "event": 1, .. }, .. },
  )
  let before = session.inspect_ui()
  let missing = primary_routes().content(items => items[0].label())
  let duplicate = primary_routes().content(items => {
    @ui.row([
      items[0].label(),
      items[0].label(),
      items[1].label(),
      items[2].label(),
    ])
  })
  for bad in [missing, duplicate] {
    assert_true(session.present_layout(nav_page(bad)) is Err(_))
    assert_true(session.present_json(nav_page(bad).to_json_value()) is Err(_))
  }
  let wire = page.to_json_value()
  guard wire is { "navigation": Object(nav), .. } else { fail("navigation") }
  nav["style"] = "unknown"
  assert_true(session.present_json(wire) is Err(_))
  assert_eq(session.inspect_ui(), before)
}

///|
test "automatic navigation follows app environment without an explicit argument" {
  let runtime : @core.Core[Int32, Int32] = @ui.app(
    init=() => @core.pure(0),
    update=(n, _) => @core.pure(n),
    view=(_, _) => nav_page(primary_routes()),
  )
  let env = runtime.environment()
  assert_true(
    runtime.set_env({ ..env, viewport_width: 1250, }).slices["main"]
    is { "navigation": { "rail_width": 208, "selected": "cart", .. }, .. },
  )
  assert_true(
    runtime.set_env({ ..env, viewport_width: 400, }).slices["main"]
    is { "navigation": { "rail_width": 0, "selected": "cart", .. }, .. },
  )
  assert_eq(runtime.model(), 0)
}

///|
test "a replacement label cannot override a route action or disabled state" {
  let nav = primary_routes().content(entries => {
    @ui.row([
      @ui.item(Button(@ui.destination("shop", Literal("Different"), 999))),
      entries[1].label(),
      @ui.item(Button(@ui.destination("later", Literal("Later"), 999))),
    ])
  })
  let session = @ui.UiSession::new()
  assert_eq(session.present_layout(nav_page(nav)), Ok(()))
  assert_true(
    session.command({ "cmd": "activate", "id": "later", "rev": 1 })
    is { "ok": false, .. },
  )
  assert_true(
    session.command({ "cmd": "activate", "id": "shop", "rev": 1 })
    is { "event_json": { "event": 1, .. }, .. },
  )
}
