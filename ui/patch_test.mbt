///|
#derive(Eq)
priv struct PatchModel {
  title : String
  count : Int32
  subtitle : String?
  slider : Double
  slider_label : String?
  query : String
  note : String
  date : String
  checked : Bool
  completed : Int32?
  progress_label : String
  disabled : Bool
  show_extra : Bool
  telemetry : Int32
}

///|
fn build_patch_page(m : PatchModel) -> @ui.UiLayout {
  let sub : @ui.UiText? = m.subtitle.map(s => Literal(s))
  let lbl : @ui.UiText? = m.slider_label.map(s => Literal(s))
  let items : Array[@ui.UiItem] = [
    @ui.ui_row(
      "status",
      Literal("Status"),
      subtitle?=sub,
      value=Literal(m.count.to_string()),
      disabled=m.disabled,
    ),
    @ui.slider(
      "vol",
      Literal("Volume"),
      m.slider,
      min=0.0,
      max=1.0,
      step=0.05,
      label?=lbl,
    ),
    @ui.text_field("query", Literal("Query"), m.query),
    @ui.text_area("note", Literal("Note"), m.note),
    @ui.date_picker("due", Literal("Due"), m.date),
    Toggle(
      id="alerts",
      title=Literal("Alerts"),
      subtitle=None,
      checked=m.checked,
      action=@ui.ui_event("toggle"),
    ),
    @ui.progress(
      "sync",
      Literal("Sync"),
      completed?=m.completed,
      total=10,
      label=Literal(m.progress_label),
    ),
  ]
  if m.show_extra {
    items.push(@ui.ui_row("extra", Literal("Extra")))
  }
  @ui.ui_page(
    "panel",
    Literal(m.title),
    [@ui.stack([@ui.ui_section("sec", items)])],
  )
}

///|
test "UiLayout::diff_values_patch emits compact patches and falls back on structural changes" {
  let base : PatchModel = {
    title: "Home",
    count: 1,
    subtitle: Some("Idle"),
    slider: 0.25,
    slider_label: Some("25%"),
    query: "ab",
    note: "line1",
    date: "2026-12-16",
    checked: false,
    completed: Some(2),
    progress_label: "20%",
    disabled: false,
    show_extra: false,
    telemetry: 10,
  }
  let updated : PatchModel = {
    ..base,
    title: "Home *",
    count: 2,
    subtitle: None,
    slider: 0.75,
    slider_label: None,
    query: "abc",
    note: "line1\nline2",
    date: "2026-12-20",
    checked: true,
    completed: Some(5),
    progress_label: "50%",
  }
  let p1 = build_patch_page(base)
  let p2 = build_patch_page(updated)
  assert_true(@ui.UiLayout::diff_values_patch(p1, p1) is None)
  guard @ui.UiLayout::diff_values_patch(p1, p2) is Some((patch_json, patch_wire)) else {
    fail("expected values patch")
  }
  assert_eq(patch_json.stringify(), patch_wire)
  guard patch_json is { "$values": Object(values), .. } else {
    fail("missing $values envelope")
  }
  assert_eq(values.get("$title"), Some(Json::string("Home *")))
  assert_eq(values.get("status.$subtitle"), Some(Json::null()))
  assert_eq(values.get("status.$value"), Some(Json::string("2")))
  assert_eq(values.get("vol"), Some(Json::number(0.75)))
  assert_eq(values.get("vol.$label"), Some(Json::null()))
  assert_eq(values.get("query"), Some(Json::string("abc")))
  assert_eq(values.get("note"), Some(Json::string("line1\nline2")))
  assert_eq(values.get("due"), Some(Json::string("2026-12-20")))
  assert_eq(values.get("alerts"), Some(Json::boolean(true)))
  assert_eq(
    values.get("sync"),
    Some(Json::object({ "completed": Json(5), "label": Json::string("50%") })),
  )
  // Round-trip via UiScreen::apply_values_patch and UiSession::present_json
  assert_eq(p1.screen.apply_values_patch(values), Ok(p2.screen))
  let session = @ui.UiSession::new()
  assert_eq(session.present_json(p1.to_json_value()), Ok(()))
  assert_eq(session.present_json(patch_json), Ok(()))
  assert_true(
    session.command({ "cmd": "control", "id": "vol" })
    is { "value": Number(0.75, ..), .. },
  )
  assert_true(
    session.command({ "cmd": "content" })
    is { "title": { "text": String("Home *"), .. }, .. },
  )
  // Structural or non-value property changes fall back to None (full render).
  assert_true(
    @ui.UiLayout::diff_values_patch(
      p1,
      build_patch_page({ ..base, disabled: true }),
    )
    is None,
  )
  // Adding a row emits a keyed $lists insert patch instead of full-screen bailout.
  guard @ui.UiLayout::diff_values_patch(
      p1,
      build_patch_page({ ..base, show_extra: true }),
    )
    is Some((insert_json, insert_wire)) else {
    fail("expected $lists insert patch for show_extra")
  }
  assert_eq(insert_json.stringify(), insert_wire)
  assert_true(insert_wire.contains("\"$lists\":"))
  assert_true(insert_wire.contains("\"op\":\"insert\""))
  assert_true(insert_wire.contains("\"extra\""))
  assert_true(!insert_wire.contains("\"sections\":"))
  guard insert_json is { "$values": Object(insert_vals), .. } else {
    fail("missing $values envelope for insert")
  }
  assert_eq(
    p1.screen.apply_values_patch(insert_vals),
    Ok(build_patch_page({ ..base, show_extra: true }).screen),
  )
}

