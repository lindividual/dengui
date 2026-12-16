///|
fn make_runtime(
  count~ : Int32 = 1000000,
  confirm? : @ui.UiConfirm,
) -> @core.Core[Int32, Int32] {
  let spec : @core.AppSpec[Int32, Int32] = @core.AppSpec::new(
    init=fn() { @core.pure(0) },
    update=fn(n, _) { @core.pure(n) },
    view_model=fn(n, _) { Json(n) },
    decode_event=fn(json) { @ui.decode_event(json) },
  )
  @core.Core::with_slices(spec, {
    "rows": @rows.source(fn(n, _) { n }, count=fn(_) { count }, item=fn(n, i) {
      if i == 2 {
        return Divider
      }
      if i == 3 {
        return @ui.ui_row("plain", Literal("Plain"))
      }
      @ui.ui_row(
        "row-\{i}",
        Literal("Record \{i}"),
        tone=if i == 4 { Destructive } else { Default },
        disabled=i == 1,
        action=if i == 5 {
          @ui.ui_open_sheet("sheet")
        } else {
          @ui.ui_event(if n == i + 1 { 0 } else { i + 1 }, confirm?)
        },
      )
    }),
    "plain": @core.Slice::rows(fn(n, _) { n }, count=fn(_) { 1 }, item=fn(
      _,
      i,
    ) {
      Json(i)
    }),
  })
}

///|
test "only a current enabled row can resolve a projected event" {
  let c = make_runtime()
  ignore(c.snapshot())
  guard c.read_rows("rows", limit=2) is Ok(page) &&
    page.items
    is [
      { "action": { "event_json": first, .. }, .. },
      { "action": { "event_json": disabled, .. }, .. },
    ] else {
    fail("missing actions")
  }
  assert_true(
    first
    is { "$dengui_row": { "id": "row-0", "index": 0, "generation": 1, .. }, .. },
  )
  let before = c.rev()
  for i in [2, 4, 5] {
    assert_true(c.read_rows("rows", offset=i, limit=1) is Err(_))
  }
  assert_true(
    c.read_rows("rows", offset=3, limit=1)
    is Ok({ items: [{ "kind": "row", .. }], .. }),
  )
  let raw = first.stringify()
  for
    bad in [
      disabled.stringify(),
      raw.replace(old="row-0", new="row-1"),
      raw.replace(old="\"rows\"", new="\"plain\""),
      raw.replace(old="\"rows\"", new="\"missing\""),
      raw.replace(old="\"index\":0", new="\"index\":1000000"),
      raw.replace(old="\"index\":0", new="\"index\":0.5"),
      raw.replace(old="\"generation\":1", new="\"generation\":0"),
      raw.replace(old="\"index\":0", new="\"index\":2"),
      raw.replace(old="\"index\":0", new="\"index\":3"),
      "{\"$dengui_row\":null,\"event\":9}",
      "[{\"event\":9}," + raw + "]",
    ] {
    guard c.dispatch_json(bad) is Err(_) else { fail(bad) }
    assert_eq(c.rev(), before)
  }
  ignore(c.debug_command("{\"cmd\":\"trace_start\"}"))
  assert_true(c.dispatch_json(raw) is Ok(_))
  assert_eq(c.model(), 1)
  assert_true(c.dispatch_json(raw) is Err(_))
  ignore(c.debug_command("{\"cmd\":\"trace_stop\"}"))
  let reply = @json.parse(c.debug_command("{\"cmd\":\"trace_replay\"}"))
  assert_true(reply is { "verified": true, "replayed": 1, .. })
}

///|
fn make_session() -> @ui.UiSession {
  let session = @ui.UiSession::new()
  let open = @ui.ui_button("open", Literal("Open"), @ui.ui_open_sheet("sheet"))
  let layout = @ui.ui_page(
    "screen",
    Literal("Screen"),
    [@ui.stack([@ui.ui_section("root", [Button(open)])])],
    sheets=[{ id: "sheet", title: Literal("Rows"), sections: [], }],
    sheet_rows={ "sheet": "rows" },
  )
  guard session.present_layout(layout) is Ok(_) else { abort("invalid layout") }
  session
}

