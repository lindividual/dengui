///|
test "Phase C-2: Multi-level NavigationStack round-trips JSON, wire, and Agent-Native pop" {
  let root_sec = @ui.ui_section("root", [
    Button(
      @ui.ui_button(
        "open-detail",
        Literal("Open Detail"),
        @ui.ui_dispatch({ "type": "push", "id": "detail-1" }),
      ),
    ),
  ])
  let level1 = @ui.ui_nav_entry("detail-1", Literal("Detail 1"), [
    @ui.ui_section("d1", [
      Button(
        @ui.ui_button(
          "open-sub",
          Literal("Open Sub"),
          @ui.ui_dispatch({ "type": "push", "id": "detail-2" }),
        ),
      ),
    ]),
  ])
  let level2 = @ui.ui_nav_entry("detail-2", Literal("Detail 2"), [
    @ui.ui_section("d2", [
      Button(
        @ui.ui_button(
          "save-sub",
          Literal("Save Sub"),
          @ui.ui_dispatch({ "type": "save_sub" }),
        ),
      ),
    ]),
  ])
  let page = @ui.ui_page("home", Literal("Home"), [@ui.stack([root_sec])]).nav_stack(
    @ui.ui_nav_stack(
      [level1, level2],
      on_pop=@ui.ui_dispatch({ "type": "pop_nav" }),
    ),
  )

  // Canonical wire JSON string matches to_json_value().stringify() byte-for-byte.
  let wire = page.to_json_string()
  assert_eq(wire, page.to_json_value().stringify())
  assert_true(wire.contains("\"nav_stack\":"))

  // DGW2 binary encoding succeeds cleanly.
  let st = @core.Dgw2StringTable::new()
  let bin = page.encode_dgw2_screen(st)
  assert_true(bin.length() > 0)

  // UiSession indexes top-of-stack controls and exposes pop command.
  let session = @ui.UiSession::new()
  assert_eq(session.present_json(page.to_json_value()), Ok(()))
  let snap = session.inspect_ui()
  assert_true(snap is { "nav_depth": 2, "nav_top": "detail-2", .. })
  let actions = session.command({ "cmd": "actions" })
  let actions_str = actions.stringify()
  assert_true(actions_str.contains("\"id\":\"save-sub\""))
  assert_true(actions_str.contains("\"role\":\"pop\""))
  assert_false(actions_str.contains("\"id\":\"open-detail\""))

  // Headless pop dispatches on_pop event.
  let popped = session.command({ "cmd": "pop", "rev": 1 })
  assert_true(
    popped is { "ok": true, "event_json": { "type": "pop_nav", .. }, .. },
  )
}

///|
test "Phase C-2: Anchored Popover and FullScreenCover round-trip and expose session controls" {
  let root_sec = @ui.ui_section("main", [
    Button(
      @ui.ui_button(
        "filter-btn",
        Literal("Filters"),
        @ui.ui_dispatch({ "type": "open_filters" }),
      ),
    ),
  ])
  let pop = @ui.ui_popover(
    "filter-pop",
    "filter-btn",
    [
      @ui.ui_section("pop-sec", [
        Button(
          @ui.ui_button(
            "apply-filter",
            Literal("Apply"),
            @ui.ui_dispatch({ "type": "apply_filter" }),
          ),
        ),
      ]),
    ],
    on_dismiss=@ui.ui_dispatch({ "type": "close_popover" }),
    edge=Bottom,
  )
  let page_pop = @ui.ui_page("home", Literal("Home"), [@ui.stack([root_sec])]).present_popover(
    pop,
  )
  assert_eq(page_pop.to_json_string(), page_pop.to_json_value().stringify())
  assert_true(page_pop.to_json_string().contains("\"popover\":"))

  let session = @ui.UiSession::new()
  assert_eq(session.present_json(page_pop.to_json_value()), Ok(()))
  let snap = session.inspect_ui()
  assert_true(
    snap is { "popover": "filter-pop", "popover_anchor": "filter-btn", .. },
  )
  let actions_str = session.command({ "cmd": "actions" }).stringify()
  assert_true(actions_str.contains("\"id\":\"apply-filter\""))
  assert_true(actions_str.contains("\"role\":\"dismiss_popover\""))

  let dismissed = session.command({ "cmd": "dismiss_popover", "rev": 1 })
  assert_true(
    dismissed
    is { "ok": true, "event_json": { "type": "close_popover", .. }, .. },
  )

  // FullScreenCover placement on sheet presentation.
  let cover : @ui.UiSheet = {
    id: "onboarding",
    title: Literal("Welcome"),
    sections: [
      @ui.ui_section("step-1", [
        Button(
          @ui.ui_button(
            "finish",
            Literal("Finish"),
            @ui.ui_dispatch({ "type": "finish" }),
          ),
        ),
      ]),
    ],
  }
  let page_cover = @ui.ui_page("home", Literal("Home"), [@ui.stack([root_sec])]).present_fullscreen(
    cover,
    on_dismiss="close_cover",
  )
  assert_eq(page_cover.to_json_string(), page_cover.to_json_value().stringify())
  assert_true(
    page_cover.to_json_string().contains("\"placement\":\"fullscreen\""),
  )

  let s2 = @ui.UiSession::new()
  assert_eq(s2.present_json(page_cover.to_json_value()), Ok(()))
  let snap2 = s2.inspect_ui()
  assert_true(
    snap2 is { "sheet": "onboarding", "sheet_placement": "fullscreen", .. },
  )
}

