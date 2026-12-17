///|
#derive(Eq, Debug, FromJson, ToJson)
pub(all) enum Tab {
  Live
  Charts
  Motion
}

///|
#derive(Eq, Debug, FromJson, ToJson)
pub(all) enum Page {
  Home
  StageDetail(Int32)
}

///|
#derive(Eq, Debug, FromJson, ToJson)
pub(all) enum Sheet {
  Summary
}

///|
#derive(Eq, Debug, FromJson, ToJson)
pub(all) enum MotionPreset {
  Standard
  Snappy
  Gentle
}

///|
#derive(Eq)
pub struct Model {
  nav : @navigation.Navigation[Tab, Page, Sheet]
  gain : Double
  workers : Int32
  boost : Bool
  preset : String
  schedule : String
  notes : String
  selected_day : Int32
  motion_preset : MotionPreset
  refresh_count : Int32
  toast_seq : Int32
  toast_msg : (String, @ui.UiTone, Bool)?
  search_query : String
  focus_seq : Int32
  focus_target : String?
}

///|
#derive(FromJson, ToJson)
pub(all) enum Event {
  SelectTab(Tab)
  SetGain(Double)
  SetWorkers(Double)
  ToggleBoost
  ApplyProfile(String, Double, Int32, Bool)
  SetPresetName(String)
  SetSchedule(String)
  SetNotes(String)
  SetSearch(String)
  FocusSearch
  SubmitSearch
  SelectDay(Int32)
  SetMotionPreset(MotionPreset)
  OpenStageDetail(Int32)
  OpenSummary
  DismissSummary
  DismissToast
  Pop
  Refresh
}

///|
#derive(ToJson)
priv struct FrameSample {
  day : Int32
  fps : Double
  cpu_us : Double
}

///|
fn frame_samples() -> Array[FrameSample] {
  [
    { day: 1, fps: 118.0, cpu_us: 3.8 },
    { day: 2, fps: 120.0, cpu_us: 3.1 },
    { day: 3, fps: 119.0, cpu_us: 3.5 },
    { day: 4, fps: 120.0, cpu_us: 2.9 },
    { day: 5, fps: 120.0, cpu_us: 3.0 },
    { day: 6, fps: 117.0, cpu_us: 4.1 },
    { day: 7, fps: 120.0, cpu_us: 2.8 },
  ]
}

///|
fn sample_for(day : Int32) -> FrameSample {
  let list = frame_samples()
  let idx = (day - 1).clamp(min=0, max=list.length() - 1)
  list[idx]
}

///|
fn motion_theme_for(preset : MotionPreset) -> @motion.MotionTheme {
  match preset {
    Standard => @motion.MotionTheme::default()
    Snappy =>
      @motion.MotionTheme::new(
        route_ms=200,
        tab_ms=140,
        card_ms=220,
        fade_ms=120,
        press_ms=40,
        release_ms=180,
        press_percent=95,
        parallax_percent=18,
        corner=16,
      )
    Gentle =>
      @motion.MotionTheme::new(
        route_ms=420,
        tab_ms=280,
        card_ms=460,
        fade_ms=300,
        press_ms=90,
        release_ms=380,
        press_percent=92,
        parallax_percent=28,
        corner=24,
      )
  }
}

///|
fn preset_wire(preset : MotionPreset) -> String {
  match preset {
    Standard => "standard"
    Snappy => "snappy"
    Gentle => "gentle"
  }
}

///|
fn tab_id(tab : Tab) -> String {
  match tab {
    Live => "live"
    Charts => "charts"
    Motion => "motion"
  }
}

///|
pub fn initial_model() -> Model {
  {
    nav: @navigation.Navigation::new(Live, Home)
      .add_tab(Charts, Home)
      .add_tab(Motion, Home),
    gain: 48.0,
    workers: 8,
    boost: false,
    preset: "Balanced",
    schedule: "2026-12-16",
    notes: "Drag sliders continuously to test $values slot updates at 120Hz feel.",
    selected_day: 4,
    motion_preset: Snappy,
    refresh_count: 0,
    toast_seq: 0,
    toast_msg: None,
    search_query: "",
    focus_seq: 0,
    focus_target: None,
  }
}