///|
test "headless row interaction checks the active sheet, revision, source and identity" {
  let c = make_runtime()
  ignore(c.snapshot())
  let session = make_session()
  let query : Json = {
    "cmd": "row_control",
    "key": "rows",
    "index": 999999,
    "generation": 1,
  }
  assert_true(@rows.command(session, c, query) is { "ok": false, .. })
  assert_true(
    session.command({ "cmd": "activate", "id": "open", "rev": 1 })
    is { "ok": true, .. },
  )
  let result = @rows.command(session, c, query)
  assert_true(
    result
    is {
      "rev": 2,
      "control": { "id": "row-999999", "disabled": false, .. },
      ..
    },
  )
  assert_false(result.stringify().contains("event_json"))
  let activate : Json = {
    "cmd": "activate_row",
    "key": "rows",
    "index": 999999,
    "generation": 1,
    "id": "row-999999",
    "rev": 2,
  }
  let invalid : Array[Json] = [
    {
      "cmd": "activate_row",
      "key": "rows",
      "index": 1,
      "generation": 1,
      "id": "row-1",
      "rev": 2,
    },
    {
      "cmd": "activate_row",
      "key": "rows",
      "index": 0,
      "generation": 1,
      "id": "row-1",
      "rev": 2,
    },
    { "cmd": "row_control", "key": "other", "index": 0, "generation": 1 },
    { "cmd": "row_control", "key": "rows", "index": 0.1, "generation": 1 },
    { "cmd": "row_control", "key": "rows", "index": 1000000, "generation": 1 },
    { "cmd": "row_control", "key": "rows", "index": 3, "generation": 1 },
    { "cmd": "row_control", "key": "rows", "index": 0, "generation": 2 },
  ]
  for bad in invalid {
    assert_true(@rows.command(session, c, bad) is { "ok": false, "rev": 2, .. })
  }
  guard @rows.command(session, c, activate) is { "event_json": event, .. } else {
    fail("activate")
  }
  assert_true(@rows.command(session, c, activate) is { "ok": false, .. })
  assert_true(c.dispatch_json(event.stringify()) is Ok(_))
  assert_eq(c.model(), 1000000)
  assert_true(@rows.command(session, c, query) is { "ok": false, .. })
}

///|
test "rows discovers the current source and returns actionable metadata without event payloads" {
  let c = make_runtime()
  ignore(c.snapshot())
  let session = make_session()
  let query : Json = { "cmd": "rows", "limit": 2 }
  assert_true(@rows.command(session, c, query) is { "ok": false, .. })
  ignore(session.command({ "cmd": "activate", "id": "open", "rev": 1 }))
  let rev = c.rev()
  let first = @rows.command(session, c, query)
  guard first
    is {
      "ok": true,
      "rev": 2,
      "row_source": "rows",
      "generation": 1,
      "offset": 0,
      "total": 1000000,
      "next_offset": 2,
      "items": [
        {
          "role": "row",
          "id": "row-0",
          "index": 0,
          "disabled": false,
          ..
        },
        {
          "role": "row",
          "id": "row-1",
          "index": 1,
          "disabled": true,
          ..
        },
      ],
      ..
    } else {
    fail(first.stringify())
  }
  assert_false(first.stringify().contains("event_json"))
  assert_false(first.stringify().contains("$dengui_row"))
  let plain = @rows.command(session, c, {
    "cmd": "rows",
    "offset": 3,
    "limit": 1,
  })
  assert_true(plain is { "items": [{ "role": "row", "id": "plain", .. }], .. })
  let tail = @rows.command(session, c, {
    "cmd": "rows",
    "key": "rows",
    "offset": 999999,
    "generation": 1,
    "rev": 2,
  })
  assert_true(
    tail
    is {
      "items": [{ "index": 999999, "id": "row-999999", .. }],
      "next_offset": Null,
      ..
    },
  )
  assert_true(
    @rows.command(session, c, { "cmd": "rows", "offset": 1000000 })
    is { "items": [], "next_offset": Null, .. },
  )
  assert_eq(c.rev(), rev)
  assert_eq(@rows.command(session, c, query), first)
  ignore(c.dispatch(1))
  assert_true(
    @rows.command(session, c, { "cmd": "rows", "generation": 1, "limit": 1 })
    is { "ok": false, .. },
  )
  assert_true(
    @rows.command(session, c, query) is { "rev": 2, "generation": 2, .. },
  )
  ignore(session.command({ "cmd": "dismiss", "rev": 2 }))
  assert_true(@rows.command(session, c, query) is { "ok": false, .. })
}

