///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum Pages {
  Five
  Ten
  Twenty
  Thirty
  Fifty
}

///|
fn Pages::count(self : Pages) -> Int32 {
  match self {
    Five => 5
    Ten => 10
    Twenty => 20
    Thirty => 30
    Fifty => 50
  }
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum Event {
  Log
  LoadExample
  Bookmark(Int32)
  Undo
  Reset
  ToggleProgress
  SetGoal(Pages)
  SetIncrement(Pages)
}

///|
#derive(Eq)
pub struct Model {
  history : @vector.Vector[Int32]
  entries : Int32
  total : Int32
  goal : Pages
  increment : Pages
  progress : Bool
  bookmark : Int32?
}

///|
fn initial() -> Model {
  {
    history: @vector.empty(),
    entries: 0,
    total: 0,
    goal: Thirty,
    increment: Ten,
    progress: true,
    bookmark: None,
  }
}

///|
fn reduce(event : Event, m : Model) -> Model {
  match event {
    LoadExample if m.entries == 0 => {
      let history = @vector.makei(3000, i => (i % 3 + 1) * 5)
      {
        ..m,
        history,
        entries: history.length(),
        total: history.fold(init=0, (a, b) => a + b),
      }
    }
    LoadExample => m
    Bookmark(n) if n > 0 && n <= m.entries =>
      { ..m, bookmark: if m.bookmark == Some(n) { None } else { Some(n) }, }
    Bookmark(_) => m
    Log => {
      let pages = m.increment.count()
      {
        ..m,
        history: m.history.push(pages),
        entries: m.entries + 1,
        total: m.total + pages,
      }
    }
    Undo => {
      guard m.history.peek() is Some(pages) && m.history.pop() is Some(tail) else {
        return m
      }
      {
        ..m,
        history: tail,
        entries: m.entries - 1,
        total: m.total - pages,
        bookmark: if m.bookmark == Some(m.entries) {
          None
        } else {
          m.bookmark
        },
      }
    }
    Reset =>
      { ..m, history: @vector.empty(), entries: 0, total: 0, bookmark: None, }
    ToggleProgress => { ..m, progress: !m.progress, }
    SetGoal(goal) => { ..m, goal, }
    SetIncrement(increment) => { ..m, increment, }
  }
}

///|
fn dispatch(event : Event) -> @ui.UiAction {
  @ui.ui_event(event)
}

///|
fn pages_option(pages : Pages, event : Event) -> @ui.UiOption {
  let value = pages.count().to_string()
  { value, label: Literal(value + " pages"), action: dispatch(event), }
}

///|
fn entry(history : @vector.Vector[Int32], i : Int32) -> @ui.UiItem {
  let n = history.length() - i
  let pages = history[n - 1]
  Row(
    id="entry-\{n}",
    title=Literal("Entry \{n}"),
    subtitle=None,
    value=Some(Literal("+\{pages} pages")),
    icon=Some(Check),
    avatar_seed=None,
    tone=Default,
  )
}

///|
fn bookmark_row(
  history : @vector.Vector[Int32],
  bookmark : Int32?,
  i : Int32,
) -> @ui.UiItem {
  let n = history.length() - i
  let marked = bookmark == Some(n)
  ActionRow(
    id="entry-\{n}",
    title=Literal("Entry \{n}"),
    subtitle=None,
    value=Some(Literal("+\{history[n-1]} pages")),
    icon=Some(if marked { Sparkles } else { Clock }),
    avatar_seed=None,
    tone=if marked { Accent } else { Default },
    accessory=if marked { Checkmark } else { Empty },
    disabled=false,
    action=dispatch(Bookmark(n)),
  )
}

///|
fn history_sheet(m : Model, paged : Bool) -> @ui.UiSheet {
  let rows : Array[@ui.UiItem] = []
  let count = m.entries
  if count == 0 {
    rows.push(
      EmptyState(
        id="empty",
        title=Literal("No entries yet"),
        body=Literal("Log your first pages to begin."),
        icon=Some(Chat),
        action=Some(
          @ui.ui_button(
            "first",
            Literal("Log \{m.increment.count()} pages"),
            @ui.ui_event(Event::Log, dismiss_sheet=true),
            role=Primary,
          ),
        ),
      ),
    )
    rows.push(
      Button(
        @ui.ui_button(
          "example",
          Literal("Try 3,000 sample entries"),
          dispatch(LoadExample),
        ),
      ),
    )
  } else {
    if !paged {
      for i in 0..<count.min(20) {
        rows.push(entry(m.history, i))
      }
      rows.push(Divider)
    }
    rows.push(
      Button(@ui.ui_button("undo", Literal("Undo last entry"), dispatch(Undo))),
    )
    rows.push(
      Button(
        @ui.ui_button(
          "reset",
          Literal("Clear history"),
          @ui.ui_event(Event::Reset, dismiss_sheet=true, confirm={
            title: Literal("Clear all entries?"),
            body: Some(
              Literal(
                "This removes \{m.total} logged pages. Your goal stays the same.",
              ),
            ),
            confirm_label: Literal("Clear history"),
            cancel_label: Some(Literal("Keep entries")),
            destructive: true,
          }),
          role=Destructive,
        ),
      ),
    )
  }
  {
    id: "history",
    title: Literal("Reading history"),
    sections: [
      @ui.ui_section(
        "entries",
        rows,
        header=if paged && count > 0 {
          Some(
            Literal(
              match m.bookmark {
                Some(n) => "Entry \{n} bookmarked · Tap again to remove"
                None if count == 1 => "1 entry · Tap a row to bookmark"
                None => "\{count} entries · Tap a row to bookmark"
              },
            ),
          )
        } else if count > 20 {
          Some(Literal("Most recent 20 entries"))
        } else {
          None
        },
      ),
    ],
  }
}

///|
/// A shared responsive page. Use `layout(core.model()).to_json_value()` on the wire.
pub fn layout(m : Model, paged~ : Bool = false) -> @ui.UiLayout {
  let goal = m.goal.count()
  let count = m.entries
  let primary = @ui.ui_button(
    "log",
    Literal("Log \{m.increment.count()} pages"),
    dispatch(Log),
    role=Primary,
  )
  let lead : Array[@ui.UiItem] = [
    Hero({
      id: "reading",
      title: Literal("\{m.total} pages"),
      subtitle: Some(
        if m.total >= goal {
          Literal("Goal reached")
        } else {
          Literal("\{goal - m.total} pages to your goal")
        },
      ),
      mono_detail: None,
      avatar_seed: None,
      icon: Some(Sparkles),
      primary_action: Some(primary),
      secondary_action: Some(
        @ui.ui_button(
          "show_history",
          Literal("History"),
          @ui.ui_open_sheet("history"),
        ),
      ),
    }),
  ]
  if m.progress {
    lead.push(
      MetricStrip(id="stats", items=[
        { label: Literal("Goal"), value: Literal("\{goal} pages"), },
        { label: Literal("Entries"), value: Literal("\{count}"), },
        {
          label: Literal("Progress"),
          value: Literal("\{m.total.to_int64() * 100L / goal.to_int64()}%"),
        },
      ]),
    )
  }
  if m.history.peek() is Some(pages) {
    lead.push(
      Banner({
        id: "last",
        text: Literal("Added \{pages} pages"),
        tone: Positive,
        icon: Some(Check),
        retry_label: Some(Literal("Undo")),
        retry_action: Some(dispatch(Undo)),
      }),
    )
  }
  let groups = [
    @ui.grid(
      [
        @ui.ui_section("summary", lead),
        @ui.ui_section(
          "settings",
          [
            Picker(
              id="goal",
              title=Literal("Page goal"),
              style=Segmented,
              selected=goal.to_string(),
              options=[
                pages_option(Twenty, SetGoal(Twenty)),
                pages_option(Thirty, SetGoal(Thirty)),
                pages_option(Fifty, SetGoal(Fifty)),
              ],
            ),
            Picker(
              id="increment",
              title=Literal("Pages per entry"),
              style=Menu,
              selected=m.increment.count().to_string(),
              options=[
                pages_option(Five, SetIncrement(Five)),
                pages_option(Ten, SetIncrement(Ten)),
                pages_option(Twenty, SetIncrement(Twenty)),
              ],
            ),
            Toggle(
              id="progress",
              title=Literal("Show statistics"),
              subtitle=None,
              checked=m.progress,
              action=dispatch(ToggleProgress),
            ),
            ActionRow(
              id="entries",
              title=Literal("Reading history"),
              subtitle=None,
              icon=Some(Clock),
              avatar_seed=None,
              value=None,
              tone=Default,
              accessory=Badge(Literal(count.to_string())),
              disabled=false,
              action=@ui.ui_open_sheet("history"),
            ),
          ],
          header=Some(Literal("Preferences")),
          footer=Some(
            Literal("Entries last until you close or reload this demo."),
          ),
        ),
      ],
      columns=2,
      motion=@ui.motion(220, [Fade, Rise(6)]),
    ),
  ]
  // Even a short list belongs to the sheet. The root only needs the latest
  // three entries. Never ship a second copy of them while history is closed.
  let lazy_history = paged && count > 0
  let history = history_sheet(m, paged)
  if count > 0 {
    let recent = Array::makei(count.min(3), i => entry(m.history, i))
    groups.push(
      @ui.stack(
        [
          @ui.ui_section(
            "recent",
            recent,
            header=Some(Literal("Recent entries")),
          ),
        ],
        motion=@ui.motion(180, [Fade, Scale(97)], curve=EaseInOut),
      ),
    )
  }
  @ui.ui_page(
    "journal",
    Literal("Reading journal"),
    groups,
    style~,
    sheets=[history],
    sheet_rows=if lazy_history { { "history": "entries" } } else { {} },
  )
}

///|
/// Access the semantic controls alone, for example `screen(core.model())`.
pub fn screen(m : Model) -> @ui.UiScreen {
  layout(m).screen
}

///|
/// Shared palette and typography for `@reading.layout(model)`.
pub let style : @ui.UiStyle = {
  ..@ui.UiStyle::default(),
  serif: true,
  rings: true,
  motion_ms: 220,
}

///|
/// Build the shared app with `@core.Core::new(@reading.spec())`.
pub fn spec() -> @core.AppSpec[Model, Event] {
  {
    ..journal_spec(),
    view_slices: fn(m, _) { { "journal": layout(m).to_json_value() } },
  }
}

///|
/// Build the full journal, including history pages for native and Web hosts.
/// Call `@reading.runtime().snapshot()` to get the initial step.
pub fn runtime() -> @core.Core[Model, Event] {
  @core.Core::with_slices(journal_spec(), {
    "journal": @core.Slice::select_with_wire(
      fn(m, _) { m },
      fn(m) { layout(m, paged=true).to_json_value() },
      fn(m) { layout(m, paged=true).to_json_string() },
    ),
    "entries": @rows.source(
      fn(m, _) { (m.history, m.bookmark) },
      count=fn(key) { key.0.length() },
      item=fn(key, i) { bookmark_row(key.0, key.1, i) },
    ),
  })
}

///|
fn journal_spec() -> @core.AppSpec[Model, Event] {
  @core.AppSpec::new(
    init=fn() { @core.pure(initial()) },
    update=fn(event, m) { @core.pure(reduce(event, m)) },
    view_model=fn(m, _) {
      Json::object({
        "pages": Json(m.total),
        "entries": Json(m.entries),
        "bookmark": match m.bookmark {
          Some(n) => Json(n)
          None => Json::null()
        },
      })
    },
    decode_event=fn(value) {
      let event : Event = match @ui.decode_event(value) {
        Ok(event) => event
        Err(msg) => return Err(msg)
      }
      match event {
        SetGoal(Five | Ten) | SetIncrement(Thirty | Fifty) =>
          Err("unsupported page count")
        _ => Ok(event)
      }
    },
  )
}