///|
test "core emits $values on value-only steps and still materializes full slice and checkpoints" {
  let base : PatchModel = {
    title: "Home",
    count: 1,
    subtitle: Some("Idle"),
    slider: 0.25,
    slider_label: Some("25%"),
    query: "ab",
    note: "line1",
    date: "2026-12-16",
    checked: false,
    completed: Some(2),
    progress_label: "20%",
    disabled: false,
    show_extra: false,
    telemetry: 10,
  }
  let runtime : @core.Core[PatchModel, String] = @ui.app_with_selector(
    init=() => @core.pure(base),
    update=(op, m) => {
      match op {
        "slide" => @core.pure({ ..m, slider: 0.8, count: m.count + 1 })
        "tick_telemetry" => @core.pure({ ..m, telemetry: m.telemetry + 1 })
        "add_row" => @core.pure({ ..m, show_extra: true })
        _ => @core.pure(m)
      }
    },
    select=(m, _) => { ..m, telemetry: 0 },
    view=build_patch_page,
    slices={
      "telemetry": @core.Slice::select(
        (m, _) => m.telemetry,
        v => Json::object({ "fps": Json(v) }),
      ),
    },
  )
  let first = runtime.host_step(Snapshot)
  assert_true(first.contains("\"sections\""))
  // Custom telemetry-only update leaves "main" untouched and avoids re-rendering page.
  let tick_wire = runtime.host_step(Dispatch("{\"event\":\"tick_telemetry\"}"))
  assert_true(tick_wire.contains("\"changed_slices\":[\"telemetry\"]"))
  // Value-only update on main emits only $values patch.
  let patch_wire = runtime.host_step(Dispatch("{\"event\":\"slide\"}"))
  assert_true(patch_wire.contains("\"$values\":"))
  assert_true(!patch_wire.contains("\"sections\":"))
  // Debug slice query & slice_raw materialize the complete full screen JSON.
  let debug_slice = runtime.debug_command("{\"cmd\":\"slice\",\"key\":\"main\"}")
  assert_true(debug_slice.contains("\"sections\"") && debug_slice.contains("0.8"))
  assert_true(
    runtime.slice_raw("main") is Some(full_raw) &&
    full_raw.contains("\"sections\"") &&
    full_raw.contains("0.8"),
  )
  // Trace checkpoint / replay also preserves complete materialized state.
  let _ = runtime.debug_command("{\"cmd\":\"trace_start\"}")
  let _ = runtime.host_step(Dispatch("{\"event\":\"slide\"}"))
  let add_wire = runtime.host_step(Dispatch("{\"event\":\"add_row\"}"))
  assert_true(add_wire.contains("\"$lists\":") && add_wire.contains("\"extra\""))
  assert_true(!add_wire.contains("\"sections\":"))
  let _ = runtime.debug_command("{\"cmd\":\"trace_stop\"}")
  let replay = runtime.debug_command("{\"cmd\":\"trace_replay\"}")
  assert_true(
    replay.contains("\"ok\":true") &&
    replay.contains("\"verified\":true") &&
    replay.contains("\"compared_final_state\":true"),
  )
}