///|
test "rows rejects invalid requests before reading and never returns partial pages" {
  let session = make_session()
  ignore(session.command({ "cmd": "activate", "id": "open", "rev": 1 }))
  let invalid : Array[Json] = [
    { "cmd": "rows", "key": "other" },
    { "cmd": "rows", "rev": 1 },
    { "cmd": "rows", "offset": -1 },
    { "cmd": "rows", "offset": 0.5 },
    { "cmd": "rows", "offset": 2147483648.0 },
    { "cmd": "rows", "limit": 0 },
    { "cmd": "rows", "limit": 101 },
    { "cmd": "rows", "limit": "1" },
    { "cmd": "rows", "generation": 0 },
  ]
  let mut calls = 0
  for request in invalid {
    let reply = session.command(request, read_page=fn(_, _, _, _) {
      calls += 1
      Err("unexpected call")
    })
    assert_true(reply is { "rev": 2, "ok": false, .. })
  }
  assert_eq(calls, 0)
  let c = make_runtime()
  ignore(c.snapshot())
  assert_true(
    @rows.command(session, c, { "cmd": "rows", "limit": 3 })
    is { "ok": false, .. },
  )
  guard c.read_rows("rows", limit=2) is Ok(page) else { fail("load") }
  let wire = page.to_json_value()
  let request : Json = { "cmd": "rows", "limit": 2, "generation": 1 }
  for
    (field, value) in [
      ("items", Json::array([page.items[0]])),
      ("items", Json::array([page.items[1], page.items[0]])),
      ("generation", Json(2)),
      ("total", Json(-1)),
      ("offset", Json(1)),
    ] {
    guard wire is Object(obj) else { fail("wire") }
    let fields = obj.copy()
    fields[field] = value
    let reply = session.command(request, read_page=fn(_, _, _, _) {
      Ok(Json::object(fields))
    })
    assert_true(reply is { "ok": false, "rev": 2, .. })
  }
}

///|
test "a reentrant sheet dismissal invalidates an in-flight inspection or activation" {
  let c = make_runtime()
  ignore(c.snapshot())
  guard c.read_rows("rows", limit=1) is Ok(page) else { fail("load row") }
  for activate in [false, true] {
    let session = make_session()
    ignore(session.command({ "cmd": "activate", "id": "open", "rev": 1 }))
    let dismiss = fn() {
      ignore(session.command({ "cmd": "dismiss", "rev": 2 }))
    }
    let result = if activate {
      session.command(
        {
          "cmd": "activate_row",
          "key": "rows",
          "index": 0,
          "generation": 1,
          "id": "row-0",
          "rev": 2,
        },
        read_row=fn(_, _, _) {
          dismiss()
          Ok(page.items[0])
        },
      )
    } else {
      session.command({ "cmd": "rows", "limit": 1 }, read_page=fn(_, _, _, _) {
        dismiss()
        Ok(page.to_json_value())
      })
    }
    assert_true(result is { "ok": false, "rev": 3, .. })
    assert_false(result.stringify().contains("event_json"))
  }
}

