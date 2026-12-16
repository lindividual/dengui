///|
fn cyclic_nav_app() -> @core.Core[String, String] {
  @ui.app(init=() => @core.pure("inbox"), update=(tab, _) => @core.pure(tab), view=(
    tab,
    _,
  ) => {
    let nav = @ui.navigation(
      "tabs",
      Literal("Tabs"),
      [
        @ui.destination("inbox", Literal("Inbox"), "inbox"),
        @ui.destination("settings", Literal("Settings"), "settings"),
      ],
      selected=tab,
    )
    let open_help = @ui.ui_button(
      "help",
      Literal("Help"),
      @ui.ui_open_sheet("help_sheet"),
    )
    let secret_field = @ui.text_field(
      "secret_input",
      Literal("Secret"),
      "private_field_value",
    )
    let confirm_reset = @ui.ui_button(
      "reset",
      Literal("Reset"),
      @ui.ui_event("private_reset_event", confirm={
        title: Literal("Reset all?"),
        body: None,
        confirm_label: Literal("Reset now"),
        cancel_label: None,
        destructive: true,
      }),
    )
    @ui.ui_page(
      "screen_" + tab,
      Literal("Tab: " + tab),
      [
        @ui.grid([
          @ui.ui_section("controls", [
            Button(open_help),
            secret_field,
            Button(confirm_reset),
          ]),
          @ui.ui_section("extra", [Divider]),
        ]),
      ],
      navigation=nav,
      sheets=[
        {
          id: "help_sheet",
          title: Literal("Help Sheet"),
          sections: [@ui.ui_section("sheet_body", [Divider])],
        },
      ],
    )
  })
}

///|
test "explore discovers tabs, sheets, and confirmation without running destructive confirms or leaking secrets" {
  let app = cyclic_nav_app()
  guard @driver.Driver::new(app) is Ok(driver) else { fail("missing driver") }
  let before_rev = driver.command({ "cmd": "state" })
  let report = driver.command({
    "cmd": "explore",
    "widths": [390, 1024],
    "expect": {
      "ok": true,
      "passed": true,
      "truncated": false,
      "audit_conflicts": 0,
      "errors": [],
      "contrast_problems": [],
      "screens": ["screen_inbox", "screen_settings"],
      "sheets": ["help_sheet"],
    },
  })
  assert_true(report is { "ok": true, .. }, msg=report.stringify())
  // Must discover: inbox, inbox+help, inbox+confirm, settings, settings+help, settings+confirm -> 6 states
  assert_true(report is { "visited": 6, .. }, msg=report.stringify())
  let serialized = report.stringify()
  assert_false(serialized.contains("private_field_value"))
  assert_false(serialized.contains("private_reset_event"))
  assert_false(serialized.contains("event_json"))
  // Live driver state and revision remain untouched.
  assert_eq(driver.command({ "cmd": "state" }), before_rev)
  assert_eq(app.model(), "inbox")
  // Check multi-width layout predictions appear on non-confirm states.
  assert_true(
    report
    is {
      "states": [
        {
          "index": 0,
          "depth": 0,
          "path": [],
          "contrast_passed": true,
          "layouts": [
            { "width": 390, "columns": [1], .. },
            { "width": 1024, "columns": [2], .. },
          ],
          ..
        },
        ..,
      ],
      ..
    },
    msg=report.stringify(),
  )
}

///|
test "explore with include_destructive explores post-confirm states" {
  let app : @core.Core[String, String] = @ui.app(
    init=() => @core.pure("idle"),
    update=(next, _) => @core.pure(next),
    view=(m, _) => {
      let wipe = @ui.ui_button(
        "wipe",
        Literal("Wipe"),
        @ui.ui_event("wiped", confirm={
          title: Literal("Confirm wipe"),
          body: None,
          confirm_label: Literal("Yes"),
          cancel_label: None,
          destructive: true,
        }),
      )
      @ui.ui_page("home", Literal(m), [
        @ui.stack([@ui.ui_section("actions", [Button(wipe)])]),
      ])
    },
  )
  let safe_res = @driver.run(app, [
    { "cmd": "explore", "expect": { "visited": 2, "passed": true } },
  ])
  assert_true(safe_res is { "ok": true, .. }, msg=safe_res.stringify())

  let full_res = @driver.run(
    @ui.app(
      init=() => @core.pure("idle"),
      update=(next, _) => @core.pure(next),
      view=(m, _) => {
        let wipe = @ui.ui_button(
          "wipe",
          Literal("Wipe"),
          @ui.ui_event("wiped", confirm={
            title: Literal("Confirm wipe"),
            body: None,
            confirm_label: Literal("Yes"),
            cancel_label: None,
            destructive: true,
          }),
        )
        @ui.ui_page("home", Literal(m), [
          @ui.stack([@ui.ui_section("actions", [Button(wipe)])]),
        ])
      },
    ),
    [
      {
        "cmd": "explore",
        "include_destructive": true,
        "expect": { "visited": 4, "passed": true },
      },
    ],
  )
  assert_true(full_res is { "ok": true, .. }, msg=full_res.stringify())
}

