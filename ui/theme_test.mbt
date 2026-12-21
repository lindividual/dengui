///|
fn save_button(id : String) -> @ui.UiItem {
  Button(@ui.ui_button(id, Literal("Save"), @ui.ui_event(42), role=Primary))
}

///|
fn button_theme() -> @ui.UiTheme {
  let primary = @ui.button_style(preset=Filled, radius=24, min_height=52)
    .on(Apple, material=Glass)
    .on(MacOS, radius=18)
    .on(Android, radius=20)
    .on(Web, min_height=50)
  @ui.theme().button(Primary, primary)
}

///|
fn button_page(title : String) -> @ui.UiLayout {
  @ui.ui_page("buttons", Literal(title), [
    @ui.stack([@ui.ui_section("main", [save_button("save")])]),
    @ui.compose(
      "custom",
      @ui.column([
        @ui.item(save_button("copy"))
        .content(c => c.label())
        .button_style(@ui.button_style(radius=8).on(IOS, material=Solid)),
        @ui.item(save_button("cancel")).style(Outlined),
      ]).button_style(@ui.button_style(min_height=60)),
    ),
  ])
}

///|
fn appearance(page : Json, section : Int32, index : Int32) -> Json raise {
  guard page is { "sections": Array(groups), .. } &&
    groups[section] is { "items": Array(items), .. } &&
    items[index] is { "button": { "appearance": value, .. }, .. } else {
    fail("missing button appearance")
  }
  value
}

///|
test "button theme fixture for all hosts" (t : @test.Test) {
  let page = button_page("Actions").with_theme(button_theme())
  t.writeln(page.to_json_string())
  t.snapshot(filename="button_theme.json")
}

///|
test "role, platform, container and leaf cascade independently without changing actions" {
  let page = button_page("Actions").with_theme(button_theme())
  let json = page.to_json_value()
  assert_eq(page.to_json_string(), json.stringify())
  let primary = appearance(json, 0, 0)
  assert_true(
    primary
    is {
      "base": { "preset": "filled", "radius": 24, "min_height": 52, .. },
      "ios": { "material": "glass", "radius": 24, .. },
      "macos": { "material": "glass", "radius": 18, .. },
      "android": { "radius": 20, .. },
      "web": { "min_height": 50, .. },
      ..
    },
  )
  assert_true(
    appearance(json, 1, 0)
    is {
      "ios": {
        "preset": "filled",
        "material": "solid",
        "radius": 8,
        "min_height": 60,
        ..
      },
      "macos": { "material": "glass", "radius": 8, .. },
      "web": { "min_height": 60, .. },
      ..
    },
  )
  assert_true(
    appearance(json, 1, 1)
    is { "base": { "preset": "outlined", "min_height": 60, .. }, .. },
  )
  let session = @ui.UiSession::new()
  assert_eq(session.present_json(json), Ok(()))
  assert_true(
    session.command({ "cmd": "activate", "id": "copy", "rev": 1 })
    is { "ok": true, .. },
  )
  let next = button_page("Changed").with_theme(button_theme())
  assert_true(page.diff_values_patch(next) is Some(_))
  assert_true(page.diff_values_patch(button_page("Changed")) is None)
  guard json is { "sections": [section, ..], .. } else {
    fail("missing section")
  }
  assert_eq(
    @ui.UiSection::from_json_value(section),
    Ok(page.screen.sections[0]),
  )
}

///|
test "app theme provides defaults for page overrides and sheets, preserving legacy control presets" {
  let runtime : @core.Core[Int32, Int32] = @ui.app(
    theme=button_theme(),
    init=() => @core.pure(0),
    update=(v, _) => @core.pure(v),
    view=(_, _) => {
      @ui.ui_page("p", Literal("Test"), [
        @ui.compose("controls", @ui.item(save_button("one")).style(Plain)),
      ])
      .with_theme(@ui.theme().button(Primary, @ui.button_style(radius=7)))
      .present_sheet(
        {
          id: "sheet",
          title: Literal("Sheet"),
          sections: [@ui.ui_section("body", [save_button("two")])],
        },
        on_dismiss=0,
      )
    },
  )
  let page = runtime.snapshot().slices["main"]
  guard page is { "sheets": [sheet], .. } else { fail("missing sheet") }
  assert_true(
    appearance(page, 0, 0)
    is {
      "ios": { "preset": "plain", "radius": 7, "material": "glass", .. },
      ..
    },
  )
  assert_true(
    appearance(sheet, 0, 0)
    is { "ios": { "preset": "filled", "material": "glass", .. }, .. },
  )
}

///|
test "malformed appearance rejected and unstyled buttons stay unchanged" {
  let section = @ui.ui_section("main", [save_button("save")]).to_json_value()
  guard section is { "items": [{ "button": Object(button), .. }], .. } else {
    fail("missing button")
  }
  assert_false(button.contains("appearance"))
  for
    invalid in [
      Json::object({ "base": { "radius": -1 } }),
      Json::object({ "base": { "material": "unknown" } }),
      Json::object({ "base": {}, "unknown": {} }),
      Json::object({ "ios": { "preset": "plain" } }),
    ] {
    button["appearance"] = invalid
    assert_true(@ui.UiSection::from_json_value(section) is Err(_))
  }
}

///|
test "web button paints inherit independently and survive semantic decoding" {
  let style = @ui.button_style(foreground=@ui.paint(0x111111)).on(
    Web,
    background=@ui.paint(0xeeeeee, dark=0xdddddd),
  )
  let page = button_page("Actions").with_theme(
    @ui.theme().button(Primary, style),
  )
  let json = page.to_json_value()
  let look = appearance(json, 0, 0)
  assert_true(
    look
    is {
      "web": {
        "foreground": { "light": 1118481, .. },
        "background": { "dark": 14540253, .. },
        ..
      },
      ..
    },
  )
  let session = @ui.UiSession::new()
  assert_true(session.present_layout(page) is Ok(_))
  if look is { "web": { "background": Object(p), .. }, .. } {
    p["opacity"] = 101
  }
  assert_true(session.present_json(json) is Err(_))
}
