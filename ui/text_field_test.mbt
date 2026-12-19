///|
#derive(FromJson, ToJson, Eq, Debug)
priv enum FormEvent {
  Search(String)
  Clear
}

///|
fn decode_form(input : Json) -> Result[FormEvent, String] {
  @ui.decode_input_event(input, (id, value) => {
    match (id, value) {
      ("query", Text(text)) => Ok(Search(text))
      _ => Err("unknown field")
    }
  })
}

///|
test "controlled text has a typed event and a revision-checked session" {
  let field = @ui.text_field(
    "query",
    Key("search", {}),
    "草稿",
    placeholder=Key("hint", {}),
  )
  let fixed = @ui.text_field("locked", Literal("Code"), "ABC", disabled=true)
  let open = @ui.ui_button(
    "open",
    Literal("More"),
    @ui.ui_open_sheet("details"),
  )
  let sheet : @ui.UiSheet = {
    id: "details",
    title: Literal("Details"),
    sections: [
      @ui.ui_section("main", [@ui.text_field("notes", Literal("Notes"), "")]),
    ],
  }
  let screen = @ui.ui_screen(
    "form",
    Literal("Form"),
    [@ui.ui_section("main", [field, fixed, Button(open)])],
    sheets=[sheet],
  )
  assert_eq(@ui.collect_i18n_keys(screen), ["search", "hint"])
  let wire = screen.to_json_value()
  assert_eq(@ui.UiScreen::from_json_value(wire), Ok(screen))
  let s = @ui.UiSession::new()
  assert_eq(s.present_json(wire), Ok(()))
  let start = s.inspect_ui()
  assert_false(start.stringify().contains("草稿"))
  assert_true(
    s.command({ "cmd": "control", "id": "query" })
    is {
      "control": { "role": "text_field", "disabled": false, .. },
      "value": "草稿",
      ..
    },
  )
  let invalid : Array[Json] = [
    { "cmd": "activate", "rev": 1, "id": "query" },
    { "cmd": "edit", "rev": 1, "id": "open", "value": "x" },
    { "cmd": "edit", "rev": 1, "id": "locked", "value": "x" },
    { "cmd": "edit", "rev": 1, "id": "notes", "value": "x" },
    { "cmd": "edit", "rev": 1, "id": "query", "value": "x\ny" },
    { "cmd": "edit", "rev": 1, "id": "query", "value": 42 },
  ]
  for input in invalid {
    assert_true(s.command(input) is { "ok": false, .. })
    assert_eq(s.inspect_ui(), start)
  }
  let cmd : Json = {
    "cmd": "edit",
    "rev": 1,
    "id": "query",
    "value": "月光🌙",
  }
  guard s.command(cmd) is { "event_json": event, "rev": 2, .. } else {
    fail("missing edit")
  }
  assert_eq(decode_form(event), Ok(Search("月光🌙")))
  assert_true(s.command(cmd) is { "ok": false, .. })
  assert_true(
    s.command({ "cmd": "control", "id": "query" }) is { "value": "草稿", .. },
  )
  assert_true(act(s, "activate", id="open") is { "sheet": "details", .. })
  assert_true(
    s.command({ "cmd": "edit", "id": "query", "rev": 3, "value": "x" })
    is { "ok": false, .. },
  )
  assert_true(
    s.command({ "cmd": "edit", "id": "notes", "rev": 3, "value": "" })
    is { "ok": true, .. },
  )
  guard @ui.ui_event(FormEvent::Clear).event_json is Some(clear) else {
    fail("no action")
  }
  assert_eq(decode_form(clear), Ok(Clear))
}

///|
test "text field audit and decode reject malformed input" {
  for
    item in [
      @ui.text_field("q", Literal(" "), ""),
      @ui.text_field("q", Literal("Q"), "a\rb"),
    ] {
    assert_false(
      @ui.audit_safety(
        @ui.ui_screen("form", Literal("F"), [@ui.ui_section("s", [item])]),
      ).is_empty(),
    )
  }
  let bad : Array[Json] = [
    { "$dengui_input": { "id": "query", "kind": "text", "value": "a\nb" } },
    { "$dengui_input": { "id": "query", "kind": "text", "value": false } },
    { "$dengui_input": { "id": "locked", "kind": "text", "value": "new" } },
    {
      "$dengui_input": { "id": "query", "kind": "text", "value": "x" },
      "event": "Clear",
    },
  ]
  for wire in bad {
    assert_true(decode_form(wire) is Err(_))
  }
  assert_true(
    @ui.UiItem::from_json_value({
      "kind": "text_field",
      "id": "q",
      "title": { "kind": "literal", "text": "Q" },
      "value": 0,
      "disabled": false,
    })
    is Err(_),
  )
}

