///|
/// Tests for SwiftUI-aligned layout primitives, semantic controls,
/// row/page interaction modifiers, and pattern helpers.

///|
#derive(FromJson, ToJson)
priv enum ExpressiveEvent {
  Slide(Double)
  PickDate(String)
  Pin
  Delete
  Export
  Refresh
}

///|
test "scroll, wrap, weight, padding_edges, elevation, and patterns compose cleanly" {
  let chips = @ui.scroll(
    @ui.wrap(
      [
        @ui.text("c1", Literal("SwiftUI"), size=13)
        .padding_edges(top=4, trailing=10, bottom=4, leading=10)
        .background(@ui.paint(0xe6f3ba, dark=0x1b2827))
        .radius(12)
        .elevation(1),
        @ui.text("c2", Literal("Compose"), size=13)
        .padding_edges(top=4, trailing=10, bottom=4, leading=10)
        .radius(12)
        .elevation(2),
      ],
      gap=8,
      run_gap=6,
      align=Center,
    ),
    axis=Horizontal,
  )
  let weighted = @ui.row(
    [
      @ui.text("left", Literal("1/3")).weight(1),
      @ui.text("right", Literal("2/3")).weight(2),
    ],
    gap=12,
  )
  let sheet : @ui.UiSheet = {
    id: "details",
    title: Literal("Details"),
    sections: [
      @ui.composed_section(
        "sheet-empty",
        @ui.empty_state(
          "empty",
          Literal("Nothing here"),
          Literal("Add an item to begin."),
          action=@ui.ui_button("pin", Literal("Pin"), @ui.ui_event(Pin)),
        ),
      ),
    ],
  }
  let page = @ui.ui_page(
    "expressive",
    Literal("Expressive"),
    [
      @ui.grid(
        [
          @ui.composed_section(
            "hero-sec",
            @ui.column(
              [
                @ui.hero(
                  "h1",
                  Literal("Title"),
                  subtitle=Literal("Subtitle"),
                  mono_detail="#TAG",
                  primary_action=@ui.ui_button(
                    "export",
                    Literal("Export"),
                    @ui.ui_event(Export),
                    role=Primary,
                  ),
                ),
                @ui.metric_strip("m1", [
                  { label: Literal("FPS"), value: Literal("120"), },
                  { label: Literal("Drop"), value: Literal("0"), },
                ]),
              ],
              gap=12,
            ),
          ),
          @ui.composed_section("layout-sec", @ui.column([chips, weighted], gap=10)),
        ],
        columns=2,
      ),
    ],
    sheets=[sheet],
    on_refresh=@ui.ui_event(Refresh),
    refreshing=false,
  )
  assert_eq(page.to_json_string(), page.to_json_value().stringify())
  let session = @ui.UiSession::new()
  assert_eq(session.present_layout(page), Ok(()))
  assert_eq(session.present_json(page.to_json_value()), Ok(()))
  // Sheet composition validates cleanly and is accepted by UiScreen::from_json_value.
  assert_eq(
    @ui.UiScreen::from_json_value(page.screen.to_json_value()),
    Ok(page.screen),
  )
}

