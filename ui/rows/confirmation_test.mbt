///|
fn stock_runtime() -> @core.Core[Int32, Int32] {
  let spec : @core.AppSpec[Int32, Int32] = @core.AppSpec::new(
    init=fn() { @core.pure(2) },
    update=fn(n, _) { @core.pure(n) },
    view_model=fn(n, _) { Json(n) },
    decode_event=fn(json) { @ui.decode_event(json) },
  )
  @core.Core::with_slices(spec, {
    "rows": @rows.source(fn(n, _) { n }, count=fn(n) { n }, item=fn(n, i) {
      @ui.ui_row(
        "part-\{i}",
        Literal("Part \{i}"),
        tone=Destructive,
        disabled=i == 1,
        action=@ui.ui_event(n - 1, confirm={
          title: Literal("Remove part \{i}?"),
          body: None,
          confirm_label: Literal("Remove"),
          cancel_label: Some(Literal("Keep")),
          destructive: true,
        }),
      )
    }),
  })
}

///|
test "paged confirmation wire shared by the native hosts and browser" (
  t : @test.Test,
) {
  let c = stock_runtime()
  ignore(c.snapshot())
  guard c.read_rows("rows") is Ok(page) else { fail("inventory page") }
  let open = @ui.ui_button("open", Literal("Open"), @ui.ui_open_sheet("sheet"))
  let layout = @ui.ui_page(
    "inventory",
    Literal("Inventory"),
    [
      @ui.stack([
        @ui.ui_section("main", [
          Button(open),
          @ui.text_field(
            "query",
            Literal("Search"),
            "",
            placeholder=Literal("Part name"),
          ),
          @ui.text_field("fixed", Literal("Warehouse"), "北区", disabled=true),
        ]),
      ]),
    ],
    sheets=[{ id: "sheet", title: Literal("Parts"), sections: [], }],
    sheet_rows={ "sheet": "rows" },
  )
  let session = @ui.UiSession::new()
  assert_eq(session.present_layout(layout), Ok(()))
  let result = session.command({
    "cmd": "edit",
    "rev": 1,
    "id": "query",
    "value": "月光🌙",
  })
  guard result is { "event_json": edit, .. } else {
    fail("missing field event")
  }
  let fixture = Json::object({
    "screen": layout.to_json_value(),
    "edit": edit,
    "page": page.to_json_value(),
  })
  t.writeln(fixture.stringify(indent=2))
  t.snapshot(filename="inventory.json")
}

///|
fn request_remove(rev : Int32) -> Json {
  Json::object({
    "cmd": "activate_row",
    "key": "rows",
    "index": 0,
    "id": "part-0",
    "generation": 1,
    "rev": Json(rev),
  })
}

///|
test "paged confirmation is modal, cancellable and consumed only once" {
  let c = stock_runtime()
  ignore(c.snapshot())
  let session = make_session()
  ignore(session.command({ "cmd": "activate", "id": "open", "rev": 1 }))
  let page = @rows.command(session, c, { "cmd": "rows" })
  assert_true(
    page
    is {
      "items": [{ "requires_confirmation": true, .. }, { "disabled": true, .. }],
      ..
    },
  )
  assert_false(page.stringify().contains("event_json"))
  let info = @rows.command(session, c, {
    "cmd": "row_control",
    "key": "rows",
    "index": 0,
    "generation": 1,
  })
  assert_true(info is { "control": { "requires_confirmation": true, .. }, .. })
  let pending = @rows.command(session, c, request_remove(2))
  assert_true(
    pending
    is {
      "rev": 3,
      "confirm": { "destructive": true, .. },
      "confirm_row": { "id": "part-0", "generation": 1, .. },
      ..
    },
  )
  assert_false(pending.stringify().contains("event_json"))
  assert_true(
    @rows.command(session, c, { "cmd": "rows" }) is { "ok": false, .. },
  )
  assert_true(
    @rows.command(session, c, request_remove(3)) is { "ok": false, .. },
  )
  assert_true(
    session.command({ "cmd": "confirm", "rev": 3 }) is { "ok": false, .. },
  )
  let cancel = session.command({ "cmd": "cancel", "rev": 3 })
  assert_true(
    cancel is { "ok": true, "row_source": "rows", "confirm": Null, .. },
  )
  assert_false(cancel.stringify().contains("event_json"))
  ignore(@rows.command(session, c, request_remove(4)))
  assert_true(
    @rows.command(session, c, { "cmd": "confirm", "rev": 3 })
    is { "ok": false, .. },
  )
  let accept : Json = { "cmd": "confirm", "rev": 5 }
  guard @rows.command(session, c, accept)
    is { "event_json": event, "rev": 6, .. } else {
    fail("confirmation")
  }
  assert_true(event is { "$dengui_row": { "id": "part-0", .. }, .. })
  assert_true(@rows.command(session, c, accept) is { "ok": false, .. })
  assert_eq(c.model(), 2)
  assert_true(c.dispatch_json(event.stringify()) is Ok(_))
  assert_eq(c.model(), 1)
  assert_true(c.dispatch_json(event.stringify()) is Err(_))
}

///|
test "a changing list or reentrant cancellation cannot release a pending event" {
  let c = stock_runtime()
  ignore(c.snapshot())
  let session = make_session()
  ignore(session.command({ "cmd": "activate", "id": "open", "rev": 1 }))
  ignore(@rows.command(session, c, request_remove(2)))
  let accept : Json = { "cmd": "confirm", "rev": 3 }
  guard c.read_rows("rows") is Ok(page) else { fail("page") }
  let raw = page.items[0].stringify()
  for
    altered in [
      raw.replace(old="Remove", new="Archive"),
      raw.replace(old="\"disabled\":false", new="\"disabled\":true"),
      raw.replace(old="\"destructive\":true", new="\"destructive\":false"),
    ] {
    let row = @json.parse(altered)
    let rejected = session.command(accept, read_row=fn(_, _, _) { Ok(row) })
    assert_true(rejected is { "ok": false, "rev": 3, .. })
  }
  ignore(c.dispatch(1))
  assert_true(
    @rows.command(session, c, accept) is { "ok": false, "rev": 3, .. },
  )
  let rejected = session.command(accept, read_row=fn(_, _, _) {
    ignore(session.command({ "cmd": "cancel", "rev": 3 }))
    Ok(page.items[0])
  })
  assert_true(rejected is { "ok": false, "rev": 4, .. })
  assert_false(rejected.stringify().contains("event_json"))
}

///|
test "paged confirmations require meaningful labels and disallow navigation" {
  let cfg : @ui.UiConfirm = {
    title: Literal("Review?"),
    body: None,
    confirm_label: Literal("OK"),
    cancel_label: None,
    destructive: false,
  }
  assert_true(@ui.ui_event(1, confirm=cfg).paged_event(Default) is Ok(_))
  assert_true(@ui.ui_event(1, confirm=cfg).paged_event(Destructive) is Err(_))
  assert_true(
    @ui.ui_event(1, confirm=cfg, dismiss_sheet=true).paged_event(Default)
    is Err(_),
  )
  for
    bad in [
      { ..cfg, title: Literal(" "), },
      { ..cfg, confirm_label: @ui.UiText::key(""), },
    ] {
    assert_true(@ui.ui_event(1, confirm=bad).paged_event(Default) is Err(_))
  }
}