///|
test "UiLayout::diff_values_patch emits $selected_row, $toast, and $focus without full-screen bailout" {
  let base_layout = @ui.ui_page(
    "inbox",
    Literal("Inbox"),
    [
      @ui.stack([
        @ui.ui_section("sec", [
          @ui.text_field("compose", Literal("Reply"), ""),
        ]),
      ]),
    ],
    rows="items",
  )
  let with_transient = @ui.ui_page(
    "inbox",
    Literal("Inbox"),
    [
      @ui.stack([
        @ui.ui_section("sec", [
          @ui.text_field("compose", Literal("Reply"), ""),
        ]),
      ]),
    ],
    rows="items",
    selected_row="row-42",
    toast=@ui.ui_toast(
      "t1",
      Literal("Saved"),
      tone=Positive,
      on_dismiss=@ui.ui_event("dismiss_toast"),
    ),
    focus=@ui.ui_focus("compose", 1),
  )
  guard @ui.UiLayout::diff_values_patch(base_layout, with_transient)
    is Some((patch_json, patch_wire)) else {
    fail("expected transient $values patch")
  }
  assert_eq(patch_json.stringify(), patch_wire)
  assert_true(patch_wire.contains("\"$selected_row\":\"row-42\""))
  assert_true(patch_wire.contains("\"$toast\":"))
  assert_true(patch_wire.contains("\"$focus\":"))
  assert_true(!patch_wire.contains("\"sections\":"))
  guard patch_json is { "$values": Object(values), .. } else {
    fail("missing $values object")
  }
  guard base_layout.apply_values_patch(values) is Ok(patched_transient) else {
    fail("expected apply_values_patch to set transient fields")
  }
  assert_eq(patched_transient.to_json_value(), with_transient.to_json_value())
  // Clearing transient fields also patches cleanly via null values.
  guard @ui.UiLayout::diff_values_patch(with_transient, base_layout)
    is Some((clear_json, clear_wire)) else {
    fail("expected transient clear patch")
  }
  assert_eq(clear_json.stringify(), clear_wire)
  assert_true(clear_wire.contains("\"$selected_row\":null"))
  assert_true(clear_wire.contains("\"$toast\":null"))
  assert_true(clear_wire.contains("\"$focus\":null"))
  guard clear_json is { "$values": Object(clear_values), .. } else {
    fail("missing clear $values object")
  }
  guard with_transient.apply_values_patch(clear_values) is Ok(cleared) else {
    fail("expected apply_values_patch to clear transient fields")
  }
  assert_eq(cleared.to_json_value(), base_layout.to_json_value())
  // Session round-trip indexes $toast_dismiss on patch arrival and clears it on null.
  let session = @ui.UiSession::new()
  assert_eq(session.present_json(base_layout.to_json_value()), Ok(()))
  assert_eq(session.present_json(patch_json), Ok(()))
  assert_true(
    session.command({ "cmd": "activate", "id": "$toast_dismiss", "rev": 2 })
    is { "ok": True, .. },
  )
  assert_eq(session.present_json(clear_json), Ok(()))
  assert_true(
    session.command({ "cmd": "activate", "id": "$toast_dismiss", "rev": 3 })
    is { "ok": False, .. },
  )
}