///|
test "slider, date_picker, menu, row actions, and refresh integrate with UiSession and app" {
  let app : @core.Core[(Double, String, Bool), ExpressiveEvent] = @ui.app(
    init=() => @core.pure((25.0, "2026-12-16", false)),
    update=(ev, state) => {
      let (vol, day, pinned) = state
      @core.pure(
        match ev {
          Slide(v) => (v, day, pinned)
          PickDate(d) => (vol, d, pinned)
          Pin => (vol, day, !pinned)
          Delete => (0.0, day, false)
          Export | Refresh => state
        },
      )
    },
    on_input=(id, input) => {
      match (id, input) {
        ("volume", Number(v)) => Ok(Slide(v))
        ("due", Date(d)) => Ok(PickDate(d))
        _ => Err("unknown input: " + id)
      }
    },
    view=(state, _) => {
      let (vol, day, pinned) = state
      @ui.ui_page(
        "controls",
        Literal("Controls"),
        [
          @ui.stack([
            @ui.ui_section("items", [
              @ui.slider(
                "volume",
                Literal("Volume"),
                vol,
                min=0.0,
                max=100.0,
                step=5.0,
                label=Literal("\{vol.to_int()}%"),
              ),
              @ui.date_picker(
                "due",
                Literal("Due date"),
                day,
                mode=Date,
                min="2026-01-01",
                max="2026-12-31",
              ),
              @ui.menu(
                "more",
                Literal("More"),
                [
                  @ui.ui_button("export", Literal("Export"), @ui.ui_event(Export)),
                  @ui.ui_button(
                    "delete_all",
                    Literal("Delete all"),
                    @ui.ui_event(Delete, confirm={
                      title: Literal("Delete?"),
                      body: None,
                      confirm_label: Literal("Delete"),
                      cancel_label: None,
                      destructive: true,
                    }),
                    role=Destructive,
                  ),
                ],
                icon=Wrench,
              ),
              @ui.ui_row(
                "task-1",
                Literal(if pinned { "Pinned task" } else { "Task 1" }),
                action=@ui.ui_event(Pin),
                actions=[
                  @ui.ui_button("pin-btn", Literal("Toggle pin"), @ui.ui_event(Pin)),
                ],
              ),
            ]),
          ]),
        ],
        on_refresh=@ui.ui_event(Refresh),
        refreshing=false,
      )
    },
  )
  let snap = app.snapshot()
  let session = @ui.UiSession::new()
  assert_eq(session.present_json(snap.slices["main"]), Ok(()))
  let inspected = session.inspect_ui()
  assert_true(
    inspected
    is {
      "controls": [
        { "id": "volume", "role": "slider", .. },
        { "id": "due", "role": "date_picker", .. },
        { "id": "export", "role": "menu_item", .. },
        { "id": "delete_all", "role": "menu_item", .. },
        { "id": "task-1", "role": "row", .. },
        { "id": "pin-btn", "role": "row_action", .. },
        { "id": "$refresh", "role": "refresh", .. },
      ],
      ..
    },
    msg=inspected.stringify(),
  )
  assert_true(
    session.command({ "cmd": "control", "id": "volume" })
    is { "value": 25, .. },
  )
  assert_true(
    session.command({ "cmd": "control", "id": "due" })
    is { "value": "2026-12-16", .. },
  )
  // Out-of-bounds slider & date rejected
  assert_true(
    session.command({ "cmd": "edit", "rev": 1, "id": "volume", "value": 105 })
    is { "ok": false, .. },
  )
  assert_true(
    session.command({
      "cmd": "edit",
      "rev": 1,
      "id": "due",
      "value": "2025-12-31",
    })
    is { "ok": false, .. },
  )
  assert_true(
    session.command({
      "cmd": "edit",
      "rev": 1,
      "id": "due",
      "value": "not-a-date",
    })
    is { "ok": false, .. },
  )
  // Valid slider edit
  guard session.command({
      "cmd": "edit",
      "rev": 1,
      "id": "volume",
      "value": 60.0,
    })
    is { "event_json": slide_ev, "rev": 2, .. } else {
    fail("expected slider event")
  }
  assert_true(app.dispatch_json(slide_ev.stringify()) is Ok(_))
  assert_eq(app.model().0, 60.0)
  // Valid date edit
  guard session.command({
      "cmd": "edit",
      "rev": 2,
      "id": "due",
      "value": "2026-06-15",
    })
    is { "event_json": date_ev, "rev": 3, .. } else {
    fail("expected date event")
  }
  assert_true(app.dispatch_json(date_ev.stringify()) is Ok(_))
  assert_eq(app.model().1, "2026-06-15")
  // Row secondary action & refresh activation
  guard session.command({ "cmd": "activate", "rev": 3, "id": "pin-btn" })
    is { "event_json": pin_ev, "rev": 4, .. } else {
    fail("expected row action event")
  }
  assert_true(app.dispatch_json(pin_ev.stringify()) is Ok(_))
  assert_eq(app.model().2, true)
  guard session.command({ "cmd": "activate", "rev": 4, "id": "$refresh" })
    is {
      "event_json": { "event": "Refresh", .. },
      "rev": 5,
      ..
    } else {
    fail("expected refresh event")
  }
  // Destructive menu item triggers confirmation first
  assert_true(
    session.command({ "cmd": "activate", "rev": 5, "id": "delete_all" })
    is { "confirm": { "destructive": true, .. }, "rev": 6, .. },
  )
  guard session.command({ "cmd": "confirm", "rev": 6 })
    is { "event_json": del_ev, .. } else {
    fail("expected confirm event")
  }
  assert_true(app.dispatch_json(del_ev.stringify()) is Ok(_))
  assert_eq(app.model(), (0.0, "2026-06-15", false))
}

