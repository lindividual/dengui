///|
#derive(Eq, Debug, FromJson, ToJson)
pub(all) enum Tab {
  Overview
  Reports
  Settings
}

///|
#derive(Eq, Debug, FromJson, ToJson)
pub(all) enum Page {
  Home
  DayDetail(Int32)
  ReportDetail(Int32)
}

///|
#derive(Eq, Debug, FromJson, ToJson)
pub(all) enum Sheet {
  ExportSummary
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
  selected_day : Int32
  preset : MotionPreset
  allow_exit : Bool
  workspace : String
}

///|
#derive(FromJson, ToJson)
pub(all) enum Event {
  SelectTab(Tab)
  SelectDay(Int32)
  OpenDay(Int32)
  OpenReport(Int32)
  Pop
  OpenExport
  DismissExport
  Restore(Int32, Int32)
  SetPreset(MotionPreset)
  ToggleExit
  RenameWorkspace(String)
}

///|
#derive(ToJson)
priv struct DaySample {
  day : Int32
  visits : Double
  latency : Double
}

///|
fn weekly_samples() -> Array[DaySample] {
  [
    { day: 1, visits: 120.0, latency: 42.0, },
    { day: 2, visits: 168.0, latency: 38.0, },
    { day: 3, visits: 152.0, latency: 45.0, },
    { day: 4, visits: 214.0, latency: 34.0, },
    { day: 5, visits: 248.0, latency: 31.0, },
    { day: 6, visits: 196.0, latency: 36.0, },
    { day: 7, visits: 274.0, latency: 29.0, },
  ]
}

///|
fn sample_for_day(day : Int32) -> DaySample {
  let samples = weekly_samples()
  let idx = (day - 1).clamp(min=0, max=samples.length() - 1)
  samples[idx]
}

