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
  assert_true(
    @ui.UiLayout::diff_values_patch(
      p1,
      build_patch_page({ ..base, show_extra: true }),
    )
    is None,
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
  let struct_wire = runtime.host_step(Dispatch("{\"event\":\"add_row\"}"))
  assert_true(struct_wire.contains("\"sections\"") && struct_wire.contains("\"extra\""))
  let _ = runtime.debug_command("{\"cmd\":\"trace_stop\"}")
  let replay = runtime.debug_command("{\"cmd\":\"trace_replay\"}")
  assert_true(
    replay.contains("\"ok\":true") &&
    replay.contains("\"verified\":true") &&
    replay.contains("\"compared_final_state\":true"),
  )
}