///|
test "audit_safety rejects invalid slider, date_picker, empty menu, and unconfirmed destructive row action" {
  let bad = @ui.ui_screen("bad", Literal("Bad"), [
    @ui.ui_section("s", [
      @ui.slider("sl", Literal("S"), 150.0, min=0.0, max=100.0),
      @ui.date_picker("dp", Literal("D"), "2026-13-40", mode=Date),
      @ui.menu("mn", Literal("M"), []),
      @ui.ui_row(
        "r",
        Literal("R"),
        actions=[
          @ui.ui_button(
            "rm",
            Literal("Remove"),
            @ui.ui_event(Delete),
            role=Destructive,
          ),
        ],
      ),
    ]),
  ])
  assert_eq(@ui.audit_safety(bad).length(), 4)
}

///|
test "gradients and materials encode, validate, and reject malformed wire specs" {
  let grad_bg = @ui.linear_gradient(
    [
      @ui.gradient_stop(0, @ui.paint(0x0f766e, dark=0x134e4a, opacity=92)),
      @ui.gradient_stop(100, @ui.paint(0x1d4ed8, dark=0x1e3a8a, opacity=88)),
    ],
    angle=135,
  )
  let grad_text = @ui.radial_gradient(
    [
      @ui.gradient_stop(0, @ui.paint(0xffffff, dark=0xf0f9ff)),
      @ui.gradient_stop(100, @ui.paint(0xcffafe, dark=0x7dd3fc)),
    ],
    cx=30,
    cy=40,
  )
  let node = @ui.column([
      @ui.text("hero-title", Literal("Gradient Hero"), size=24, gradient=grad_text),
      @ui.text("thin", Literal("Thin")).material(Thin),
      @ui.text("regular", Literal("Regular")).material(Regular),
      @ui.text("thick", Literal("Thick")).material(Thick),
    ])
    .padding(x=16, y=14)
    .radius(16)
    .elevation(2)
    .background_gradient(grad_bg)
    .material(Regular)
  let page = @ui.ui_page("grad", Literal("Gradients"), [
    @ui.stack([@ui.composed_section("g-sec", node)]),
  ])
  assert_eq(page.to_json_string(), page.to_json_value().stringify())
  let session = @ui.UiSession::new()
  assert_eq(session.present_layout(page), Ok(()))
  assert_eq(
    @ui.UiScreen::from_json_value(page.screen.to_json_value()),
    Ok(page.screen),
  )

  // Reject < 2 stops
  let bad_stops : Json = {
    "id": "bad",
    "title": { "kind": "literal", "text": "Bad" },
    "title_mode": "large",
    "sections": [
      {
        "id": "s",
        "header": null,
        "footer": null,
        "items": [],
        "composition": {
          "kind": "column",
          "slot": -1,
          "children": [],
          "gap": 0,
          "run_gap": 0,
          "align": "stretch",
          "axis": "",
          "below": 0,
          "weight": 0,
          "width": 0,
          "height": 0,
          "pad_top": 0,
          "pad_trailing": 0,
          "pad_bottom": 0,
          "pad_leading": 0,
          "radius": 0,
          "elevation": 0,
          "gradient": {
            "kind": "linear",
            "angle": 135,
            "cx": 50,
            "cy": 50,
            "stops": [{ "position": 0, "paint": { "light": 0, "dark": 0, "opacity": 100 } }],
          },
        },
      },
    ],
    "sheets": [],
  }
  assert_true(@ui.UiScreen::from_json_value(bad_stops) is Err(_))

  // Reject out-of-range angle and unknown material
  let bad_material : Json = {
    "id": "bad",
    "title": { "kind": "literal", "text": "Bad" },
    "title_mode": "large",
    "sections": [
      {
        "id": "s",
        "header": null,
        "footer": null,
        "items": [],
        "composition": {
          "kind": "column",
          "slot": -1,
          "children": [],
          "gap": 0,
          "run_gap": 0,
          "align": "stretch",
          "axis": "",
          "below": 0,
          "weight": 0,
          "width": 0,
          "height": 0,
          "pad_top": 0,
          "pad_trailing": 0,
          "pad_bottom": 0,
          "pad_leading": 0,
          "radius": 0,
          "elevation": 0,
          "material": "frosted",
        },
      },
    ],
    "sheets": [],
  }
  assert_true(@ui.UiScreen::from_json_value(bad_material) is Err(_))

  let bad_angle : Json = {
    "id": "bad",
    "title": { "kind": "literal", "text": "Bad" },
    "title_mode": "large",
    "sections": [
      {
        "id": "s",
        "header": null,
        "footer": null,
        "items": [],
        "composition": {
          "kind": "column",
          "slot": -1,
          "children": [],
          "gap": 0,
          "run_gap": 0,
          "align": "stretch",
          "axis": "",
          "below": 0,
          "weight": 0,
          "width": 0,
          "height": 0,
          "pad_top": 0,
          "pad_trailing": 0,
          "pad_bottom": 0,
          "pad_leading": 0,
          "radius": 0,
          "elevation": 0,
          "gradient": {
            "kind": "linear",
            "angle": 420,
            "cx": 50,
            "cy": 50,
            "stops": [
              { "position": 0, "paint": { "light": 0, "dark": 0, "opacity": 100 } },
              { "position": 100, "paint": { "light": 16777215, "dark": 16777215, "opacity": 100 } },
            ],
          },
        },
      },
    ],
    "sheets": [],
  }
  assert_true(@ui.UiScreen::from_json_value(bad_angle) is Err(_))
}