///|
test "UiLayout::diff_values_patch emits minimal LIS $lists ops, handles sheets, sessions, bailouts, and validation" {
  // 1) Moving 1 item in a 10-item list produces exactly 1 move op.
  let rows10 : Array[@ui.UiItem] = []
  for i = 0; i < 10; i = i + 1 {
    rows10.push(@ui.ui_row("r-\{i}", Literal("Row \{i}")))
  }
  let moved10 : Array[@ui.UiItem] = []
  moved10.push(@ui.ui_row("r-9", Literal("Row 9")))
  for i = 0; i < 9; i = i + 1 {
    moved10.push(@ui.ui_row("r-\{i}", Literal("Row \{i}")))
  }
  let list_p1 = @ui.ui_page("list", Literal("List"), [
    @ui.stack([@ui.ui_section("sec", rows10)]),
  ])
  let list_p2 = @ui.ui_page("list", Literal("List"), [
    @ui.stack([@ui.ui_section("sec", moved10)]),
  ])
  guard @ui.UiLayout::diff_values_patch(list_p1, list_p2)
    is Some((move_json, move_wire)) else {
    fail("expected $lists move patch")
  }
  assert_eq(move_json.stringify(), move_wire)
  guard move_json
    is { "$values": { "$lists": [{ "section": "sec", "ops": Array(ops), .. }], .. }, .. } else {
    fail("expected single section ops array: " + move_wire)
  }
  assert_eq(ops.length(), 1)
  assert_true(ops[0] is { "op": "move", "id": "r-9", "index": Number(0.0, ..), .. })
  guard move_json is { "$values": Object(move_vals), .. } else { fail("shape") }
  assert_eq(list_p1.screen.apply_values_patch(move_vals), Ok(list_p2.screen))

  // 2) Combined remove + move + insert (head/mid/tail) + leaf edit across main + sheet.
  let main_before : Array[@ui.UiItem] = [
    @ui.ui_row("t-1", Literal("One")),
    @ui.ui_row("t-2", Literal("Two")),
    @ui.ui_row("t-3", Literal("Three")),
    @ui.ui_row("t-4", Literal("Four")),
  ]
  let main_after : Array[@ui.UiItem] = [
    @ui.ui_row("t-0", Literal("Zero")),
    @ui.ui_row("t-4", Literal("Four")),
    @ui.ui_row("t-1", Literal("One *")),
    @ui.ui_row("t-mid", Literal("Mid")),
    @ui.ui_row("t-3", Literal("Three")),
    Button(
      @ui.ui_button("t-new", Literal("New Action"), @ui.ui_event("new_act")),
    ),
  ]
  let sheet_before : Array[@ui.UiItem] = [
    @ui.ui_row("s-1", Literal("S1")),
    @ui.ui_row("s-2", Literal("S2")),
  ]
  let sheet_after : Array[@ui.UiItem] = [
    @ui.ui_row("s-2", Literal("S2 *")),
    @ui.ui_row("s-3", Literal("S3")),
  ]
  let combo_p1 = @ui.ui_page(
    "combo",
    Literal("Combo"),
    [@ui.stack([@ui.ui_section("tasks", main_before, reorderable=true)])],
    sheets=[
      {
        id: "editor",
        title: Literal("Editor"),
        sections: [@ui.ui_section("items", sheet_before)],
      },
    ],
  )
  let combo_p2 = @ui.ui_page(
    "combo",
    Literal("Combo"),
    [@ui.stack([@ui.ui_section("tasks", main_after, reorderable=true)])],
    sheets=[
      {
        id: "editor",
        title: Literal("Editor"),
        sections: [@ui.ui_section("items", sheet_after)],
      },
    ],
  )
  guard @ui.UiLayout::diff_values_patch(combo_p1, combo_p2)
    is Some((combo_json, combo_wire)) else {
    fail("expected combo $lists patch")
  }
  assert_eq(combo_json.stringify(), combo_wire)
  assert_true(combo_wire.contains("\"sheet\":\"editor\""))
  assert_true(combo_wire.contains("\"op\":\"remove\""))
  assert_true(combo_wire.contains("\"op\":\"move\""))
  assert_true(combo_wire.contains("\"op\":\"insert\""))
  guard combo_json is { "$values": Object(combo_vals), .. } else { fail("shape") }
  assert_eq(combo_p1.screen.apply_values_patch(combo_vals), Ok(combo_p2.screen))

  // 3) UiSession round-trip: inserted button is activatable, removed row gone, reorder ids updated.
  let session = @ui.UiSession::new()
  assert_eq(session.present_json(combo_p1.to_json_value()), Ok(()))
  assert_eq(session.present_json(combo_json), Ok(()))
  assert_true(
    session.command({ "cmd": "activate", "id": "t-new", "rev": 2 })
    is { "ok": true, "event_json": { "event": "new_act", .. }, .. },
  )
  assert_true(
    session.command({ "cmd": "activate", "id": "t-2", "rev": 3 })
    is { "ok": false, .. },
  )
  assert_true(
    session.command({ "cmd": "control", "id": "tasks" })
    is {
      "value": [
        String("t-0"),
        String("t-4"),
        String("t-1"),
        String("t-mid"),
        String("t-3"),
        String("t-new"),
      ],
      ..
    },
  )

  // 4) Bailout checks: Divider, composition, surviving non-leaf change, 100% sole-section replace.
  let with_div = @ui.ui_page("b", Literal("B"), [
    @ui.stack([@ui.ui_section("sec", [@ui.ui_row("a", Literal("A")), Divider])]),
  ])
  let without_div = @ui.ui_page("b", Literal("B"), [
    @ui.stack([@ui.ui_section("sec", [@ui.ui_row("a", Literal("A"))])]),
  ])
  assert_true(@ui.UiLayout::diff_values_patch(with_div, without_div) is None)
  let non_leaf_before = @ui.ui_page("b", Literal("B"), [
    @ui.stack([
      @ui.ui_section("sec", [
        @ui.ui_row("a", Literal("A")),
        @ui.ui_row("b", Literal("B")),
      ]),
    ]),
  ])
  let non_leaf_after = @ui.ui_page("b", Literal("B"), [
    @ui.stack([
      @ui.ui_section("sec", [
        @ui.ui_row("b", Literal("B"), disabled=true),
        @ui.ui_row("a", Literal("A")),
      ]),
    ]),
  ])
  assert_true(
    @ui.UiLayout::diff_values_patch(non_leaf_before, non_leaf_after) is None,
  )
  let replace_all_after = @ui.ui_page("b", Literal("B"), [
    @ui.stack([
      @ui.ui_section("sec", [
        @ui.ui_row("x", Literal("X")),
        @ui.ui_row("y", Literal("Y")),
      ]),
    ]),
  ])
  assert_true(
    @ui.UiLayout::diff_values_patch(non_leaf_before, replace_all_after) is None,
  )
  let comp_before = @ui.ui_page("c", Literal("C"), [
    @ui.stack([
      @ui.composed_section(
        "cs",
        @ui.column([@ui.custom_slot("s0", "t0", Literal("Slot"))]),
      ),
    ]),
  ])
  assert_true(
    @ui.UiLayout::diff_values_patch(comp_before, non_leaf_before) is None,
  )

  // 5) Validation rejections in apply_values_patch.
  let bad_cases : Array[Map[String, Json]] = [
    { "$lists": Json::array([]) },
    { "$lists": [{ "section": "missing", "ops": [{ "op": "remove", "id": "t-1" }] }] },
    {
      "$lists": [
        { "sheet": "nope", "section": "items", "ops": [{ "op": "remove", "id": "s-1" }] },
      ],
    },
    {
      "$lists": [
        { "section": "tasks", "ops": [{ "op": "remove", "id": "t-1" }] },
        { "section": "tasks", "ops": [{ "op": "remove", "id": "t-2" }] },
      ],
    },
    {
      "$lists": [
        { "section": "tasks", "ops": [{ "op": "move", "id": "t-1", "index": 99 }] },
      ],
    },
    {
      "$lists": [
        { "section": "tasks", "ops": [{ "op": "remove", "id": "does-not-exist" }] },
      ],
    },
    {
      "$lists": [
        {
          "section": "tasks",
          "ops": [
            {
              "op": "insert",
              "index": 0,
              "item": @ui.ui_row("t-1", Literal("Dup")).to_json_value(),
            },
          ],
        },
      ],
    },
    {
      "$lists": [
        { "section": "tasks", "ops": [{ "op": "insert", "index": 0, "item": { "kind": "unknown" } }] },
      ],
    },
  ]
  for bad in bad_cases {
    assert_true(combo_p1.screen.apply_values_patch(bad) is Err(_))
  }
}

