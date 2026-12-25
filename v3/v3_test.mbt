///|
priv struct TaskItem {
  id : String
  title : String
  done : Bool
}

///|
priv struct TodoModel {
  draft : String
  tasks : Array[TaskItem]
  toast_msg : String?
}

///|
priv enum TodoEvent {
  EditDraft(String)
  AddTask
  ToggleTask(String)
  DismissToast
}

///|
fn make_todo_app() -> @v3.App[TodoModel, TodoEvent] {
  @v3.App::new(
    init=fn() {
      @core.pure({
        draft: "",
        tasks: [{ id: "t1", title: "Ship V3", done: false, }],
        toast_msg: None,
      })
    },
    update=fn(event, model) {
      match event {
        EditDraft(v) => @core.pure({ ..model, draft: v, })
        AddTask =>
          if model.draft == "" {
            @core.pure(model)
          } else {
            let next_id = "t\{model.tasks.length() + 1}"
            let next_tasks = model.tasks.copy()
            next_tasks.push({ id: next_id, title: model.draft, done: false, })
            @core.pure({
              draft: "",
              tasks: next_tasks,
              toast_msg: Some("Added \{model.draft}"),
            })
          }
        ToggleTask(id) => {
          let next_tasks = model.tasks.map(fn(t) {
            if t.id == id {
              { ..t, done: !t.done, }
            } else {
              t
            }
          })
          @core.pure({ ..model, tasks: next_tasks, })
        }
        DismissToast => @core.pure({ ..model, toast_msg: None, })
      }
    },
    view=fn(model, env) {
      let mut completed = 0
      for t in model.tasks {
        if t.done {
          completed += 1
        }
      }
      let rows : Array[(String, Array[@wire_v3.Node])] = model.tasks.map(fn(t) {
        let status = if t.done { "Done" } else { "Open" }
        (
          t.id,
          [
            @wire_v3.text(t.title, modifiers=[@wire_v3.Modifier::Flex(1.0)]),
            @wire_v3.button(status, action="toggle:\{t.id}"),
          ],
        )
      })
      let layout_label = if env.is_compact() { "Compact" } else { "Wide" }
      let children : Array[@wire_v3.Node] = [
        @v3.card(
          "Tasks (\{layout_label})",
          subtitle="Pure MoonBit composed UI",
          test_id="main-card",
          children=[
            @v3.progress(
              completed.to_double(),
              max=model.tasks.length().to_double(),
              label="Completion",
            ),
            @wire_v3.row(modifiers=[@wire_v3.Modifier::Gap(8.0)], children=[
              @wire_v3.input(
                model.draft,
                action="draft",
                placeholder="New task",
              ),
              @wire_v3.button("Add", action="add", disabled=model.draft == ""),
            ]),
            @v3.data_table(["Task", "State"], rows),
          ],
        ),
      ]
      match model.toast_msg {
        Some(msg) =>
          children.push(
            @v3.toast(
              msg,
              tone=@v3.Tone::Success,
              dismiss_action="dismiss_toast",
              test_id="toast",
            ),
          )
        None => ()
      }
      @wire_v3.column(modifiers=[@wire_v3.Modifier::Gap(12.0)], children~)
    },
    decode_event=fn(raw) {
      guard raw is Object(obj) else { return Err("expected object") }
      match obj.get("type") {
        Some(String("dengui.action")) =>
          match obj.get("action") {
            Some(String("add")) => Ok(AddTask)
            Some(String("dismiss_toast")) => Ok(DismissToast)
            Some(String(act)) if act.has_prefix("toggle:") =>
              Ok(ToggleTask(act[7:].to_owned()))
            _ => Err("unknown action")
          }
        Some(String("dengui.input")) =>
          match (obj.get("action"), obj.get("value")) {
            (Some(String("draft")), Some(String(val))) => Ok(EditDraft(val))
            _ => Err("unknown input")
          }
        _ => Err("unknown event type")
      }
    },
    view_slices=fn(model, _) { { "draft": @json.Json::string(model.draft) } },
  )
}