///|
test "unified input envelope validates text, text_area, slider, and date inputs" {
  let incoming : Json = {
    "$dengui_input": {
      "id": "query",
      "kind": "text_area",
      "value": "风\r\n🌙\r",
    },
  }
  assert_eq(decode_form(incoming), Ok(Search("风\n🌙\n")))
  let bad : Array[Json] = [
    { "$dengui_input": { "id": "query", "kind": "text_area", "value": 4 } },
    { "$dengui_input": { "id": " ", "kind": "text_area", "value": "a" } },
    {
      "$dengui_input": {
        "id": "query",
        "kind": "text_area",
        "value": "",
        "note": true,
      },
    },
    {
      "$dengui_input": { "id": "query", "kind": "text_area", "value": "" },
      "extra": {},
    },
    { "$dengui_input": { "id": "query", "kind": "text", "value": "a\nb" } },
    { "$dengui_input": { "id": "vol", "kind": "slider", "value": "50" } },
    { "$dengui_input": { "id": "due", "kind": "date", "value": " " } },
  ]
  for raw in bad {
    assert_true(decode_form(raw) is Err(_))
  }
}

///|
test "multiline values are controlled and omitted from passive inspection" {
  let field = @ui.text_area(
    "bio",
    Key("bio", {}),
    "私密\r\n草稿",
    placeholder=Key("hint", {}),
    min_lines=0,
    max_lines=-1,
  )
  assert_true(
    field is TextArea(min_lines=1, max_lines=2, value="私密\n草稿", ..),
  )
  let fixed = @ui.text_area(
    "locked",
    Literal("Locked"),
    "原文",
    disabled=true,
    min_lines=100,
  )
  assert_true(fixed is TextArea(min_lines=64, max_lines=64, ..))
  let page = @ui.ui_screen("form", Literal("Form"), [
    @ui.ui_section("main", [field, fixed]),
  ])
  assert_eq(@ui.collect_i18n_keys(page), ["bio", "hint"])
  assert_true(@ui.audit_safety(page).is_empty())
  assert_eq(@ui.UiScreen::from_json_value(page.to_json_value()), Ok(page))
  let s = @ui.UiSession::new()
  assert_eq(s.present_json(page.to_json_value()), Ok(()))
  let start = s.inspect_ui()
  assert_false(start.stringify().contains("私密"))
  assert_false(s.command({ "cmd": "content" }).stringify().contains("私密"))
  assert_true(
    s.command({ "cmd": "control", "id": "bio" })
    is { "control": { "role": "text_area", .. }, "value": "私密\n草稿", .. },
  )
  let invalid : Array[Json] = [
    { "cmd": "edit", "id": "locked", "rev": 1, "value": "x" },
    { "cmd": "edit", "id": "bio", "rev": 1, "value": 2 },
    { "cmd": "activate", "id": "bio", "rev": 1 },
  ]
  for input in invalid {
    assert_true(s.command(input) is { "ok": false, .. })
    assert_eq(s.inspect_ui(), start)
  }
  let edit : Json = {
    "cmd": "edit",
    "id": "bio",
    "rev": 1,
    "value": "a\r\nb\rc\n🌙",
  }
  assert_true(
    s.command(edit)
    is {
      "event_json": {
        "$dengui_input": {
          "id": "bio",
          "kind": "text_area",
          "value": "a\nb\nc\n🌙",
          ..
        },
        ..
      },
      ..
    },
  )
  assert_true(s.command(edit) is { "ok": false, .. })
  assert_true(
    s.command({ "cmd": "control", "id": "bio" })
    is { "value": "私密\n草稿", .. },
  )
}

///|
test "raw multiline bounds and noncanonical values are rejected" {
  let area = @ui.text_area("n", Literal("Note"), "")
  let invalid : Array[(String, Json)] = [
    ("min_lines", 0),
    ("min_lines", 10),
    ("max_lines", 65),
    ("max_lines", 1),
    ("max_lines", 3.5),
    ("max_lines", "9"),
    ("min_lines", Json::null()),
    ("value", "a\rb"),
  ]
  for pair in invalid {
    guard area.to_json_value() is Object(fields) else { fail("object") }
    fields[pair.0] = pair.1
    assert_true(@ui.UiItem::from_json_value(Json::object(fields)) is Err(_))
  }
  let raw : @ui.UiItem = TextArea(
    id="n",
    title=Literal(" "),
    value="a\r",
    placeholder=None,
    disabled=false,
    min_lines=4,
    max_lines=1,
    error=None,
  )
  let issues = @ui.audit_safety(
    @ui.ui_screen("form", Literal("Form"), [@ui.ui_section("main", [raw])]),
  )
  assert_eq(issues.length(), 3)
}
