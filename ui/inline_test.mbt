///|
test "inline variants preserve the same revision gated control for native and headless" {
  let command : Json = { "op": "choose", "at": 310 }
  let screen = @ui.ui_screen("landing", Literal("Landing"), [
    @ui.ui_section("intro", [
      @ui.ui_row("caption", Literal("Pick one")),
      Button(@ui.ui_button("go", Literal("Start"), @ui.ui_dispatch(command))),
    ]),
  ])
  let value = screen
    .inline_content(
      sections={ "intro": "panel" },
      items={ "caption": "lead", "go": "pill" },
      wrap=["intro"],
    )
    .unwrap()
  assert_true(
    value
    is {
      "inline": { "wrap": ["intro"], "items": { "go": "pill", .. }, .. },
      ..
    },
  )
  let session = @ui.UiSession::new()
  assert_eq(session.present_json(value), Ok(()))
  assert_true(
    session.command({ "cmd": "activate", "id": "go", "rev": 1 })
    is { "event_json": event, .. } &&
    event == command,
  )
  assert_true(screen.inline_content(items={ "start": "lead" }) is Err(_))
  assert_true(screen.inline_content(sections={ "go": "lead" }) is Err(_))
  assert_true(screen.inline_content(wrap=["intro", "intro"]) is Err(_))
  assert_true(screen.inline_content(wrap=["missing"]) is Err(_))
  assert_true(screen.inline_content(items={ "go": " " }) is Err(_))
}

///|
test "inline content rejects duplicate IDs, absent confirmations and sheet-only actions" {
  let command = @ui.ui_dispatch({ "op": "start" })
  let item : @ui.UiItem = Button(@ui.ui_button("go", Literal("Go"), command))
  for
    controls in [
      [item, item],
      [
        Button(
          @ui.ui_button("rm", Literal("Remove"), command, role=Destructive),
        ),
      ],
      [
        Button(
          @ui.ui_button("go", Literal("Go"), { ..command, dismiss_sheet: true, }),
        ),
      ],
      [@ui.ui_row("go", Literal("Go"), action=@ui.ui_open_sheet("missing"))],
    ] {
    let page = @ui.ui_screen("menu", Literal("Menu"), [
      @ui.ui_section("links", controls),
    ])
    assert_true(page.inline_content() is Err(_))
  }
  let with_sheet = @ui.ui_screen("menu", Literal("Menu"), [], sheets=[
    { id: "about", title: Literal("About"), sections: [], },
  ])
  assert_true(with_sheet.inline_content() is Err(_))
}

///|
test "inline host reference" (t : @test.Test) {
  let confirm : @ui.UiConfirm = {
    title: Literal("Clear the draft?"),
    body: None,
    confirm_label: Literal("Clear"),
    cancel_label: Some(Literal("Cancel")),
    destructive: true,
  }
  let act = @ui.ui_dispatch({ "op": "clear", "v": 7 }, confirm=Some(confirm))
  let screen = @ui.ui_screen("draft", Literal("Draft"), [
    @ui.ui_section("body", [
      @ui.ui_row("heading", Literal("New idea")),
      @ui.text_field("name", Literal("Name"), "Draft"),
    ]),
    @ui.ui_section("actions", [
      Button(
        @ui.ui_button("save", Literal("Save"), @ui.ui_event(10), disabled=true),
      ),
      Button(
        @ui.ui_button("clear", Literal("Clear draft"), act, role=Destructive),
      ),
    ]),
  ])
  let json = screen
    .inline_content(items={ "heading": "lead" }, sections={ "body": "card" }, wrap=[
      "actions",
    ])
    .unwrap()
  t.writeln(json.stringify(indent=2))
  t.snapshot(filename="inline.json")
}