///|
test "headless Session drives pure V3 app, composed components, Env, and forking" {
  let session = @v3.Session::start(make_todo_app())
  assert_true(session.has_text("Ship V3"))
  assert_true(session.audit().ok())

  // Add button is disabled while draft is empty.
  assert_true(session.click("add") is Err(_))

  // Typing enables Add button with minimal UpdateProps ops.
  let typed = session.type_text("draft", "Write docs")
  assert_true(typed is Ok(_))
  let added = session.click("add")
  assert_true(added is Ok(_))
  assert_true(session.has_text("Write docs"))
  assert_true(session.find_by_test_id("toast") is Some(_))

  // Forking isolates speculative mutations from parent session.
  let branch = session.fork()
  assert_true(branch.click("dismiss_toast") is Ok(_))
  assert_true(branch.find_by_test_id("toast") is None)
  assert_true(session.find_by_test_id("toast") is Some(_))

  // Environment viewport change updates pure (Model, Env) view.
  let resized = session.set_viewport(375.0, 812.0)
  assert_true(resized.stats.updated >= 1)
  assert_true(session.has_text("Tasks (Compact)"))
}

///|
test "virtual clock advances Environment.now_ms and samples analytic spring" {
  let session = @v3.Session::start(make_todo_app())
  let t0 = session.now_ms()
  ignore(session.advance_ms(250L))
  assert_eq(session.now_ms(), t0 + 250L)
  assert_eq(session.app().environment().now_ms, t0 + 250L)

  let spring = @wire_v3.SpringConfig::snappy()
  assert_eq(session.sample_spring(spring, 0.0, 1.0, 0L), 0.0)
  let mid = session.sample_spring(spring, 0.0, 1.0, 100L)
  assert_true(mid > 0.2 && mid < 1.2)
  let end = session.sample_spring(spring, 0.0, 1.0, 1500L)
  assert_true(end > 0.99 && end < 1.01)
}

///|
test "Policy audit flags missing a11y labels, duplicate sibling keys, and depth" {
  let bad_tree = @wire_v3.column(children=[
    @wire_v3.button("", action="mystery"),
    @wire_v3.image("https://example.com/a.png"),
    @wire_v3.text("First", key="dup"),
    @wire_v3.text("Second", key="dup"),
  ])
  let report = @v3.audit_node(bad_tree, policy={
    ..@v3.AuditPolicy::default(),
    max_depth: 1,
    depth_level: @v3.PolicyLevel::Warning,
  })
  assert_eq(report.ok(), false)
  assert_eq(report.error_count(), 3)
  assert_eq(report.warning_count(), 1)
  assert_true(report.to_json().stringify().contains("tree.duplicate_key"))
}

///|
test "App reset produces self-healing Reset wire envelope" {
  let app = make_todo_app()
  ignore(app.snapshot())
  let recovered = app.reset()
  let wire = recovered.to_wire_json().stringify()
  assert_true(wire.contains("\"version\":3"))
  assert_true(wire.contains("\"op\":\"reset\""))
  assert_true(recovered.slices.contains("draft"))
}

///|
test "composed search_picker and chart pass Policy audit and emit pure primitives" {
  let picker = @v3.search_picker(
    "tok",
    [
      @v3.PickerOption::new("tokyo", "Tokyo", detail="Japan"),
      @v3.PickerOption::new("osaka", "Osaka", detail="Japan"),
      @v3.PickerOption::new("seoul", "Seoul", detail="Korea"),
    ],
    selected="tokyo",
    query_action="search_city",
    select_action_prefix="pick_city",
    test_id="city-picker",
  )
  assert_true(@v3.audit_node(picker).ok())
  let picker_json = picker.to_json().stringify()
  assert_true(picker_json.contains("✓ Tokyo"))
  assert_false(picker_json.contains("Osaka"))
  assert_true(picker_json.contains("pick_city:tokyo"))

  let series = @v3.chart(
    "Weekly Velocity",
    [
      @v3.ChartPoint::new("Mon", 12.0),
      @v3.ChartPoint::new("Tue", 24.0),
      @v3.ChartPoint::new("Wed", 18.0),
    ],
    test_id="velocity-chart",
  )
  assert_true(@v3.audit_node(series).ok())
  let chart_json = series.to_json().stringify()
  assert_true(chart_json.contains("\"kind\":\"path\""))
  assert_true(chart_json.contains("\"kind\":\"font_weight\""))
  assert_true(chart_json.contains("Weekly Velocity"))
}