///|
test "custom_slot and ui_toast encode, validate, and integrate with UiSession and patch diffing" {
  let slot_node = @ui.column([
    @ui.custom_slot("waveform", "telemetry", Literal("Native waveform canvas"), ratio=1.8),
  ])
  let undo_btn = @ui.ui_button("undo-pin", Literal("Undo"), @ui.ui_event(Pin))
  let toast1 = @ui.ui_toast(
    "t1",
    Literal("Saved preset"),
    tone=Positive,
    duration_ms=2500,
    action=undo_btn,
    on_dismiss=@ui.ui_event(Refresh),
  )
  let page1 = @ui.ui_page(
    "slot-toast",
    Literal("Slot & Toast"),
    [@ui.stack([@ui.composed_section("slot-sec", slot_node)])],
    toast=toast1,
  )
  assert_eq(page1.to_json_string(), page1.to_json_value().stringify())

  let session = @ui.UiSession::new()
  assert_eq(session.present_layout(page1), Ok(()))
  assert_eq(session.present_json(page1.to_json_value()), Ok(()))
  let inspected = session.inspect_ui()
  assert_true(
    inspected
    is {
      "controls": [
        { "id": "undo-pin", "role": "toast_action", .. },
        { "id": "$toast_dismiss", "role": "toast_dismiss", .. },
      ],
      ..
    },
    msg=inspected.stringify(),
  )
  assert_true(
    session.command({ "cmd": "activate", "rev": 2, "id": "undo-pin" })
    is { "event_json": { "event": "Pin", .. }, "rev": 3, .. },
  )
  assert_true(
    session.command({ "cmd": "activate", "rev": 3, "id": "$toast_dismiss" })
    is { "event_json": { "event": "Refresh", .. }, "rev": 4, .. },
  )

  // Toast changes emit a $values patch with $toast instead of falling back to full UiLayout.
  let page2 = @ui.ui_page(
    "slot-toast",
    Literal("Slot & Toast"),
    [@ui.stack([@ui.composed_section("slot-sec", slot_node)])],
    toast=@ui.ui_toast("t2", Literal("Updated"), tone=Warning),
  )
  assert_true(
    page1.diff_values_patch(page2) is Some((_, wire)) &&
    wire.contains("\"$toast\":"),
  )

  // Reject malformed custom slot identifier & invalid toast duration.
  let bad_custom : Json = {
    "id": "bad",
    "title": { "kind": "literal", "text": "Bad" },
    "title_mode": "large",
    "sections": [
      {
        "id": "s",
        "header": null,
        "footer": null,
        "items": [
          {
            "kind": "row",
            "id": "bad-id",
            "title": { "kind": "literal", "text": "Fallback" },
            "subtitle": null,
            "value": null,
            "icon": null,
            "tone": "default",
            "accessory": { "kind": "none" },
            "disabled": false,
            "action": null,
            "actions": [],
          },
        ],
        "composition": {
          "kind": "custom",
          "slot": 0,
          "children": [],
          "gap": 0,
          "run_gap": 0,
          "align": "stretch",
          "axis": "",
          "below": 0,
          "weight": 0,
          "width": 0,
          "height": 0,
          "pad_top": 0,
          "pad_trailing": 0,
          "pad_bottom": 0,
          "pad_leading": 0,
          "radius": 0,
          "elevation": 0,
          "custom": { "id": "bad/slash", "slice": "telemetry", "ratio": 1.0 },
        },
      },
    ],
    "sheets": [],
  }
  assert_true(@ui.UiScreen::from_json_value(bad_custom) is Err(_))

  let bad_toast : Json = {
    "id": "bad-t",
    "title": { "kind": "literal", "text": "Bad" },
    "title_mode": "large",
    "sections": [],
    "sheets": [],
    "toast": {
      "id": "t",
      "message": { "kind": "literal", "text": "Oops" },
      "tone": "default",
      "duration_ms": 99999,
      "action": null,
      "on_dismiss": null,
    },
  }
  let bad_session = @ui.UiSession::new()
  assert_true(bad_session.present_json(bad_toast) is Err(_))
}