///|
test "core batch dispatch merges multiple events into one $values + $lists patch" {
  let rt : @core.Core[(Int32, Array[String]), String] = @ui.app(
    init=() => @core.pure((0, ["a", "b"])),
    update=(op, st) => {
      let (vol, items) = st
      match op {
        "vol" => @core.pure((50, items))
        "add" => {
          let next = items.copy()
          next.push("c")
          @core.pure((vol, next))
        }
        _ => @core.pure(st)
      }
    },
    view=(st, _) => {
      let (vol, items) = st
      let ui_items : Array[@ui.UiItem] = [
        @ui.slider("vol", Literal("Volume"), vol.to_double(), min=0.0, max=100.0),
      ]
      for id in items {
        ui_items.push(@ui.ui_row(id, Literal(id)))
      }
      @ui.ui_page("b", Literal("Batch"), [@ui.stack([@ui.ui_section("s", ui_items)])])
    },
  )
  ignore(rt.host_step(Snapshot))
  let batched = rt.host_step(
    Dispatch("[{\"event\":\"vol\"},{\"event\":\"add\"}]"),
  )
  assert_true(batched.contains("\"$values\":"))
  assert_true(batched.contains("\"vol\":50"))
  assert_true(batched.contains("\"$lists\":"))
  assert_true(batched.contains("\"op\":\"insert\""))
  assert_true(!batched.contains("\"sections\":"))
}