///|
test "Phase C-2: Declarative Draggable and DropTarget modifiers validate, round-trip, and dispatch drop" {
  let card = @ui.text("task-label", Literal("Ship Phase C-2")).draggable(
    "card-1",
    "task-42",
    drag_type="task",
  )
  let done_col = @ui.text("done-label", Literal("Done")).drop_target(
    "col-done",
    accepts=["task"],
  )
  let archive_col = @ui.text("archive-label", Literal("Archive")).drop_target(
    "col-archive",
    accepts=["note"],
    on_drop=@ui.ui_dispatch({ "type": "archived" }),
  )
  let board = @ui.compose("board", @ui.row([card, done_col, archive_col]))
  let page = @ui.ui_page("kanban", Literal("Board"), [board])
  assert_eq(page.to_json_string(), page.to_json_value().stringify())
  assert_true(page.to_json_string().contains("\"kind\":\"draggable\""))
  assert_true(page.to_json_string().contains("\"kind\":\"drop_target\""))

  // Passive slots reject draggable and drop_target modifiers.
  assert_true(@ui.ui_slot(card) is None)
  assert_true(@ui.ui_slot(done_col) is None)

  // Agent-Native Session discovers draggable/drop_target and dispatches drop.
  let session = @ui.UiSession::new()
  assert_eq(session.present_json(page.to_json_value()), Ok(()))
  let actions_str = session.command({ "cmd": "actions" }).stringify()
  assert_true(actions_str.contains("\"role\":\"draggable\""))
  assert_true(actions_str.contains("\"role\":\"drop_target\""))

  // Accepted drop emits $dengui_input decoded as UiInput::Drop.
  let dropped = session.command({
    "cmd": "drop",
    "source_id": "card-1",
    "target_id": "col-done",
    "rev": 1,
  })
  assert_true(dropped is { "ok": true, "event_json": _, .. })
  guard dropped is { "event_json": ev, .. } else { fail("missing event_json") }
  let decoded : Result[String, String] = @ui.decode_input_event(ev, (
    target_id,
    input,
  ) => {
    match (target_id, input) {
      ("col-done", Drop(payload~, drag_type~, source_id~)) =>
        Ok(
          target_id +
          ":" +
          drag_type +
          ":" +
          payload +
          ":" +
          source_id.unwrap_or(""),
        )
      _ => Err("unexpected input")
    }
  })
  assert_eq(decoded, Ok("col-done:task:task-42:card-1"))

  // Mismatched drag_type is rejected cleanly.
  let bad_drop = session.command({
    "cmd": "drop",
    "source_id": "card-1",
    "target_id": "col-archive",
    "rev": 2,
  })
  assert_true(bad_drop is { "ok": false, .. })
}