///|
test "switch, checkbox, tabs, and badge pass audit and Session::submit fires on_submit" {
  let tree = @wire_v3.column(children=[
    @v3.switch(true, action="toggle_dark", label="Dark Mode", test_id="sw"),
    @v3.checkbox(false, "Accept Terms", action="toggle_tos", test_id="cb"),
    @v3.tabs(
      [("all", "All"), ("open", "Open")],
      "all",
      action_prefix="tab",
      test_id="tabs",
    ),
    @v3.badge("Beta", tone=@v3.Tone::Accent, test_id="badge"),
  ])
  assert_true(@v3.audit_node(tree).ok())
  let encoded = tree.to_json().stringify()
  assert_true(encoded.contains("\"role\":\"switch\""))
  assert_true(encoded.contains("\"role\":\"checkbox\""))
  assert_true(encoded.contains("\"role\":\"navigation\""))
  assert_true(encoded.contains("Beta"))

  let form_app : @v3.App[String, String] = @v3.App::new(
    init=fn() { @core.pure("") },
    update=fn(ev, model) {
      if ev == "submit" {
        @core.pure("submitted:\{model}")
      } else {
        @core.pure(ev)
      }
    },
    view=fn(model, _) {
      @wire_v3.column(children=[
        @wire_v3.input(model, action="edit", on_submit="submit"),
        @wire_v3.text(model),
      ])
    },
    decode_event=fn(raw) {
      match raw {
        Object(obj) =>
          match (obj.get("type"), obj.get("action"), obj.get("value")) {
            (Some(String("dengui.input")), Some(String("edit")), Some(String(v))) =>
              Ok(v)
            (Some(String("dengui.action")), Some(String("submit")), _) =>
              Ok("submit")
            _ => Err("bad event")
          }
        _ => Err("bad event")
      }
    },
  )
  let session = @v3.Session::start(form_app)
  assert_true(session.type_text("edit", "hello") is Ok(_))
  assert_true(session.submit("submit") is Ok(_))
  assert_true(session.has_text("submitted:hello"))
}

///|
test "V3 App emits effects/sub_ops and resolves async effect results incrementally" {
  let app : @v3.App[String, String] = @v3.App::new(
    init=fn() {
      @core.with_effect(
        "loading",
        @core.effect_timer_after(20, fn(_) { Some("loaded") }),
      )
    },
    update=fn(ev, _model) { @core.pure(ev) },
    view=fn(model, _) { @wire_v3.text(model) },
    decode_event=fn(_) { Err("unused") },
    subscriptions=fn(model, _) {
      if model == "loading" {
        [@core.sub_interval("heartbeat", 100, fn(_) { None })]
      } else {
        []
      }
    },
  )
  let snap = app.snapshot()
  assert_eq(snap.effects.length(), 1)
  assert_eq(snap.sub_ops.length(), 1)
  let snap_json = snap.to_wire_json().stringify()
  assert_true(snap_json.contains("\"effects\":["))
  assert_true(snap_json.contains("\"timer.after\""))
  assert_true(snap_json.contains("\"sub_ops\":["))

  let resolved = app.resolve(snap.effects[0].id, "{\"ok\":true}")
  assert_eq(app.model(), "loaded")
  assert_eq(resolved.ops.length(), 1)
  assert_eq(resolved.sub_ops.length(), 1)
  assert_true(resolved.to_wire_json().stringify().contains("\"op\":\"stop\""))
}