///|
fn preset_theme(preset : MotionPreset) -> @motion.MotionTheme {
  match preset {
    Standard => @motion.MotionTheme::default()
    Snappy =>
      @motion.MotionTheme::new(
        route_ms=220,
        tab_ms=160,
        card_ms=260,
        fade_ms=150,
        press_ms=45,
        release_ms=200,
        press_percent=94,
        parallax_percent=20,
        corner=16,
      )
    Gentle =>
      @motion.MotionTheme::new(
        route_ms=460,
        tab_ms=340,
        card_ms=540,
        fade_ms=300,
        press_ms=110,
        release_ms=420,
        press_percent=97,
        parallax_percent=32,
        corner=26,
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
    Overview => "overview"
    Reports => "reports"
    Settings => "settings"
  }
}

///|
fn initial_nav() -> @navigation.Navigation[Tab, Page, Sheet] {
  @navigation.Navigation::new(Overview, Home)
  .add_tab(Reports, Home)
  .add_tab(Settings, Home)
}

///|
fn initial_model() -> Model {
  {
    nav: initial_nav(),
    selected_day: 7,
    preset: Standard,
    allow_exit: true,
    workspace: "Northstar Telemetry",
  }
}

///|
fn reduce(event : Event, m : Model) -> Model {
  match event {
    SelectTab(tab) => { ..m, nav: m.nav.select(tab), }
    SelectDay(day) => { ..m, selected_day: day.clamp(min=1, max=7), }
    OpenDay(day) => {
      let clamped = day.clamp(min=1, max=7)
      {
        ..m,
        selected_day: clamped,
        nav: m.nav.select(Overview).push(DayDetail(clamped)),
      }
    }
    OpenReport(id) =>
      {
        ..m,
        nav: m.nav.select(Reports).push(ReportDetail(id.clamp(min=1, max=3))),
      }
    Pop => { ..m, nav: m.nav.pop(), }
    OpenExport => { ..m, nav: m.nav.present(ExportSummary), }
    DismissExport => { ..m, nav: m.nav.dismiss(), }
    Restore(entry_id, expected) =>
      { ..m, nav: m.nav.pop_to(entry_id, expected~), }
    SetPreset(preset) => { ..m, preset, }
    ToggleExit => { ..m, allow_exit: !m.allow_exit, }
    RenameWorkspace(workspace) => { ..m, workspace, }
  }
}

///|
fn overview_sections(m : Model) -> Array[@ui.UiSection] {
  let samples = weekly_samples()
  let selected = sample_for_day(m.selected_day)
  let chart = match
    @ui.chart(
      "weekly-traffic",
      Literal("Weekly traffic & latency"),
      Literal("Day \{selected.day}: \{selected.visits.to_int()}k visits"),
      samples,
      x=row => row.day.to_double(),
      series=[
        @ui.Series(
          row => row.visits,
          name="Visits (k)",
          kind=Area,
          curve=Monotone,
          markers=true,
        ),
        @ui.Series(
          row => row.latency,
          name="p95 Latency (ms)",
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
      on_select=row => @ui.ui_event(SelectDay(row.day)),
    ) {
    Ok(item) => item
    Err(_) => Divider
  }
  [
    @ui.composed_section(
      "pulse-chart",
      @ui.column(
        [
          @ui.item(chart),
          @ui.metric_strip("day-metrics", [
            {
              label: Literal("Selected day"),
              value: Literal("Day \{selected.day}"),
            },
            {
              label: Literal("Visits"),
              value: Literal("\{selected.visits.to_int()}k"),
            },
            {
              label: Literal("p95 Latency"),
              value: Literal("\{selected.latency.to_int()} ms"),
            },
          ]),
        ],
        gap=12,
      ),
      header=Some(Literal(m.workspace)),
    ),
    @ui.ui_section("pulse-actions", [
      @ui.ui_row(
        "open-day",
        Literal("Inspect Day \{selected.day} breakdown"),
        action=@ui.ui_event(OpenDay(selected.day)),
        subtitle=Literal("Push detail onto Overview stack"),
        icon=@ui.svg_icon("M3 13h4l3-7 4 14 3-7h4"),
        accessory=Chevron,
      ),
    ]),
  ]
}

///|
fn day_detail_sections(day : Int32) -> Array[@ui.UiSection] {
  let sample = sample_for_day(day)
  [
    @ui.composed_section(
      "day-detail",
      @ui.column(
        [
          @ui.metric_strip("detail-metrics", [
            {
              label: Literal("Visits"),
              value: Literal("\{sample.visits.to_int()}k"),
            },
            {
              label: Literal("p95 Latency"),
              value: Literal("\{sample.latency.to_int()} ms"),
            },
          ]),
          @ui.item(
            Button(
              @ui.ui_button(
                "export",
                Literal("Export snapshot"),
                @ui.ui_event(OpenExport),
                role=Primary,
                icon=Some(Check),
              ),
            ),
          ),
          @ui.item(
            Button(
              @ui.ui_button(
                "back",
                Literal("Back to overview"),
                @ui.ui_event(Pop),
                role=Secondary,
              ),
            ),
          ),
        ],
        gap=12,
      ),
      header=Some(Literal("Day \{sample.day} Telemetry")),
    ),
  ]
}

///|
fn report_title(id : Int32) -> String {
  match id {
    1 => "Mobile Crash-Free Sessions"
    2 => "Edge Cache Hit Ratio"
    _ => "Checkout Latency Percentile"
  }
}

///|
fn reports_root_sections() -> Array[@ui.UiSection] {
  [
    @ui.ui_section(
      "reports-list",
      [
        @ui.ui_row(
          "report-1",
          Literal(report_title(1)),
          action=@ui.ui_event(OpenReport(1)),
          subtitle=Literal("99.94% across iOS, Android and Web"),
          icon=Shield,
          accessory=Chevron,
        ),
        @ui.ui_row(
          "report-2",
          Literal(report_title(2)),
          action=@ui.ui_event(OpenReport(2)),
          subtitle=Literal("94.2% regional edge hit rate"),
          icon=Globe,
          accessory=Chevron,
        ),
        @ui.ui_row(
          "report-3",
          Literal(report_title(3)),
          action=@ui.ui_event(OpenReport(3)),
          subtitle=Literal("31 ms p95 checkout confirm"),
          icon=Clock,
          accessory=Chevron,
        ),
      ],
      header=Some(Literal("Operational Reports")),
    ),
  ]
}

///|
fn report_detail_sections(id : Int32) -> Array[@ui.UiSection] {
  [
    @ui.ui_section(
      "report-detail",
      [
        @ui.ui_row(
          "report-summary",
          Literal(report_title(id)),
          subtitle=Literal("Report #\{id} verified across all host targets"),
          icon=Info,
        ),
        Button(
          @ui.ui_button(
            "back",
            Literal("Back to reports"),
            @ui.ui_event(Pop),
            role=Primary,
          ),
        ),
      ],
      header=Some(Literal("Report Detail")),
    ),
  ]
}

///|
fn settings_sections(m : Model) -> Array[@ui.UiSection] {
  [
    @ui.ui_section(
      "motion-settings",
      [
        Picker(
          id="preset",
          title=Literal("Motion theme"),
          style=Segmented,
          selected=preset_wire(m.preset),
          options=[
            {
              value: "standard",
              label: Literal("Standard"),
              action: @ui.ui_event(SetPreset(Standard)),
            },
            {
              value: "snappy",
              label: Literal("Snappy"),
              action: @ui.ui_event(SetPreset(Snappy)),
            },
            {
              value: "gentle",
              label: Literal("Gentle"),
              action: @ui.ui_event(SetPreset(Gentle)),
            },
          ],
        ),
        Toggle(
          id="allow-exit",
          title=Literal("Route exit transitions"),
          subtitle=Some(Literal("Broadcast allows_exit on navigation changes")),
          checked=m.allow_exit,
          action=@ui.ui_event(ToggleExit),
        ),
        TextField(
          id="workspace",
          title=Literal("Workspace label"),
          value=m.workspace,
          placeholder=Some(Literal("Team workspace")),
          disabled=false,
        ),
      ],
      header=Some(Literal("Presentation & Motion")),
    ),
  ]
}

///|
fn export_sheet(m : Model) -> @ui.UiSheet {
  let sample = sample_for_day(m.selected_day)
  let exit_state = if m.allow_exit { "Enabled" } else { "Disabled" }
  {
    id: "export-summary",
    title: Literal("Export Summary"),
    sections: [
      @ui.ui_section("export-body", [
        @ui.ui_row(
          "export-info",
          Literal("\{m.workspace} · Day \{sample.day}"),
          subtitle=Literal(
            "\{sample.visits.to_int()}k visits · \{sample.latency.to_int()} ms p95",
          ),
          icon=Check,
        ),
        @ui.ui_row(
          "export-meta",
          Literal("Motion preset: \{preset_wire(m.preset)}"),
          subtitle=Literal("Route exit transitions: \{exit_state}"),
          icon=Info,
        ),
      ]),
    ],
  }
}

///|
/// Render the responsive semantic layout with unified navigation route and motion tokens.
pub fn layout(m : Model, env : @core.Environment) -> @ui.UiLayout {
  let selected_tab = m.nav.selected()
  let active_tab_id = tab_id(selected_tab)
  let nav = @ui.navigation(
    "tabs",
    Literal("Pulse"),
    [
      @ui.destination(
        "overview",
        Literal("Overview"),
        SelectTab(Overview),
        icon=Home,
      ),
      @ui.destination(
        "reports",
        Literal("Reports"),
        SelectTab(Reports),
        icon=Buildings,
      ),
      @ui.destination(
        "settings",
        Literal("Settings"),
        SelectTab(Settings),
        icon=Settings,
      ),
    ],
    selected=active_tab_id,
    env~,
  )
  let (page_id, page_title, sections) : (
    String,
    @ui.UiText,
    Array[@ui.UiSection],
  ) = match (selected_tab, m.nav.current().route) {
    (Overview, DayDetail(day)) =>
      ("day-\{day}", Literal("Day \{day}"), day_detail_sections(day))
    (Overview, _) => ("overview", Literal("Overview"), overview_sections(m))
    (Reports, ReportDetail(id)) =>
      ("report-\{id}", Literal(report_title(id)), report_detail_sections(id))
    (Reports, _) => ("reports", Literal("Reports"), reports_root_sections())
    (Settings, _) => ("settings", Literal("Settings"), settings_sections(m))
  }
  let page = @ui.ui_page(
    page_id,
    page_title,
    [@ui.stack(sections)],
    navigation=nav,
    route=m.nav.projection(),
    allows_exit=m.allow_exit,
    motion_theme=preset_theme(m.preset),
  )
  match m.nav.sheet {
    Some(ExportSummary) =>
      page.present_detail(export_sheet(m), env~, on_dismiss=DismissExport)
    None => page
  }
}

///|
/// Build the shared Pulse runtime for native, Web, and headless driver hosts.
pub fn runtime() -> @core.Core[Model, Event] {
  @ui.app(
    init=() => @core.pure(initial_model()),
    update=(ev, m) => @core.pure(reduce(ev, m)),
    view=layout,
    on_input=(id, input) => {
      match (id, input) {
        ("workspace", Text(value)) => Ok(RenameWorkspace(value))
        _ => Err("unknown field: " + id)
      }
    },
  )
}