///|
test "page and submit targets cannot overwrite controls during presentation" {
  let session = @ui.UiSession::new()
  let action = @ui.ui_event(Pin)
  let field = @ui.text_field("q", Literal("Query"), "", on_submit=action)
  let section = @ui.ui_section("controls", [field])
  let groups = [@ui.stack([section])]
  let title = @ui.UiText::Literal("Home")
  assert_eq(session.present_layout(@ui.ui_page("p", title, groups)), Ok(()))
  let before = session.inspect_ui()
  for
    page in [
      @ui.ui_page("p", title, groups, search=@ui.ui_search("q", "")),
      @ui.ui_page("p", title, groups, shortcuts=[
        @ui.ui_shortcut("q", "k", action),
      ]),
      @ui.ui_page(
        "p",
        title,
        groups,
        toast=@ui.ui_toast("t", title, action=@ui.ui_button("q", title, action)),
      ),
      @ui.ui_page("p", title, [
        @ui.stack([
          @ui.ui_section("s", [field, @ui.slider("q.$submit", title, 0.5)]),
        ]),
      ]),
    ] {
    assert_true(session.present_layout(page) is Err(_))
    assert_true(session.present_json(page.to_json_value()) is Err(_))
    assert_eq(session.inspect_ui(), before)
  }
}

