///|
test "UiNode deterministic modifier chain round-trips JSON, DGW2, and exposes on_tap to Session" {
  let card = @ui.column(
      [
        @ui.text("title", Literal("Portfolio"), size=18, weight=600),
        @ui.text("sub", Literal("+4.2% today"), size=13),
      ],
      gap=4,
    )
    .padding(x=16, y=12)
    .background(@ui.paint(0xF5F7FA, dark=0x1C1F26))
    .clip_rounded(14)
    .padding(x=8, y=8)
    .opacity(0.95)
    .scale(0.98)
    .offset(x=4, y=-2)
    .rotation(1.5)
    .min_size(width=120, height=64)
    .max_size(width=480)
    .aspect_ratio(2.0)
    .shadow(2)
    .on_tap("portfolio-card", @ui.ui_dispatch({ "type": "open_portfolio" }))

  let sec = @ui.composed_section("hero", card)
  let json = sec.to_json_value()
  assert_eq(@ui.UiSection::from_json_value(json), Ok(sec))

  // Verify order is preserved in serialized JSON (padding -> background -> clip_rounded -> padding).
  let wire = json.stringify()
  let idx_bg = wire.find("\"kind\":\"background\"").unwrap()
  let idx_clip = wire.find("\"kind\":\"clip_rounded\"").unwrap()
  let idx_tap = wire.find("\"kind\":\"on_tap\"").unwrap()
  assert_true(idx_bg < idx_clip && idx_clip < idx_tap)

  // Verify DGW2 encodes composed section with modifiers cleanly.
  let rt : @core.Core[Bool, String] = @ui.app(
    init=() => @core.pure(false),
    update=(_, st) => @core.pure(st),
    view=(_, _) => @ui.ui_page("home", Literal("Home"), [@ui.stack([sec])]),
  )
  let snap = rt.host_step_binary(Snapshot)
  guard @core.decode_step_dgw2(snap) is Ok(frame) else {
    fail("decode DGW2 modifier snapshot failed")
  }
  assert_true(frame.ok && frame.slices.length() == 1 && frame.slices[0] is Screen("main", _))

  // Verify Agent-Native Session discovers and activates on_tap modifier target.
  let session = @ui.UiSession::new()
  assert_eq(
    session.present_layout(
      @ui.ui_page("home", Literal("Home"), [@ui.stack([sec])]),
    ),
    Ok(()),
  )
  let res = session.command({ "cmd": "activate", "id": "portfolio-card", "rev": 1 })
  assert_true(res is { "event_json": { "type": "open_portfolio", .. }, .. })
}

///|
test "UiNode without modifiers preserves v1 composition JSON shape" {
  let sec = @ui.composed_section("plain", @ui.text("t1", Literal("Hello")))
  let wire = sec.to_json_value().stringify()
  assert_true(!wire.contains("\"modifiers\""))
}