///|
pub fn reduce(ev : Event, m : Model) -> Model {
  match ev {
    SelectTab(tab) => { ..m, nav: m.nav.select(tab) }
    SetGain(val) => { ..m, gain: val.clamp(min=0.0, max=100.0) }
    SetWorkers(val) => { ..m, workers: val.round().to_int().clamp(min=1, max=32) }
    ToggleBoost => { ..m, boost: !m.boost }
    ApplyProfile(name, gain, workers, boost) => {
      let seq = m.toast_seq + 1
      {
        ..m,
        preset: name,
        gain,
        workers,
        boost,
        toast_seq: seq,
        toast_msg: Some(
          ("Preset: \{name} (\{gain.round().to_int()}%)", Positive, true),
        ),
      }
    }
    SetPresetName(name) => { ..m, preset: name }
    SetSchedule(date) => { ..m, schedule: date }
    SetNotes(text) => { ..m, notes: text }
    SetSearch(q) => { ..m, search_query: q }
    FocusSearch =>
      {
        ..m,
        nav: m.nav.select(Live).reset(),
        focus_seq: m.focus_seq + 1,
        focus_target: Some("channel-search"),
      }
    SubmitSearch => {
      let count = matching_channels(m.search_query).length()
      let seq = m.toast_seq + 1
      let msg = if m.search_query.trim() == "" {
        "Showing all 16 channels"
      } else {
        "Matched \{count}/16 channels"
      }
      { ..m, toast_seq: seq, toast_msg: Some((msg, Positive, false)) }
    }
    SelectDay(day) => { ..m, selected_day: day.clamp(min=1, max=7) }
    SetMotionPreset(p) => {
      let seq = m.toast_seq + 1
      {
        ..m,
        motion_preset: p,
        toast_seq: seq,
        toast_msg: Some(("Motion: \{preset_wire(p)}", Accent, false)),
      }
    }
    OpenStageDetail(idx) => {
      let c = idx.clamp(min=1, max=16)
      { ..m, nav: m.nav.select(Live).push(StageDetail(c)) }
    }
    OpenSummary => { ..m, nav: m.nav.present(Summary) }
    DismissSummary => { ..m, nav: m.nav.dismiss() }
    DismissToast => { ..m, toast_msg: None }
    Pop => { ..m, nav: m.nav.pop() }
    Refresh => {
      let next_count = m.refresh_count + 1
      let seq = m.toast_seq + 1
      {
        ..m,
        refresh_count: next_count,
        toast_seq: seq,
        toast_msg: Some(("Refreshed telemetry (#\{next_count})", Positive, false)),
      }
    }
  }
}

///|
fn matching_channels(query : String) -> Array[Int32] {
  let q = query.trim().to_owned().to_lower()
  let out : Array[Int32] = []
  for i in 0..<16 {
    let ch = i + 1
    if q == "" {
      out.push(ch)
    } else {
      let hay = "channel \{ch} ch-\{ch}"
      if hay.contains(q) {
        out.push(ch)
      }
    }
  }
  out
}