///|
test "explore truncates unbounded state spaces cleanly" {
  let app : @core.Core[Int32, Int32] = @ui.app(
    init=() => @core.pure(0),
    update=(d, n) => @core.pure(n + d),
    view=(n, _) => {
      let inc = @ui.ui_button("inc", Literal("Inc"), @ui.ui_event(1))
      @ui.ui_page("counter", Literal("Count \{n}"), [
        @ui.stack([@ui.ui_section("actions", [Button(inc)])]),
      ])
    },
  )
  let res = @driver.run(app, [
    {
      "cmd": "explore",
      "max_states": 3,
      "max_depth": 10,
      "expect": { "visited": 3, "truncated": true, "passed": true },
    },
    {
      "cmd": "explore",
      "max_states": 50,
      "max_depth": 1,
      "expect": { "visited": 2, "truncated": true, "passed": true },
    },
  ])
  assert_true(res is { "ok": true, .. }, msg=res.stringify())
}

///|
test "explore with include_rows opens detail from paged rows" {
  let app : @core.Core[Int32, Int32] = @ui.app(
    init=() => @core.pure(-1),
    update=(id, _) => @core.pure(id),
    view=(selected, _) => {
      @ui.ui_page(
        "list",
        Literal(if selected >= 0 { "Item \{selected}" } else { "All items" }),
        [],
        rows="items",
        selected_row?=if selected >= 0 { Some("row-\{selected}") } else { None },
      )
    },
    slices={
      "items": @rows.source((s, _) => s, count=_ => 2, item=(_, i) => {
        @ui.ui_row("row-\{i}", Literal("Row \{i}"), action=@ui.ui_event(i))
      }),
    },
  )
  let res = @driver.run(app, [
    {
      "cmd": "explore",
      "include_rows": true,
      "expect": { "visited": 3, "truncated": false, "passed": true },
    },
  ])
  assert_true(res is { "ok": true, .. }, msg=res.stringify())
}

///|
test "explore flags contrast failures and rejects invalid options" {
  let bad_palette : @ui.UiPalette = {
    ..@ui.UiStyle::default().light,
    ink: 0xffffff,
    page: 0xffffff,
  }
  let bad_style : @ui.UiStyle = {
    ..@ui.UiStyle::default(),
    light: bad_palette,
  }
  let app : @core.Core[Int32, Int32] = @ui.app(
    init=() => @core.pure(0),
    update=(_, n) => @core.pure(n),
    view=(_, _) => @ui.ui_page("styled", Literal("Bad"), [], style=bad_style),
  )
  guard @driver.Driver::new(app) is Ok(driver) else { fail("missing driver") }
  let res = driver.command({
    "cmd": "explore",
    "expect": { "ok": true, "passed": false, "visited": 1 },
  })
  assert_true(
    res is { "ok": true, "passed": false, "contrast_problems": [_, ..], .. },
    msg=res.stringify(),
  )
  let bad_cmds : Array[Json] = [
    { "cmd": "explore", "max_states": 0 },
    { "cmd": "explore", "max_states": 101 },
    { "cmd": "explore", "max_depth": -1 },
    { "cmd": "explore", "max_depth": 13 },
    { "cmd": "explore", "max_actions_per_state": 0 },
    { "cmd": "explore", "include_destructive": "yes" },
    { "cmd": "explore", "include_rows": 1 },
    { "cmd": "explore", "contrast": "no" },
    { "cmd": "explore", "contrast_minimum": 0.5 },
    { "cmd": "explore", "widths": [] },
    { "cmd": "explore", "widths": [-10] },
  ]
  for invalid in bad_cmds {
    assert_true(driver.command(invalid) is { "ok": false, .. })
  }
}