///|
test "Phase C-1 micro-interactions and declarative animations round-trip JSON, DGW2, and Session" {
  let pin_btn = @ui.ui_button(
    "ctx_pin",
    Literal("Pin"),
    @ui.ui_dispatch({ "type": "pin" }),
    icon=Some(Bookmark),
  )
  let del_btn = @ui.ui_button(
    "ctx_delete",
    Literal("Delete"),
    @ui.ui_dispatch({ "type": "delete" }),
    icon=Some(Trash),
    role=Destructive,
  )
  let archive_btn = @ui.ui_button(
    "swipe_archive",
    Literal("Archive"),
    @ui.ui_dispatch({ "type": "archive" }),
    icon=Some(Check),
  )
  let flag_btn = @ui.ui_button(
    "swipe_flag",
    Literal("Flag"),
    @ui.ui_dispatch({ "type": "flag" }),
    icon=Some(Heart),
    role=Primary,
  )

  let card = @ui.column(
      [@ui.text("msg", Literal("Quarterly review"), size=16, weight=600)],
      gap=4,
    )
    .padding(x=14, y=10)
    .context_menu([pin_btn, del_btn])
    .swipe_actions(leading=[flag_btn], trailing=[archive_btn])
    .animate(ms=240, curve=EaseInOut)
    .animate_spring(stiffness=360.0, damping=28.0)
    .transition(fade=true, slide_y=12, scale=0.96, ms=200, curve=EaseOut)
    .matched_id("card-42", group="inbox")

  let sec = @ui.composed_section("inbox_card", card)
  let json = sec.to_json_value()
  assert_eq(@ui.UiSection::from_json_value(json), Ok(sec))

  let wire = json.stringify()
  assert_true(wire.contains("\"kind\":\"context_menu\""))
  assert_true(wire.contains("\"kind\":\"swipe_actions\""))
  assert_true(wire.contains("\"kind\":\"animate\""))
  assert_true(wire.contains("\"kind\":\"transition\""))
  assert_true(wire.contains("\"kind\":\"matched_id\""))

  // Verify DGW2 binary round-trip.
  let rt : @core.Core[Bool, String] = @ui.app(
    init=() => @core.pure(false),
    update=(_, st) => @core.pure(st),
    view=(_, _) => @ui.ui_page("inbox", Literal("Inbox"), [@ui.stack([sec])]),
  )
  let snap = rt.host_step_binary(Snapshot)
  guard @core.decode_step_dgw2(snap) is Ok(frame) else {
    fail("decode DGW2 Phase C-1 snapshot failed")
  }
  assert_true(frame.ok && frame.slices.length() == 1)

  // Verify Agent-Native Session discovers and triggers context_menu and swipe_actions.
  let session = @ui.UiSession::new()
  assert_eq(
    session.present_layout(
      @ui.ui_page("inbox", Literal("Inbox"), [@ui.stack([sec])]),
    ),
    Ok(()),
  )
  let inspected = session.inspect_ui().stringify()
  assert_true(inspected.contains("\"id\":\"ctx_pin\""))
  assert_true(inspected.contains("\"role\":\"context_menu_item\""))
  assert_true(inspected.contains("\"id\":\"swipe_archive\""))
  assert_true(inspected.contains("\"role\":\"swipe_action\""))

  let r1 = session.command({ "cmd": "activate", "id": "ctx_pin", "rev": 1 })
  assert_true(r1 is { "event_json": { "type": "pin", .. }, .. })
  let r2 = session.command({ "cmd": "activate", "id": "swipe_flag", "rev": 2 })
  assert_true(r2 is { "event_json": { "type": "flag", .. }, .. })
  let r3 = session.command({ "cmd": "activate", "id": "swipe_archive", "rev": 3 })
  assert_true(r3 is { "event_json": { "type": "archive", .. }, .. })
}

///|
test "Phase C-1 rejects interactive modifiers in passive slots but allows animate/transition/matched_id" {
  let passive_ok = @ui.text("badge", Literal("Badge"))
    .animate(ms=180, curve=EaseOut)
    .transition(fade=true, scale=0.95, ms=160)
    .matched_id("badge-1")
  let btn_ok = @ui.ui_button(
    "b1",
    Literal("Open"),
    @ui.ui_dispatch({ "type": "open" }),
    content=passive_ok,
  )
  let sec_ok = @ui.ui_section("s1", [Button(btn_ok)])
  assert_eq(@ui.UiSection::from_json_value(sec_ok.to_json_value()), Ok(sec_ok))

  // Interactive context_menu inside a passive button content slot must be rejected by ui_slot.
  let bad_node = @ui.text("lbl", Literal("Label")).context_menu([
    @ui.ui_button("m1", Literal("Edit"), @ui.ui_dispatch({ "type": "edit" })),
  ])
  assert_true(@ui.ui_slot(bad_node) is None)
  let bad_btn = @ui.ui_button(
    "b2",
    Literal("Bad"),
    @ui.ui_dispatch({ "type": "bad" }),
    content=bad_node,
  )
  assert_true(bad_btn.content is None)
  // Also verify raw JSON decoding rejects interactive modifiers inside passive content slots.
  let bad_content = @ui.composed_section("tmp", bad_node).to_json_value()
  guard bad_content is Object({ "composition": bad_tree, .. }) else {
    fail("expected composition in temporary section")
  }
  guard btn_ok.to_json_value() is Object(btn_obj) else {
    fail("expected button json object")
  }
  btn_obj["content"] = bad_tree
  assert_true(@ui.UiButton::from_json_value(Json::object(btn_obj)) is Err(_))
}