///|
fn live_sections(m : Model) -> Array[@ui.UiSection] {
  let gain_pct = m.gain.round().to_int()
  let mult = if m.boost { 2 } else { 1 }
  let throughput = gain_pct * m.workers * mult
  let load_pct = ((gain_pct * 3 + m.workers * 4) / 4).clamp(min=0, max=100)
  let hero_grad = @ui.linear_gradient(
    [
      @ui.gradient_stop(0, @ui.paint(0xe0f2fe, dark=0x0f293a, opacity=96)),
      @ui.gradient_stop(100, @ui.paint(0xeff6ff, dark=0x1e1b4b, opacity=94)),
    ],
    angle=135,
  )
  let accent_text_grad = @ui.linear_gradient(
    [
      @ui.gradient_stop(0, @ui.paint(0x0f766e, dark=0x5eead4)),
      @ui.gradient_stop(100, @ui.paint(0x1d4ed8, dark=0x93c5fd)),
    ],
    angle=90,
  )
  let header_node = @ui.column(
    [
      @ui.text(
        "studio-badge",
        Literal("SHADER GRADIENT · \{m.preset}"),
        size=12,
        weight=700,
        tracking=1.0,
        gradient=accent_text_grad,
      ),
      @ui.hero(
        "studio-hero",
        Literal("120Hz Slot Bench · \{m.preset}"),
        subtitle=Literal("Drag sliders: only leaf slots patch via $values"),
      ),
      @ui.metric_strip("live-metrics", [
        { label: Literal("Gain"), value: Literal("\{gain_pct}%") },
        { label: Literal("Workers"), value: Literal("\{m.workers}×") },
        { label: Literal("Throughput"), value: Literal("\{throughput} op/s") },
      ]),
    ],
    gap=12,
  )
  .padding(x=16, y=14)
  .radius(16)
  .elevation(2)
  .material(Regular)
  .background_gradient(hero_grad)
  let matched_channels = matching_channels(m.search_query)
  let telemetry_rows : Array[@ui.UiItem] = []
  for ch in matched_channels {
    let ch_load = ((gain_pct + ch * 3) % 100)
    telemetry_rows.push(
      @ui.ui_row(
        "ch-\{ch}",
        Literal("Channel \{ch}"),
        action=@ui.ui_event(OpenStageDetail(ch)),
        subtitle=Literal(if m.boost { "Boosted slot" } else { "Standard slot" }),
        value=Literal("\{ch_load}%"),
        accessory=Chevron,
      ),
    )
  }
  if telemetry_rows.is_empty() {
    telemetry_rows.push(
      @ui.ui_row(
        "no-channels",
        Literal("No matching channels"),
        subtitle=Literal("Clear search to see all 16 channels"),
        icon=Info,
      ),
    )
  }
  let channels_header = if m.search_query.trim() == "" {
    "16 Live Telemetry Channels"
  } else {
    "Filtered Channels (\{matched_channels.length()})"
  }
  [
    @ui.composed_section("live-banner", header_node),
    @ui.ui_section(
      "live-controls",
      [
        @ui.slider(
          "gain",
          Literal("Signal Gain"),
          m.gain,
          min=0.0,
          max=100.0,
          step=1.0,
          label=Literal("\{gain_pct}%"),
        ),
        @ui.slider(
          "workers",
          Literal("Worker Lanes"),
          m.workers.to_double(),
          min=1.0,
          max=32.0,
          step=1.0,
          label=Literal("\{m.workers} lanes"),
        ),
        @ui.progress(
          "load-bar",
          Literal("Pipeline Load"),
          completed=load_pct,
          total=100,
          label=Literal("\{load_pct}%"),
        ),
        Toggle(
          id="boost",
          title=Literal("2× Turbo Boost"),
          subtitle=Some(Literal("Multiplies live throughput metric")),
          checked=m.boost,
          action=@ui.ui_event(ToggleBoost),
        ),
        @ui.menu(
          "quick-presets",
          Literal("Quick Presets"),
          [
            @ui.ui_button(
              "preset-quiet",
              Literal("Quiet (20% · 4 lanes)"),
              @ui.ui_event(ApplyProfile("Quiet", 20.0, 4, false)),
            ),
            @ui.ui_button(
              "preset-balanced",
              Literal("Balanced (50% · 8 lanes)"),
              @ui.ui_event(ApplyProfile("Balanced", 50.0, 8, false)),
            ),
            @ui.ui_button(
              "preset-turbo",
              Literal("Turbo (92% · 24 lanes · 2×)"),
              @ui.ui_event(ApplyProfile("Turbo", 92.0, 24, true)),
            ),
          ],
          icon=Sparkles,
        ),
        @ui.text_field(
          "preset",
          Literal("Profile Name"),
          m.preset,
          placeholder=Literal("Balanced"),
        ),
        @ui.date_picker(
          "schedule",
          Literal("Capture Date"),
          m.schedule,
          mode=Date,
        ),
        @ui.ui_row(
          "quick-actions",
          Literal("Quick Gain"),
          subtitle=Literal("Pull down page to increment refresh (\{m.refresh_count})"),
          value=Literal("\{gain_pct}%"),
          actions=[
            @ui.ui_button(
              "gain-reset",
              Literal("Reset 50%"),
              @ui.ui_event(SetGain(50.0)),
            ),
            @ui.ui_button(
              "gain-max",
              Literal("Max 100%"),
              @ui.ui_event(SetGain(100.0)),
              role=Primary,
            ),
          ],
        ),
      ],
      header=Some(Literal("Interactive Controls")),
    ),
    @ui.ui_section(
      "live-channels",
      telemetry_rows,
      header=Some(Literal(channels_header)),
    ),
  ]
}

