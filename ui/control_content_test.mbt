///|
fn preferences(styled~ : Bool = true) -> @ui.UiLayout {
  let action = @ui.ui_event(1, confirm={
    title: Literal("Apply changes?"),
    body: None,
    confirm_label: Literal("OK"),
    cancel_label: Some(Literal("Cancel")),
    destructive: false,
  })
  let save = @ui.item(Button(@ui.ui_button("save", Literal("Save"), action)))
  let locked = @ui.item(
    Button(
      @ui.ui_button("locked", Literal("Locked"), @ui.ui_event(2), disabled=true),
    ),
  )
  let notify = @ui.item(
    Toggle(
      id="notify",
      title=Literal("Notifications"),
      subtitle=None,
      checked=true,
      action=@ui.ui_event(3),
    ),
  )
  let mode = @ui.item(
    Picker(id="mode", title=Literal("Mode"), style=Menu, selected="a", options=[
      { value: "a", label: Literal("Day"), action: @ui.ui_event(4), },
      { value: "b", label: Literal("Night"), action: @ui.ui_event(5), },
    ]),
  )
  let account = @ui.item(
    @ui.ui_row(
      "account",
      Literal("Account"),
      action=@ui.ui_event(6),
      subtitle=Literal("Signed in"),
      value=Literal("Ada"),
    ),
  )
  let controls = if styled {
    @ui.column(
      [
        save
        .style(Filled)
        .content(c => {
          @ui.row([c.label(), @ui.text("hint", Literal("Now"))], gap=6)
        }),
        locked,
        notify
        .content(c => {
          @ui.text(
            c.id,
            if c.selected {
              Literal("On")
            } else {
              Literal("Off")
            },
          )
        })
        .style(Plain),
        mode.content(
          c => {
            @ui.column([
              c.label(),
              @ui.text(
                "mark",
                if c.selected {
                  Literal("Current")
                } else {
                  Literal("Choose")
                },
              ),
            ])
          },
          gap=10,
        ),
        account.content(c => {
          let parts = [c.label()]
          if c.subtitle is Some(subtitle) {
            parts.push(@ui.text("subtitle", subtitle))
          }
          if c.detail is Some(detail) {
            parts.push(@ui.text("detail", detail))
          }
          @ui.column(parts)
        }),
      ],
      gap=12,
    ).style(Outlined)
  } else {
    @ui.column([save, locked, notify, mode, account], gap=12)
  }
  @ui.ui_page("settings", Literal("Settings"), [
    @ui.compose("controls", controls),
  ])
}

///|
test "control content fixture for all hosts" (t : @test.Test) {
  t.writeln(preferences().to_json_value().stringify())
  t.snapshot(filename="control_content.json")
}

///|
test "control appearance preserves actions, confirmation, state and the flat fallback" {
  let page = preferences()
  let flat = preferences(styled=false)
  assert_eq(
    page.screen.sections.map(s => (s.id, s.header, s.footer, s.items)),
    flat.screen.sections.map(s => (s.id, s.header, s.footer, s.items)),
  )
  for typed in [true, false] {
    let session = @ui.UiSession::new()
    assert_eq(
      if typed {
        session.present_layout(page)
      } else {
        session.present_json(page.to_json_value())
      },
      Ok(()),
    )
    assert_true(
      session.command({ "cmd": "control", "id": "notify" })
      is { "control": { "role": "toggle", "selected": true, .. }, .. },
    )
    assert_true(
      session.command({ "cmd": "control", "id": "mode", "option": "a" })
      is { "control": { "role": "option", "selected": true, .. }, .. },
    )
    assert_true(
      session.command({ "cmd": "activate", "id": "locked", "rev": 1 })
      is { "ok": false, .. },
    )
    assert_true(
      session.command({ "cmd": "activate", "id": "save", "rev": 1 })
      is { "confirm": Object(_), "event_json"? : None, .. },
    )
    assert_true(
      session.command({ "cmd": "confirm", "rev": 2 })
      is { "event_json": { "event": 1, .. }, .. },
    )
    assert_true(
      session.command({
        "cmd": "activate",
        "id": "mode",
        "option": "b",
        "rev": 3,
      })
      is { "event_json": { "event": 5, .. }, .. },
    )
    assert_true(
      session.command({ "cmd": "activate", "id": "notify", "rev": 4 })
      is { "event_json": { "event": 3, .. }, .. },
    )
    assert_true(
      session.command({ "cmd": "activate", "id": "account", "rev": 5 })
      is { "event_json": { "event": 6, .. }, .. },
    )
  }
}

///|
test "interactive and invalid label content cannot replace a live session" {
  let session = @ui.UiSession::new()
  let page = preferences()
  assert_eq(session.present_layout(page), Ok(()))
  let original = session.inspect_ui()
  let action = @ui.item(
    Button(@ui.ui_button("other", Literal("Other"), @ui.ui_event(9))),
  )
  for
    node in [
      action.content(_ => action),
      @ui.item(Divider).style(Filled),
      action.content(_ => @ui.image("art", "../x.png", Literal("x"))),
    ] {
    let bad = @ui.ui_page("bad", Literal("Bad"), [@ui.compose("invalid", node)])
    assert_true(session.present_layout(bad) is Err(_))
    assert_true(session.present_json(bad.to_json_value()) is Err(_))
  }
  let wire = page.to_json_value()
  guard wire
    is {
      "sections": [
        { "composition": { "children": [_, _, _, Object(picker), _], .. }, .. },
      ],
      ..
    } else {
    fail("picker")
  }
  guard picker["children"] is Array(labels) else { fail("labels") }
  picker["children"] = [labels[0]]
  assert_true(session.present_json(wire) is Err(_))
  assert_eq(session.inspect_ui(), original)
}

