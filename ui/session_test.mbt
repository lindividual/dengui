///|
fn act(
  session : @ui.UiSession,
  cmd : String,
  id? : String,
  option? : String,
) -> Json {
  guard session.inspect_ui() is Object(state) else { return Json::null() }
  let input : Map[String, Json] = {
    "cmd": Json::string(cmd),
    "rev": state["rev"],
  }
  if id is Some(name) {
    input["id"] = Json::string(name)
  }
  if option is Some(value) {
    input["option"] = Json::string(value)
  }
  session.command(Json::object(input))
}

///|
test "content pages respect the active modal, bounds and presentation revision" {
  let s = @ui.UiSession::new()
  let read : Json = { "cmd": "content", "limit": 100 }
  assert_true(s.command(read) is { "ok": false, .. })
  assert_eq(s.present(sample_full_screen()), Ok(()))
  let root = s.command(read)
  assert_true(root is { "ok": true, "total": Number(n, ..), .. } && n > 3)
  assert_false(root.stringify().contains("event_json"))
  assert_true(
    s.command({ "cmd": "content", "limit": 1, "offset": 2 })
    is { "items": [_], .. },
  )
  for bad in [-1, 0, 101] {
    assert_true(
      s.command({ "cmd": "content", "limit": Json(bad) }) is { "ok": false, .. },
    )
  }
  assert_true(
    s.command({ "cmd": "content", "offset": 2147483647 }) is { "items": [], .. },
  )
  ignore(act(s, "activate", id="diag_btn"))
  assert_true(s.command({ "cmd": "content", "rev": 1 }) is { "ok": false, .. })
  let sheet = s.command(read)
  assert_true(sheet is { "sheet": "diagnostics", .. })
  assert_false(sheet.stringify().contains("sign_out"))
  ignore(act(s, "dismiss"))
  ignore(act(s, "activate", id="sign_out"))
  assert_true(s.command(read) is { "ok": false, .. })
}

///|
test "session scopes, picker selection, stale commands and repeated confirmation" {
  let s = @ui.UiSession::new()
  assert_true(act(s, "dismiss") is { "ok": false, .. })
  assert_eq(s.present(sample_full_screen()), Ok(()))
  let initial = s.command({ "cmd": "inspect" })
  guard initial is { "controls": Array(controls), .. } else {
    fail("missing controls")
  }
  assert_eq(controls.length(), 10)
  assert_false(initial.stringify().contains("event_json"))
  assert_true(
    act(s, "activate", id="theme_picker", option="system")
    is { "ok": false, .. },
  )
  assert_true(act(s, "activate", id="theme_picker") is { "ok": false, .. })
  assert_eq(s.inspect_ui(), initial)
  let selected = act(s, "activate", id="theme_picker", option="dark")
  assert_true(selected is { "event_json": { "mode": "dark", .. }, .. })
  assert_true(
    s.command({ "cmd": "activate", "rev": 1, "id": "mute_toggle" })
    is { "ok": false, .. },
  )
  assert_true(
    act(s, "activate", id="diag_btn") is { "sheet": "diagnostics", .. },
  )
  assert_true(s.inspect_ui() is { "controls": [], .. })
  assert_true(act(s, "activate", id="sign_out") is { "ok": false, .. })
  assert_true(act(s, "dismiss") is { "sheet": Null, .. })
  let pending = act(s, "activate", id="sign_out")
  assert_true(
    pending
    is { "confirm": { "destructive": true, .. }, "event_json"? : None, .. },
  )
  assert_true(s.inspect_ui() is { "controls": [], .. })
  assert_true(act(s, "activate", id="mute_toggle") is { "ok": false, .. })
  assert_true(act(s, "cancel") is { "event_json"? : None, .. })
  assert_true(act(s, "confirm") is { "ok": false, .. })
  ignore(act(s, "activate", id="sign_out"))
  assert_true(
    act(s, "confirm") is { "event_json": { "type": "sign_out", .. }, .. },
  )
  assert_true(act(s, "confirm") is { "ok": false, .. })
}