///|
test "bench agent row lookup and serialized activation" (b : @bench.T) {
  for count in [30, 1000000] {
    let c = make_runtime(count~)
    ignore(c.snapshot())
    let session = make_session()
    ignore(session.command({ "cmd": "activate", "id": "open", "rev": 1 }))
    let i = count - 1
    let query = Json::object({
      "cmd": "row_control",
      "key": "rows",
      "index": Json(i),
      "generation": 1,
    })
    b.bench(name="lookup_last_\{count}", fn() {
      b.keep(@rows.command(session, c, query).stringify())
    })
    let page = Json::object({ "cmd": "rows", "offset": Json(count - 20) })
    b.bench(name="inspect_last_20_\{count}", fn() {
      let result = @rows.command(session, c, page)
      guard result is { "ok": true, .. } else { abort("page lookup failed") }
      b.keep(result.stringify())
    })
    // Alternate two positions. Every accepted event changes the key,
    // invalidating the previous generation. One application update per sample.
    let mut generation = 1
    b.bench(name="activate_\{count}", fn() {
      let index = if generation % 2 == 1 { i } else { i - 1 }
      let input = Json::object({
        "cmd": "activate_row",
        "key": "rows",
        "index": Json(index),
        "generation": Json(generation),
        "id": Json("row-\{index}"),
        "rev": Json(generation + 1),
      })
      guard @rows.command(session, c, input) is { "event_json": msg, .. } &&
        c.dispatch_json(msg.stringify()) is Ok(step) else {
        abort("activation failed")
      }
      b.keep(step.to_json_string())
      generation += 1
    })
    let guarded = make_runtime(count~, confirm={
      title: Literal("Update record?"),
      body: None,
      confirm_label: Literal("Update"),
      cancel_label: None,
      destructive: false,
    })
    ignore(guarded.snapshot())
    let dialog = make_session()
    ignore(dialog.command({ "cmd": "activate", "id": "open", "rev": 1 }))
    let mut version = 1
    b.bench(name="activate_and_confirm_\{count}", fn() {
      let index = if version % 2 == 1 { i } else { i - 1 }
      let input = Json::object({
        "cmd": "activate_row",
        "key": "rows",
        "index": Json(index),
        "generation": Json(version),
        "id": Json("row-\{index}"),
        "rev": Json(2 * version),
      })
      let staged = @rows.command(dialog, guarded, input)
      guard staged is { "confirm_row": Object(_), "rev": rev, .. } else {
        abort("not staged")
      }
      b.keep(staged.stringify())
      let accept = Json::object({ "cmd": "confirm", "rev": rev })
      guard @rows.command(dialog, guarded, accept) is { "event_json": msg, .. } &&
        guarded.dispatch_json(msg.stringify()) is Ok(step) else {
        abort("confirmation failed")
      }
      b.keep(step.to_json_string())
      version += 1
    })
  }
}

///|
test "action discovery never scans a row source or reuses a stale command" {
  let core = make_runtime()
  ignore(core.snapshot())
  let s = make_session()
  let page : Json = { "cmd": "actions", "key": "rows", "offset": 0, "limit": 2 }
  assert_true(@rows.command(s, core, page) is { "ok": false, .. })
  ignore(s.command({ "cmd": "activate", "id": "open", "rev": 1 }))
  assert_true(
    @rows.command(s, core, { "cmd": "actions" })
    is { "items": [{ "role": "dismiss", .. }], .. },
  )
  let available = @rows.command(s, core, page)
  assert_true(
    available
    is {
      "items": [{ "command": { "index": 0, .. }, .. }],
      "total": 1000000,
      "next_offset": 2,
      ..
    },
  )
  assert_false(available.stringify().contains("event_json"))
  assert_true(
    @rows.command(s, core, {
      "cmd": "actions",
      "key": "rows",
      "offset": 3,
      "limit": 1,
    })
    is { "items": [], "next_offset": 4, .. },
  )
  let last = @rows.command(s, core, {
    "cmd": "actions",
    "key": "rows",
    "offset": 999999,
    "generation": 1,
    "rev": 2,
  })
  guard last
    is { "items": [{ "command": command, .. }], "next_offset": Null, .. } else {
    fail("missing last row")
  }
  assert_eq(command, {
    "cmd": "activate_row",
    "key": "rows",
    "id": "row-999999",
    "index": 999999,
    "generation": 1,
    "rev": 2,
  })
  guard @rows.command(s, core, command) is { "event_json": event, .. } else {
    fail("expected row event")
  }
  assert_true(core.dispatch_json(event.stringify()) is Ok(_))
  assert_eq(core.model(), 1000000)
  assert_true(@rows.command(s, core, command) is { "ok": false, .. })
  assert_true(
    @rows.command(s, core, {
      "cmd": "actions",
      "key": "rows",
      "generation": 1,
      "offset": 999999,
    })
    is { "ok": false, .. },
  )
}