///|
fn charts_sections(m : Model) -> Array[@ui.UiSection] {
  let samples = frame_samples()
  let sel = sample_for(m.selected_day)
  let chart_item = match
    @ui.chart(
      "fps-chart",
      Literal("Frame Rate & Core Time"),
      Literal("Day \{sel.day}: \{sel.fps.to_int()} fps · \{sel.cpu_us} µs"),
      samples,
      x=r => r.day.to_double(),
      series=[
        @ui.Series(r => r.fps, name="FPS", kind=Area, curve=Monotone, markers=true),
        @ui.Series(
          r => r.cpu_us,
          name="Core µs",
          kind=Line,
          curve=Monotone,
          right_axis=true,
          markers=true,
        ),
      ],
      axes=true,
      grid=true,
      legend=Top,
      tooltip=true,
      zoom=true,
      on_select=r => @ui.ui_event(SelectDay(r.day)),
    ) {
    Ok(c) => c
    Err(_) => Divider
  }
  let pill_nodes : Array[@ui.UiNode] = []
  let pills = ["120Hz", "$values", "32ms throttle", "view_slices", "Gradient", "Material"]
  for i, label in pills {
    pill_nodes.push(
      @ui.text("pill-\{i}", Literal(label), size=13, weight=600)
      .padding(x=10, y=6)
      .material(Regular)
      .radius(10)
      .elevation(1),
    )
  }
  [
    @ui.composed_section(
      "charts-main",
      @ui.column(
        [
          @ui.item(chart_item),
          @ui.wrap(pill_nodes, gap=8, run_gap=8),
          @ui.item(
            Button(
              @ui.ui_button(
                "open-summary",
                Literal("Open Live Sheet"),
                @ui.ui_event(OpenSummary),
                role=Primary,
                icon=Some(Info),
              ),
            ),
          ),
        ],
        gap=12,
      ),
      header=Some(Literal("Interactive Chart & Flow Layout")),
    ),
  ]
}

///|
fn motion_sections(m : Model) -> Array[@ui.UiSection] {
  [
    @ui.ui_section(
      "motion-controls",
      [
        Picker(
          id="motion-preset",
          title=Literal("Motion Preset"),
          style=Segmented,
          selected=preset_wire(m.motion_preset),
          options=[
            {
              value: "standard",
              label: Literal("Standard"),
              action: @ui.ui_event(SetMotionPreset(Standard)),
            },
            {
              value: "snappy",
              label: Literal("Snappy"),
              action: @ui.ui_event(SetMotionPreset(Snappy)),
            },
            {
              value: "gentle",
              label: Literal("Gentle"),
              action: @ui.ui_event(SetMotionPreset(Gentle)),
            },
          ],
        ),
        @ui.text_area(
          "notes",
          Literal("Notes"),
          m.notes,
          placeholder=Literal("Write notes"),
          min_lines=3,
          max_lines=6,
        ),
      ],
      header=Some(Literal("Motion & Multiline Editor")),
    ),
  ]
}

///|
fn stage_detail_sections(stage : Int32, m : Model) -> Array[@ui.UiSection] {
  [
    @ui.ui_section(
      "stage-detail",
      [
        @ui.ui_row(
          "stage-info",
          Literal("Channel Stage #\{stage}"),
          subtitle=Literal("Profile: \{m.preset} · Gain \{m.gain.round().to_int()}%"),
          icon=Check,
        ),
        Button(
          @ui.ui_button(
            "pop-stage",
            Literal("Back to Live"),
            @ui.ui_event(Pop),
            role=Primary,
          ),
        ),
      ],
      header=Some(Literal("Stage Detail")),
    ),
  ]
}

///|
fn summary_sheet(m : Model) -> @ui.UiSheet {
  {
    id: "studio-summary",
    title: Literal("Session Summary"),
    sections: [
      @ui.ui_section("summary-body", [
        @ui.ui_row(
          "sum-profile",
          Literal("Profile: \{m.preset}"),
          subtitle=Literal("Gain \{m.gain.round().to_int()}% · \{m.workers} workers"),
          icon=Sparkles,
        ),
        @ui.ui_row(
          "sum-schedule",
          Literal("Date: \{m.schedule}"),
          subtitle=Literal("Motion: \{preset_wire(m.motion_preset)}"),
          icon=Clock,
        ),
      ]),
    ],
  }
}