///|
test "page search, programmatic focus, and shortcuts wire parity and validation" {
  let plain = @ui.ui_page(
    "plain",
    Literal("Plain"),
    [@ui.stack([@ui.ui_section("sec", [Divider])])],
  )
  let plain_wire = plain.to_json_string()
  assert_eq(plain_wire, plain.to_json_value().stringify())
  assert_true(!plain_wire.contains("\"search\":"))
  assert_true(!plain_wire.contains("\"focus\":"))
  assert_true(!plain_wire.contains("\"shortcuts\":"))

  let search = @ui.ui_search(
    "channel-search",
    "gpu",
    placeholder=Literal("Search channels"),
    on_submit=@ui.ui_dispatch({ "event": "SubmitSearch" }),
  )
  let focus = @ui.ui_focus("channel-search", 1)
  let sc1 = @ui.ui_shortcut(
    "sc-search",
    "K",
    @ui.ui_dispatch({ "event": "FocusSearch" }),
    modifiers=[Primary],
    label=Literal("Focus Search"),
    allow_in_input=true,
  )
  let sc2 = @ui.ui_shortcut(
    "sc-slash",
    "/",
    @ui.ui_dispatch({ "event": "QuickFind" }),
    modifiers=[Shift],
  )
  assert_eq(sc1.key, "k")
  assert_eq(sc2.key, "slash")

  let sec = @ui.ui_section("controls", [
    @ui.slider("gain", Literal("Gain"), 42.0),
    Divider,
  ])
  let page1 = @ui.ui_page(
    "studio",
    Literal("Studio · 42%"),
    [@ui.stack([sec])],
    search~,
    focus~,
    shortcuts=[sc1, sc2],
  )
  assert_eq(page1.to_json_string(), page1.to_json_value().stringify())
  assert_true(page1.to_json_string().contains("\"search\":"))
  assert_true(page1.to_json_string().contains("\"focus\":"))
  assert_true(page1.to_json_string().contains("\"shortcuts\":"))

  let session = @ui.UiSession::new()
  assert_eq(session.present_layout(page1), Ok(()))
  assert_eq(session.present_json(page1.to_json_value()), Ok(()))
  let inspected = session.inspect_ui()
  assert_true(
    inspected
    is {
      "controls": [
        { "id": "gain", "role": "slider", .. },
        { "id": "channel-search", "role": "search", .. },
        { "id": "$search_submit", "role": "search_submit", .. },
        { "id": "sc-search", "role": "shortcut", .. },
        { "id": "sc-slash", "role": "shortcut", .. },
      ],
      ..
    },
    msg=inspected.stringify(),
  )
  let edit_reply = session.command({
    "cmd": "edit",
    "rev": 2,
    "id": "channel-search",
    "value": "latency",
  })
  assert_true(
    edit_reply
    is {
      "event_json": {
        "$dengui_input": {
          "id": "channel-search",
          "kind": "text",
          "value": "latency",
          ..
        },
        ..
      },
      "rev": 3,
      ..
    },
    msg=edit_reply.stringify(),
  )
  assert_true(
    session.command({ "cmd": "activate", "rev": 3, "id": "$search_submit" })
    is { "event_json": { "event": "SubmitSearch", .. }, "rev": 4, .. },
  )
  assert_true(
    session.command({ "cmd": "activate", "rev": 4, "id": "sc-search" })
    is { "event_json": { "event": "FocusSearch", .. }, "rev": 5, .. },
  )

  // Slider slot delta succeeds when search/focus/shortcuts remain unchanged.
  let sec_slid = @ui.ui_section("controls", [
    @ui.slider("gain", Literal("Gain"), 77.0),
    Divider,
  ])
  let page_slid = @ui.ui_page(
    "studio",
    Literal("Studio · 77%"),
    [@ui.stack([sec_slid])],
    search~,
    focus~,
    shortcuts=[sc1, sc2],
  )
  assert_true(page1.diff_values_patch(page_slid) is Some(_))

  // Incrementing focus.seq emits a $values patch with $focus instead of falling back to full layout.
  let page_refocus = @ui.ui_page(
    "studio",
    Literal("Studio · 77%"),
    [@ui.stack([sec_slid])],
    search~,
    focus=@ui.ui_focus("channel-search", 2),
    shortcuts=[sc1, sc2],
  )
  assert_true(
    page_slid.diff_values_patch(page_refocus) is Some((_, wire)) &&
    wire.contains("\"$focus\":{\"id\":\"channel-search\",\"seq\":2}"),
  )

  // Validation rejections.
  fn screen_with(key : String, val : Json) -> Json {
    let m : Map[String, Json] = {
      "id": "bad",
      "title": { "kind": "literal", "text": "Bad" },
      "title_mode": "large",
      "sections": [],
      "sheets": [],
    }
    m[key] = val
    Json::object(m)
  }
  let bad_cases : Array[Json] = [
    screen_with("search", {
      "id": "",
      "value": "",
      "placeholder": null,
      "disabled": false,
      "on_submit": null,
    }),
    screen_with("search", {
      "id": "$search",
      "value": "",
      "placeholder": null,
      "disabled": false,
      "on_submit": null,
    }),
    screen_with("search", {
      "id": "s",
      "value": "a\nb",
      "placeholder": null,
      "disabled": false,
      "on_submit": null,
    }),
    screen_with("focus", { "id": "s", "seq": 0 }),
    screen_with("shortcuts", [
      {
        "id": "sc",
        "key": "f13",
        "modifiers": ["primary"],
        "label": null,
        "action": {
          "event_json": { "event": "X" },
          "open_sheet": null,
          "dismiss_sheet": false,
          "confirm": null,
        },
        "allow_in_input": false,
      },
    ]),
    screen_with("shortcuts", [
      {
        "id": "sc",
        "key": "K",
        "modifiers": ["primary"],
        "label": null,
        "action": {
          "event_json": { "event": "X" },
          "open_sheet": null,
          "dismiss_sheet": false,
          "confirm": null,
        },
        "allow_in_input": false,
      },
    ]),
    screen_with("shortcuts", [
      {
        "id": "sc",
        "key": "k",
        "modifiers": ["primary", "primary"],
        "label": null,
        "action": {
          "event_json": { "event": "X" },
          "open_sheet": null,
          "dismiss_sheet": false,
          "confirm": null,
        },
        "allow_in_input": false,
      },
    ]),
    screen_with("shortcuts", [
      {
        "id": "dup",
        "key": "k",
        "modifiers": ["primary"],
        "label": null,
        "action": {
          "event_json": { "event": "X" },
          "open_sheet": null,
          "dismiss_sheet": false,
          "confirm": null,
        },
        "allow_in_input": false,
      },
      {
        "id": "dup",
        "key": "r",
        "modifiers": ["primary"],
        "label": null,
        "action": {
          "event_json": { "event": "Y" },
          "open_sheet": null,
          "dismiss_sheet": false,
          "confirm": null,
        },
        "allow_in_input": false,
      },
    ]),
  ]
  for bad in bad_cases {
    let s = @ui.UiSession::new()
    assert_true(s.present_json(bad) is Err(_), msg=bad.stringify())
  }
  let too_many : Array[Json] = []
  for i in 0..<33 {
    too_many.push({
      "id": "sc-\{i}",
      "key": "k",
      "modifiers": ["primary"],
      "label": null,
      "action": {
        "event_json": { "event": "X" },
        "open_sheet": null,
        "dismiss_sheet": false,
        "confirm": null,
      },
      "allow_in_input": false,
    })
  }
  let s_many = @ui.UiSession::new()
  assert_true(
    s_many.present_json(screen_with("shortcuts", Json::array(too_many)))
    is Err(_),
  )
}