///|
test "indexed control reads match inspection and respect modal isolation" {
  let s = @ui.UiSession::new()
  assert_eq(s.present(sample_full_screen()), Ok(()))
  let before = s.inspect_ui()
  guard before is { "controls": Array(controls), .. } else {
    fail("no controls")
  }
  for item in controls {
    guard item is { "id": id, "option": option, .. } else {
      fail("missing key")
    }
    let reply = s.command(
      Json::object({ "cmd": "control", "id": id, "option": option }),
    )
    guard reply is { "control": found, "controls"? : None, "rev": 1, .. } else {
      fail(reply.stringify())
    }
    assert_eq(found, item)
    assert_false(reply.stringify().contains("event_json"))
  }
  let query : Json = { "cmd": "control", "id": "sign_out" }
  assert_true(
    s.command({ "cmd": "control", "id": "sign_out", "option": 42 })
    is { "ok": false, .. },
  )
  assert_eq(s.inspect_ui(), before)
  ignore(act(s, "activate", id="sign_out"))
  assert_true(s.command(query) is { "ok": false, .. })
  ignore(act(s, "cancel"))
  ignore(act(s, "activate", id="diag_btn"))
  assert_true(s.command(query) is { "ok": false, .. })
  ignore(act(s, "dismiss"))
  assert_true(
    s.command(query) is { "control": { "requires_confirmation": true, .. }, .. },
  )
}

///|
test "removing a screen clears modal state without recycling revisions" {
  let s = @ui.UiSession::new()
  let full = sample_full_screen()
  assert_eq(s.present(full), Ok(()))
  ignore(act(s, "activate", id="diag_btn"))
  s.clear()
  assert_true(
    s.inspect_ui() is { "screen": Null, "sheet": Null, "controls": [], .. },
  )
  assert_eq(s.present(full), Ok(()))
  assert_true(
    s.command({ "cmd": "activate", "rev": 1, "id": "sign_out" })
    is { "ok": false, .. },
  )
  assert_true(act(s, "activate", id="sign_out") is { "confirm": Object(_), .. })
  s.clear()
  assert_eq(s.present(full), Ok(()))
  assert_true(act(s, "confirm") is { "ok": false, .. })
}

///|
test "invalid replacement is atomic, fresh screens invalidate modal actions" {
  let s = @ui.UiSession::new()
  let full = sample_full_screen()
  assert_eq(s.present(full), Ok(()))
  ignore(act(s, "activate", id="sign_out"))
  let pending = s.inspect_ui()
  let bad = { ..full, sheets: [full.sheets[0], full.sheets[0]], }
  assert_true(s.present(bad) is Err(_))
  assert_eq(s.inspect_ui(), pending)
  assert_eq(s.present(full), Ok(()))
  assert_true(act(s, "confirm") is { "ok": false, .. })
  ignore(act(s, "activate", id="windows"))
  assert_eq(s.present(full), Ok(()))
  assert_true(s.inspect_ui() is { "sheet": "diagnostics", .. })
  assert_eq(s.present({ ..full, id: "other", }), Ok(()))
  assert_true(s.inspect_ui() is { "sheet": Null, .. })
}

///|
test "identity audit rejects ambiguous nested actions and picker options" {
  let button = @ui.ui_button(
    "blocked",
    Literal("Press"),
    @ui.ui_event("pressed"),
    disabled=true,
  )
  let option : @ui.UiOption = {
    value: "a",
    label: Literal("A"),
    action: button.action,
  }
  let section = @ui.ui_section("sec", [
    Button(button),
    @ui.ui_row("row_dup", Literal("Row"), actions=[button]),
    Picker(id="p", title=Literal("Pick"), style=Menu, selected="a", options=[
      option, option,
    ]),
  ])
  let errors = @ui.audit_safety(@ui.ui_screen("app", Literal("App"), [section]))
  assert_eq(errors.length(), 2)
  let s = @ui.UiSession::new()
  let valid = @ui.ui_screen("app", Literal("App"), [
    @ui.ui_section("buttons", [Button(button)]),
  ])
  assert_eq(s.present(valid), Ok(()))
  let before = s.inspect_ui()
  assert_true(act(s, "activate", id="blocked") is { "ok": false, .. })
  assert_eq(s.inspect_ui(), before)
}