///|
test "components, tones, icons, theme, and session helpers cover edge branches" {
  let dark = @v3.Theme::for_env({
    ..@core.Environment::default(),
    color_scheme: "dark",
  })
  let light = @v3.Theme::for_env(@core.Environment::default())
  assert_true(dark.is_dark)
  assert_false(light.is_dark)

  let root = @wire_v3.column(children=[
    @v3.card("Title", subtitle="Sub", test_id="card-1", children=[
      @v3.badge("Neutral", tone=@v3.Tone::Neutral),
      @v3.badge("Success", tone=@v3.Tone::Success),
      @v3.badge("Warning", tone=@v3.Tone::Warning),
      @v3.badge("Danger", tone=@v3.Tone::Danger),
    ]),
    @v3.toast(
      "Saved",
      visible=false,
      tone=@v3.Tone::Danger,
      action_label="Undo",
      action="undo",
      dismiss_action="dismiss",
      test_id="toast-1",
    ),
    @v3.banner(
      "Notice",
      body="Details",
      tone=@v3.Tone::Warning,
      action_label="Fix",
      action="fix",
    ),
    @v3.progress(-5.0, max=0.0, label="Zero"),
    @v3.progress(-5.0, max=100.0, label="Low"),
    @v3.progress(150.0, max=100.0, label="High"),
    @v3.metric("Users", "42", delta="+3"),
    @v3.data_table(["Name"], [("1", [@wire_v3.text("Ada")])]),
    @v3.empty_state("Nothing", body="Empty", action_label="Add", action="add"),
    @v3.search_picker(
      "zzz",
      [@v3.PickerOption::new("a", "Alpha")],
      query_action="q",
      select_action_prefix="sel",
    ),
    @v3.chart("Empty", []),
    @v3.icon_music_note(),
    @v3.icon_play(),
    @v3.icon_pause(),
    @v3.icon_heart(),
    @v3.icon_heart_outline(),
    @v3.icon_queue(),
    @v3.icon_prev(),
    @v3.icon_next(),
    @v3.icon_search(),
  ])
  assert_true(@v3.audit_node(root).ok())

  let strict_policy : @v3.AuditPolicy = {
    ..@v3.AuditPolicy::default(),
    max_depth: 1,
    depth_level: @v3.PolicyLevel::Error,
    max_nodes: 2,
    nodes_level: @v3.PolicyLevel::Warning,
  }
  let report = @v3.audit_node(root, policy=strict_policy)
  assert_false(report.ok())
  let rjson = report.to_json().stringify()
  assert_true(rjson.contains("ux.max_depth"))
  assert_true(rjson.contains("ux.max_nodes"))

  // Exercise Session guard error branches and drag/drop helper.
  let dnd_app : @v3.App[String, String] = @v3.App::new(
    init=fn() { @core.pure("idle") },
    update=fn(ev, _) { @core.pure(ev) },
    view=fn(state, _) {
      @wire_v3.column(children=[
        @wire_v3.text(state, modifiers=[@wire_v3.Modifier::Draggable("item:1")]),
        @wire_v3.column(modifiers=[@wire_v3.Modifier::DropTarget("drop_here")]),
        @wire_v3.button("Go", action="go", modifiers=[
          @wire_v3.Modifier::OnTap("tap_go"),
        ]),
      ])
    },
    decode_event=fn(raw) {
      match raw {
        Object(obj) =>
          match obj.get("value") {
            Some(String(v)) => Ok(v)
            _ => Ok("clicked")
          }
        _ => Err("bad")
      }
    },
  )
  let s = @v3.Session::start(dnd_app)
  assert_true(s.click("missing") is Err(_))
  assert_true(s.type_text("missing", "x") is Err(_))
  assert_true(s.submit("missing") is Err(_))
  assert_true(s.drop_on("drop_here", "missing") is Err(_))
  assert_true(s.drop_on("missing", "item:1") is Err(_))
  assert_true(s.drop_on("drop_here", "item:1") is Ok(_))
  assert_true(s.has_text("item:1"))
  assert_true(s.click("tap_go") is Ok(_))
  assert_true(s.now_ms() >= 0L)
  assert_true(s.last_frame().ops.length() > 0)
  let forked = s.fork()
  assert_true(forked.app().model() == "clicked")
  assert_true(s.current_node().kind.tag() == "column")
}