///|
test "scope resolves the nearest style and builder independently" {
  let items = preferences(styled=false).screen.sections[0].items
  let seen : Array[(@ui.UiControlKind, String?, Bool, Bool)] = []
  let controls = @ui.column([
      @ui.text("title", Literal("Settings")),
      @ui.item(items[0]).content(c => @ui.text(c.id, Literal("Local"))),
      @ui.row([@ui.item(items[1]), @ui.item(items[2]).style(Automatic)]).style(
        Plain,
      ),
      @ui.overlay([@ui.item(items[3])]),
      @ui.item(items[4]).style(Outlined),
      @ui.item(@ui.text_field("name", Literal("Name"), "")),
      @ui.item(Divider),
    ])
    .style(Filled)
    .content(
      c => {
        seen.push((c.kind, c.value, c.selected, c.disabled))
        c.label()
      },
      vertical=true,
      gap=14,
    )
  let page = @ui.ui_page("demo", Literal("Demo"), [
    @ui.compose("body", controls),
  ])
  assert_eq(seen, [
    (Button, None, false, true),
    (Toggle, None, true, false),
    (Picker, Some("a"), true, false),
    (Picker, Some("b"), false, false),
    (Row, None, false, false),
  ])
  assert_true(
    page.to_json_value()
    is {
      "sections": [
        {
          "composition": {
            "children": [
              { "kind": "text", .. },
              {
                "control": { "style": "filled", .. },
                "children": [{ "caption": { "text": "Local", .. }, .. }],
                ..
              },
              {
                "children": [
                  { "control": { "style": "plain", .. }, .. },
                  { "control": { "style": "automatic", .. }, .. },
                ],
                ..
              },
              {
                "children": [
                  {
                    "control": { "style": "filled", "vertical": true, .. },
                    "gap": 14,
                    ..
                  },
                ],
                ..
              },
              { "control": { "style": "outlined", .. }, .. },
              _,
              _,
            ],
            ..
          },
          ..
        },
      ],
      ..
    },
  )
  let session = @ui.UiSession::new()
  assert_eq(session.present_layout(page), Ok(()))
  assert_eq(session.present_json(page.to_json_value()), Ok(()))
}

///|
test "automatic cancels a parent preset without changing native fallback or siblings" {
  let items = preferences(styled=false).screen.sections[0].items
  let nodes = items.map(item => @ui.item(item))
  let native = @ui.row(nodes)
  fn wire(node : @ui.UiNode) -> Json {
    @ui.ui_page("page", Literal("Title"), [@ui.compose("group", node)]).to_json_value()
  }
  assert_eq(
    wire(@ui.column([native.style(Automatic)]).style(Filled)),
    wire(@ui.column([native])),
  )
  assert_eq(wire(native.style(Plain).style(Automatic)), wire(native))
  assert_eq(
    wire(native.content(c => c.label()).style(Plain)),
    wire(native.style(Plain).content(c => c.label())),
  )
  let nested = @ui.column([native]).content(_ => nodes[0])
  assert_true(@ui.UiSession::new().present_json(wire(nested)) is Err(_))
}

///|
test "navigation resolves the original selection before a shared label builder runs" {
  let observed : Array[(String, @ui.UiControlKind, Bool, Bool)] = []
  let nav = @ui.navigation(
    "routes",
    Literal("Routes"),
    [
      @ui.destination("a", Literal("First"), 1),
      @ui.destination("b", Literal("Second"), 2, disabled=true),
    ],
    selected="a",
  ).content(entries => {
    @ui.row([
      entries[0].label(),
      @ui.item(
        Button(@ui.ui_button("b", Literal("Replacement"), @ui.ui_event(8))),
      ),
      @ui.item(
        Button(@ui.ui_button("extra", Literal("Extra"), @ui.ui_event(3))),
      ),
    ]).content(c => {
      observed.push((c.id, c.kind, c.selected, c.disabled))
      c.label()
    })
  })
  assert_eq(observed, [
    ("a", Destination, true, false),
    ("b", Destination, false, true),
    ("extra", Button, false, false),
  ])
  let session = @ui.UiSession::new()
  let page = @ui.ui_page(
    "app",
    Literal("App"),
    [@ui.stack([@ui.ui_section("body", [Divider])])],
    navigation=nav,
  )
  assert_eq(session.present_layout(page), Ok(()))
  assert_true(
    session.command({ "cmd": "activate", "id": "b", "rev": 1 })
    is { "ok": false, .. },
  )
}

///|
test "a preset preserves secondary text, badge and disabled action on a row" {
  let action = @ui.ui_row(
    "account",
    Literal("Account"),
    action=@ui.ui_event(7),
    subtitle=Literal("Signed in"),
    value=Literal("Ada"),
    accessory=Badge(Literal("Pro")),
    disabled=true,
  )
  let card = @ui.row([@ui.item(action)]).style(Outlined)
  let page = @ui.ui_page("demo", Literal("Demo"), [@ui.compose("body", card)])
  let session = @ui.UiSession::new()
  let wire = page.to_json_value()
  assert_eq(session.present_json(wire), Ok(()))
  assert_eq(page.screen.sections[0].items, [action])
  guard wire is { "sections": [{ "composition": Object(tree), .. }], .. } else {
    fail("composition")
  }
  let labels = Json::object(tree).stringify()
  for title in ["Account", "Signed in", "Ada", "Pro"] {
    assert_true(labels.contains(title))
  }
  assert_true(
    session.command({ "cmd": "activate", "id": "account", "rev": 1 })
    is { "ok": false, .. },
  )
}