///|
test "action discovery lists only available controls with executable revisions" {
  let s = @ui.UiSession::new()
  assert_true(s.command({ "cmd": "actions" }) is { "ok": false, .. })
  assert_eq(s.present(sample_full_screen()), Ok(()))
  let before = s.inspect_ui()
  let invalid : Array[Json] = [
    { "cmd": "actions", "limit": 101 },
    { "cmd": "actions", "offset": -1 },
    { "cmd": "actions", "rev": 0 },
    { "cmd": "actions", "role": "" },
    { "cmd": "actions", "id": 4 },
    { "cmd": "actions", "generation": 1 },
    { "cmd": "actions", "key": "x", "role": "option" },
  ]
  for request in invalid {
    assert_true(s.command(request) is { "ok": false, .. })
  }
  let one = s.command({
    "cmd": "actions",
    "id": "theme_picker",
    "limit": 1,
    "rev": 1,
  })
  assert_true(
    one
    is {
      "total": 2,
      "next_offset": 1,
      "items": [{ "command": { "option": "light", .. }, .. }],
      ..
    },
  )
  let next = s.command({
    "cmd": "actions",
    "role": "option",
    "offset": 1,
    "rev": 1,
  })
  guard next
    is {
      "total": 2,
      "next_offset": Null,
      "items": [{ "command": command, .. }],
      ..
    } else {
    fail(next.stringify())
  }
  assert_eq(command, {
    "cmd": "activate",
    "rev": 1,
    "id": "theme_picker",
    "option": "dark",
  })
  assert_eq(s.inspect_ui(), before)
  assert_true(
    s.command(command) is { "event_json": { "mode": "dark", .. }, .. },
  )
  assert_true(s.command(command) is { "ok": false, .. })
  ignore(act(s, "activate", id="diag_btn"))
  guard s.command({ "cmd": "actions" })
    is { "items": [{ "role": "dismiss", "command": close, .. }], .. } else {
    fail("sheet must hide background controls")
  }
  ignore(s.command(close))
  let danger = s.command({ "cmd": "actions", "id": "sign_out" })
  guard danger
    is {
      "items": [
        {
          "requires_confirmation": true,
          "destructive": true,
          "command": request,
          ..
        },
      ],
      ..
    } else {
    fail("missing confirmation flag")
  }
  assert_false(danger.stringify().contains("event_json"))
  assert_true(
    s.command(request) is { "confirm": { "destructive": true, .. }, .. },
  )
  guard s.command({ "cmd": "actions" })
    is {
      "items": [
        { "role": "cancel", "command": cancel, .. },
        {
          "role": "confirm",
          "destructive": true,
          "command": accept,
          "requires_confirmation"? : None,
          ..
        },
      ],
      ..
    } else {
    fail("missing dialog actions")
  }
  assert_true(
    s.command(cancel) is { "confirm": Null, "event_json"? : None, .. },
  )
  assert_true(s.command(accept) is { "ok": false, .. })
}

