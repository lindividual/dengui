///|
fn bar_page(selecting~ : Bool, floating~ : Bool = true) -> @ui.UiLayout {
  let nav = @ui.navigation(
    "routes",
    Literal("Browse"),
    [
      @ui.destination("one", Literal("Inbox"), 1, icon=Mail),
      @ui.destination("two", Literal("Sent"), 2, icon=Globe),
    ],
    selected="two",
  )
  let toolbar = if selecting {
    Some(
      @ui.floating_toolbar("tools", @ui.UiText::key("mail.selection"), [
        @ui.ui_button("copy", Literal("Copy"), @ui.ui_event(3), disabled=true),
        @ui.ui_button(
          "move",
          Literal("Move"),
          @ui.ui_event(4, confirm={
            title: Literal("Move messages?"),
            body: None,
            confirm_label: Literal("Move"),
            cancel_label: None,
            destructive: false,
          }),
        ),
      ]),
    )
  } else {
    None
  }
  @ui.ui_page(
    "mail",
    Literal("Mail"),
    [@ui.stack([@ui.ui_section("messages", [Divider])])],
    navigation=if floating { nav.floating() } else { nav.style(BottomBar) },
    toolbar?,
  )
}

///|
test "floating bars use the ordinary wire, buttons and action gate" {
  let session = @ui.UiSession::new()
  let page = bar_page(selecting=false)
  let docked = bar_page(selecting=false, floating=false)
  assert_false(docked.to_json_string().contains("floating_bars"))
  assert_eq(page.to_json_string(), page.to_json_value().stringify())
  assert_true(@ui.UiLayout::diff_values_patch(docked, page) is None)
  assert_eq(session.present_layout(page), Ok(()))
  assert_true(
    session.command({ "cmd": "control", "id": "two" })
    is { "control": { "role": "destination", "selected": true, .. }, .. },
  )
  let active = bar_page(selecting=true)
  assert_eq(active.to_json_string(), active.to_json_value().stringify())
  assert_eq(@ui.collect_i18n_keys(active.screen), ["mail.selection"])
  assert_eq(session.present_json(active.to_json_value()), Ok(()))
  assert_true(
    session.command({ "cmd": "activate", "id": "one", "rev": 2 })
    is { "ok": false, .. },
  )
  assert_true(
    session.command({ "cmd": "activate", "id": "copy", "rev": 2 })
    is { "ok": false, .. },
  )
  assert_true(
    session.command({ "cmd": "activate", "id": "move", "rev": 2 })
    is { "ok": true, "confirm": Object(_), .. },
  )
  assert_eq(session.present_layout(page), Ok(()))
  assert_true(
    session.command({ "cmd": "control", "id": "move" }) is { "ok": false, .. },
  )
  assert_true(
    session.command({ "cmd": "control", "id": "two" })
    is { "control": { "selected": true, .. }, .. },
  )
}

///|
test "toolbar alone is independent of content columns" {
  let page = @ui.ui_page(
    "editor",
    Literal("Editor"),
    [@ui.stack([@ui.ui_section("body", [Divider])])],
    toolbar=@ui.floating_toolbar("tools", Literal("Edit"), [
      @ui.ui_button("undo", Literal("Undo"), @ui.ui_event(9)),
    ]),
  )
  let session = @ui.UiSession::new()
  assert_eq(session.present_json(page.to_json_value()), Ok(()))
  guard page.measure(@core.Environment::default()) is Ok(metrics) else {
    fail("missing layout")
  }
  assert_eq(metrics.groups.length(), 1)
  assert_eq(metrics.groups[0].sections, ["body"])
  assert_true(
    session.command({ "cmd": "activate", "id": "undo", "rev": 1 })
    is { "event_json": { "event": 9, .. }, .. },
  )
}

///|
test "malformed bar references cannot consume content or replace a live page" {
  let session = @ui.UiSession::new()
  assert_eq(session.present_layout(bar_page(selecting=false)), Ok(()))
  let before = session.inspect_ui()
  for
    invalid in [
      Json::null(),
      {},
      { "navigation": "absent" },
      { "toolbar": "routes" },
      { "navigation": "routes", "toolbar": "messages" },
      { "navigation": "routes", "toolbar": "routes" },
    ] {
    guard bar_page(selecting=true).to_json_value() is Object(obj) else {
      fail("page")
    }
    obj["floating_bars"] = invalid
    assert_true(session.present_json(Json::object(obj)) is Err(_))
  }
  assert_true(
    session.present_layout(
      @ui.ui_page(
        "empty",
        Literal("Editor"),
        [],
        toolbar=@ui.floating_toolbar("tools", Literal("Edit"), []),
      ),
    )
    is Err(_),
  )
  assert_eq(session.inspect_ui(), before)
}

///|
test "floating selection fixture for native hosts" (t : @test.Test) {
  t.writeln(bar_page(selecting=true).to_json_string())
  t.snapshot(filename="floating_bars.json")
}