///|
pub fn layout(m : Model, env : @core.Environment) -> @ui.UiLayout {
  let tab = m.nav.selected()
  let nav = @ui.navigation(
    "tabs",
    Literal("Dengui Studio"),
    [
      @ui.destination("live", Literal("Live 120Hz"), SelectTab(Live), icon=Home),
      @ui.destination("charts", Literal("Charts"), SelectTab(Charts), icon=Sparkles),
      @ui.destination("motion", Literal("Motion"), SelectTab(Motion), icon=Settings),
    ],
    selected=tab_id(tab),
    env~,
  )
  let (page_id, title, sections) : (String, @ui.UiText, Array[@ui.UiSection]) = match
    (tab, m.nav.current().route) {
    (Live, StageDetail(n)) =>
      ("stage-\{n}", Literal("Stage #\{n}"), stage_detail_sections(n, m))
    (Live, _) =>
      ("live", Literal("Studio · \{m.gain.round().to_int()}%"), live_sections(m))
    (Charts, _) => ("charts", Literal("Charts & Flow"), charts_sections(m))
    (Motion, _) => ("motion", Literal("Motion"), motion_sections(m))
  }
  let toast : @ui.UiToast? = match m.toast_msg {
    Some((msg, tone, with_reset)) =>
      Some(
        @ui.ui_toast(
          "toast-\{m.toast_seq}",
          Literal(msg),
          tone~,
          duration_ms=3200,
          action?=if with_reset {
            Some(
              @ui.ui_button(
                "toast-reset",
                Literal("Reset 50%"),
                @ui.ui_event(SetGain(50.0)),
              ),
            )
          } else {
            None
          },
          on_dismiss=@ui.ui_event(DismissToast),
        ),
      )
    None => None
  }
  let search : @ui.UiSearch? = match (tab, m.nav.current().route) {
    (Live, Home) =>
      Some(
        @ui.ui_search(
          "channel-search",
          m.search_query,
          placeholder=Literal("Filter 16 channels (⌘K / Ctrl+K)..."),
          on_submit=@ui.ui_event(SubmitSearch),
        ),
      )
    _ => None
  }
  let focus : @ui.UiFocus? = match (tab, m.nav.current().route, m.focus_target) {
    (Live, Home, Some(id)) if m.focus_seq > 0 =>
      Some(@ui.ui_focus(id, m.focus_seq))
    _ => None
  }
  let shortcuts : Array[@ui.UiShortcut] = [
    @ui.ui_shortcut(
      "shortcut-search",
      "k",
      @ui.ui_event(FocusSearch),
      modifiers=[Primary],
      label=Literal("Focus Search"),
      allow_in_input=true,
    ),
    @ui.ui_shortcut(
      "shortcut-refresh",
      "r",
      @ui.ui_event(Refresh),
      modifiers=[Primary],
      label=Literal("Refresh Telemetry"),
      allow_in_input=true,
    ),
  ]
  let page = @ui.ui_page(
    page_id,
    title,
    [@ui.stack(sections)],
    navigation=nav,
    route=m.nav.projection(),
    allows_exit=true,
    motion_theme=motion_theme_for(m.motion_preset),
    on_refresh=@ui.ui_event(Refresh),
    toast?,
    search?,
    focus?,
    shortcuts~,
  )
  match m.nav.sheet {
    Some(Summary) =>
      page.present_detail(summary_sheet(m), env~, on_dismiss=DismissSummary)
    None => page
  }
}

///|
pub fn runtime() -> @core.Core[Model, Event] {
  @ui.app(
    init=() => @core.pure(initial_model()),
    update=(ev, m) => @core.pure(reduce(ev, m)),
    view=layout,
    on_input=(id, input) => {
      match (id, input) {
        ("gain", Number(v)) => Ok(SetGain(v))
        ("workers", Number(v)) => Ok(SetWorkers(v))
        ("preset", Text(v)) => Ok(SetPresetName(v))
        ("schedule", Date(v)) => Ok(SetSchedule(v))
        ("notes", Text(v)) => Ok(SetNotes(v))
        ("channel-search", Text(v)) => Ok(SetSearch(v))
        _ => Err("unknown control: " + id)
      }
    },
  )
}