///|
test "P1-A scroll snap, safe_area_inset, hover_style, and accessibility round-trip JSON, DGW2, and Session" {
  let card = @ui.scroll(
      @ui.row(
        [
          @ui.text("c1", Literal("Slide 1"), size=16, weight=600)
          .padding(x=12, y=8)
          .hover_style(
            background=@ui.paint(0xEEF2FF, dark=0x1E293B),
            scale=1.03,
            opacity=0.92,
          )
          .accessibility(
            label=Literal("Featured slide 1"),
            hint=Literal("Activates featured slide"),
            role=Button,
          )
          .on_tap("slide-1", @ui.ui_dispatch({ "type": "open_slide", "n": 1 })),
          @ui.text("c2", Literal("Slide 2"), size=16, weight=600),
        ],
        gap=12,
      ),
      axis=Horizontal,
      snap=Page,
    )
    .safe_area_inset(top=false, trailing=false, bottom=true, leading=false)

  let sec = @ui.composed_section("carousel", card)
  let json = sec.to_json_value()
  assert_eq(@ui.UiSection::from_json_value(json), Ok(sec))

  let wire = json.stringify()
  assert_true(wire.contains("\"snap\":\"page\""))
  assert_true(wire.contains("\"kind\":\"safe_area_inset\""))
  assert_true(wire.contains("\"safe_bottom\":true"))
  assert_true(wire.contains("\"kind\":\"hover_style\""))
  assert_true(wire.contains("\"kind\":\"accessibility\""))
  assert_true(wire.contains("\"role\":\"button\""))

  // Verify DGW2 binary round-trip.
  let rt : @core.Core[Bool, String] = @ui.app(
    init=() => @core.pure(false),
    update=(_, st) => @core.pure(st),
    view=(_, _) => @ui.ui_page("home", Literal("Home"), [@ui.stack([sec])]),
  )
  let snap = rt.host_step_binary(Snapshot)
  guard @core.decode_step_dgw2(snap) is Ok(frame) else {
    fail("decode DGW2 P1-A snapshot failed")
  }
  assert_true(frame.ok && frame.slices.length() == 1)

  // Verify Session uses accessibility label for on_tap target.
  let session = @ui.UiSession::new()
  assert_eq(
    session.present_layout(
      @ui.ui_page("home", Literal("Home"), [@ui.stack([sec])]),
    ),
    Ok(()),
  )
  let inspected = session.inspect_ui().stringify()
  assert_true(inspected.contains("\"id\":\"slide-1\""))
  assert_true(inspected.contains("Featured slide 1"))

  // Verify passive slots accept scroll snap, safe_area_inset, hover_style, and accessibility.
  let passive_ok = @ui.scroll(
      @ui.text("p1", Literal("Chip"))
      .hover_style(opacity=0.8)
      .accessibility(label=Literal("Chip label"), role=Summary),
      axis=Horizontal,
      snap=Aligned,
    )
    .safe_area_inset()
  let btn_ok = @ui.ui_button(
    "b_p1a",
    Literal("Open"),
    @ui.ui_dispatch({ "type": "open" }),
    content=passive_ok,
  )
  assert_true(btn_ok.content is Some(_))
  let sec_passive = @ui.ui_section("sp1a", [Button(btn_ok)])
  assert_eq(
    @ui.UiSection::from_json_value(sec_passive.to_json_value()),
    Ok(sec_passive),
  )

  // Verify invalid snap on non-scroll node is rejected.
  let bad_scroll_json : Json = {
    "id": "bad",
    "items": [],
    "composition": {
      "kind": "column",
      "slot": -1,
      "children": [],
      "gap": 0,
      "run_gap": 0,
      "align": "stretch",
      "axis": "",
      "snap": "page",
      "below": 0,
      "weight": 0,
    },
  }
  assert_true(@ui.UiSection::from_json_value(bad_scroll_json) is Err(_))
}