///|
test "editing templates never clear a field or expose a previous draft" {
  let s = @ui.UiSession::new()
  let field = @ui.text_area("body", Literal("Message"), "hidden draft")
  let fixed = @ui.text_field(
    "code",
    Literal("Code"),
    "private code",
    disabled=true,
  )
  assert_eq(
    s.present(
      @ui.ui_screen("page", Literal("Page"), [
        @ui.ui_section("fields", [field, fixed]),
      ]),
    ),
    Ok(()),
  )
  let actions = s.command({ "cmd": "actions" })
  assert_false(actions.stringify().contains("hidden draft"))
  assert_false(actions.stringify().contains("private code"))
  guard actions
    is {
      "total": 1,
      "items": [
        {
          "role": "text_area",
          "needs_value": true,
          "command": Object(edit),
          ..
        },
      ],
      ..
    } else {
    fail("missing edit command")
  }
  assert_false(edit.contains("value"))
  assert_true(s.command(Json::object(edit)) is { "ok": false, "rev": 1, .. })
  edit["value"] = "line 1\n🌙"
  assert_true(
    s.command(Json::object(edit))
    is {
      "event_json": {
        "$dengui_input": {
          "id": "body",
          "kind": "text_area",
          "value": "line 1\n🌙",
          ..
        },
        ..
      },
      ..
    },
  )
}

///|
test "page defaults localize every system action and explicit labels win" {
  let retry = @ui.ui_event(1, confirm={
    title: Literal("连接"),
    body: None,
    confirm_label: Literal("重试"),
    cancel_label: None,
    destructive: false,
  })
  let banner : @ui.UiBanner = {
    id: "status",
    text: Literal("没有连接"),
    icon: None,
    tone: Secondary,
    retry_label: None,
    retry_action: Some(retry),
  }
  let sheet : @ui.UiSheet = {
    id: "login",
    title: Literal("账号"),
    sections: [@ui.ui_section("network", [Banner(banner)])],
  }
  let open = @ui.ui_button(
    "open",
    Literal("进入"),
    @ui.ui_open_sheet("login"),
  )
  let page = @ui.ui_page(
    "home",
    Literal("首页"),
    [@ui.stack([@ui.ui_section("main", [Button(open)])])],
    sheets=[sheet],
    labels={ done: "完成", retry: "重试", cancel: "取消", },
  )
  let s = @ui.UiSession::new()
  assert_eq(s.present_json(page.to_json_value()), Ok(()))
  ignore(act(s, "activate", id="open"))
  assert_true(
    s.command({ "cmd": "actions" })
    is {
      "items": [
        { "role": "dismiss", "label": { "text": "完成", .. }, .. },
        { "role": "retry", "label": { "text": "重试", .. }, .. },
      ],
      ..
    },
  )
  ignore(act(s, "activate", id="status"))
  assert_true(
    s.command({ "cmd": "actions", "role": "cancel" })
    is { "items": [{ "label": { "text": "取消", .. }, .. }], .. },
  )
  let current = s.inspect_ui()
  guard page.to_json_value() is Object(raw) else {
    fail("expected a page object")
  }
  for
    labels in [
      { "done": "完成" },
      { "done": "完成", "retry": " ", "cancel": "取消" },
    ] {
    raw["labels"] = Json(labels)
    assert_true(s.present_json(Json::object(raw)) is Err(_))
    assert_eq(s.inspect_ui(), current)
  }
  guard retry.confirm is Some(dialog) else { fail("missing confirmation") }
  let custom = {
    ..banner,
    retry_label: Some(Literal("再连接")),
    retry_action: Some({
      ..retry,
      confirm: Some({ ..dialog, cancel_label: Some(Literal("稍后")), }),
    }),
  }
  let page = @ui.ui_page(
    "new",
    Literal("首页"),
    [@ui.stack([@ui.ui_section("network", [Banner(custom)])])],
    labels={ done: "完成", retry: "重试", cancel: "取消", },
  )
  assert_eq(s.present_layout(page), Ok(()))
  assert_true(
    s.command({ "cmd": "actions" })
    is { "items": [{ "label": { "text": "再连接", .. }, .. }], .. },
  )
  ignore(act(s, "activate", id="status"))
  assert_true(
    s.command({ "cmd": "actions", "role": "cancel" })
    is { "items": [{ "label": { "text": "稍后", .. }, .. }], .. },
  )
}
