# A controlled search field

The application owns the text. SwiftUI, Compose and the browser own editing,
focus and selection. Publish each edit in the next slice, even if a search
request is debounced. Use plain text only. Field values can appear in slices,
events, debug traces and individual control queries.

The same decoder handles edits and typed button actions. Give fields distinct
IDs across the form and its sheets. Reject unknown IDs and check permissions
in the reducer before applying an edit.

```mbt check
///|
#derive(FromJson, ToJson)
priv enum SearchEvent {
  Query(String)
  ClearQuery
}

///|
fn search_page(query : String) -> @ui.UiLayout {
  let field = @ui.text_field(
    "query",
    Literal("Search"),
    query,
    placeholder=Literal("Part name"),
  )
  let clear = @ui.ui_button(
    "clear",
    Literal("Clear"),
    @ui.ui_event(SearchEvent::ClearQuery),
    disabled=query == "",
  )
  @ui.ui_page("parts", Literal("Parts"), [
    @ui.stack([@ui.ui_section("search", [field, Button(clear)])]),
  ])
}

///|
fn search_core() -> @core.Core[String, SearchEvent] {
  @ui.app(
    key="form",
    init=() => @core.pure(""),
    update=(event, _) => {
      match event {
        Query(value) => @core.pure(value)
        ClearQuery => @core.pure("")
      }
    },
    view=(query, _) => search_page(query),
    on_input=(id, input) => {
      match (id, input) {
        ("query", Text(value)) => Ok(Query(value))
        _ => Err("unknown search field")
      }
    },
  )
}
```

## Keep a draft across destinations

Give each destination a stable ID. The model holds the selection and
draft, so resizing can move the same navigation between a bottom bar
and a leading rail. The multiline editor uses a separate callback. A
single-line form never has to accept pasted newlines.

```mbt check
///|
#derive(FromJson, ToJson)
priv enum JournalEvent {
  Open(String)
  Write(String)
}

///|
fn journal_page(
  model : (String, String),
  env : @core.Environment,
) -> @ui.UiLayout {
  let (route, draft) = model
  let routes = @ui.navigation(
    "routes",
    Literal("Journal"),
    [
      @ui.destination(
        "notes",
        Literal("Notes"),
        JournalEvent::Open("notes"),
        icon=Bookmark,
      ),
      @ui.destination(
        "home",
        Literal("Home"),
        JournalEvent::Open("home"),
        icon=Home,
      ),
    ],
    selected=route,
    env~,
  )
  let item = if route == "notes" {
    @ui.text_area("draft", Literal("Thoughts"), draft, min_lines=2, max_lines=5)
  } else {
    @ui.ui_row("intro", Literal("Open Notes to write"))
  }
  @ui.ui_page(
    route,
    Literal("Journal"),
    [
      @ui.stack(
        [@ui.ui_section("body", [item])],
        motion=@ui.motion(160, [Fade]),
      ),
    ],
    navigation=routes,
  )
}

///|
test "text survives reflow and a round trip" {
  let app : @core.Core[(String, String), JournalEvent] = @ui.app(
    init=() => @core.pure(("notes", "")),
    update=(event, model) => {
      match event {
        Open("notes" | "home" as route) => @core.pure((route, model.1))
        Write(text) if model.0 == "notes" => @core.pure((model.0, text))
        _ => @core.pure(model)
      }
    },
    view=journal_page,
    on_input=(id, input) => {
      match (id, input) {
        ("draft", Text(text)) => Ok(Write(text))
        _ => Err("unknown field")
      }
    },
  )
  ignore(app.snapshot())
  let payload : Json = {
    "$dengui_input": {
      "id": "draft",
      "kind": "text_area",
      "value": "Day 1\r\nDay 2",
    },
  }
  assert_true(app.dispatch_json(payload.stringify()) is Ok(_))
  ignore(app.dispatch(Open("home")))
  ignore(app.dispatch(Open("notes")))
  assert_eq(app.model().1, "Day 1\nDay 2")
  let wide = { ..@core.Environment::default(), viewport_width: 1024.0, }
  for (env, rail) in [(wide, 208), ({ ..wide, font_scale: 1.5, }, 0)] {
    guard journal_page(app.model(), env).measure(env) is Ok(plan) else {
      fail("invalid navigation")
    }
    assert_eq(plan.rail_width, rail)
  }
}
```

The [complete client](./driver/fixtures/navigation/navigation.mbt) adds
saved items, a detail pane and a single-line name field to this pattern.

## Save a draft across restarts

`stored_app` passes your usual model and events to the reducer. Its view
also receives the storage status. The same form callbacks and native input
controls work on Web, Apple and Android.

```mbt check
///|
fn draft_app() -> @core.Core[
  @core.Stored[String, String],
  @core.StoredEvent[String],
] {
  @ui.stored_app(
    @core.local_state("notes.v1"),
    init=() => @core.pure(""),
    update=(text, _) => @core.pure(text),
    on_input=(_, input) => {
      match input {
        Text(text) => Ok(text)
        _ => Err("expected text")
      }
    },
    view=(text, status, _) => {
      let title = match status {
        Restoring => "Loading…"
        Saving => "Saving…"
        Ready => "Notes"
        _ => "Changes are only on this screen"
      }
      let editor = @ui.text_area("body", Literal("Draft"), text)
      @ui.ui_page("notes", Literal(title), [
        @ui.stack([@ui.ui_section("edit", [editor])]),
      ])
    },
  )
}

///|
test "an edit can arrive before the first read" {
  let app = draft_app()
  let get = app.snapshot().effects[0]
  ignore(app.dispatch(@core.StoredEvent::send("hello")))
  let next = app
    .resolve_checked(get.id, kind=get.kind, { "ok": true, "found": false })
    .unwrap()
  assert_eq(next.effects[0].kind, "storage.set")
  assert_eq(app.model().model, "hello")
}
```

Keep transient UI state out of storage with a
[projection](../core/README.mbt.md#store-part-of-a-model). A larger app
can also use `stored_app_with_selector` to choose page dependencies
independently of the saved values. For example, select `(m.title, env.locale)`
to skip a page rebuild when a write finishes. Extra slices and row sources
keep using the original model. Use the [editor fixture](./driver/fixtures/storage/storage.mbt)
for recovery actions and the [headless test](./driver/fixtures/storage/storage.steps.json)
for a cold restart.

## Choose what refreshes the page

`@ui.app` reuses the page for an equal model and environment. For independent
background updates, use `@ui.app_with_selector`. Only the selected input
requires `Eq`. The view sees exactly that input. Keep it immutable and include
every dependency, such as the current locale when you format text yourself.
The reducer, subscriptions and indexed sources can still use the full model.

```mbt check
///|
test "background updates keep a page while a size class change refreshes it" {
  let runtime : @core.Core[(String, Int32), Int32] = @ui.app_with_selector(
    init=() => @core.pure(("Inbox", 0)),
    update=(tick, m) => @core.pure((m.0, tick)),
    select=(m, env) => (m.0, env.is_compact()),
    view=input => {
      @ui.ui_page(
        "inbox",
        Literal(input.0),
        [],
        title_mode=if input.1 { Inline } else { Large },
      )
    },
  )
  ignore(runtime.snapshot())
  ignore(runtime.set_env_json("{\"viewport_width\":1024}"))
  assert_false(runtime.dispatch(10).changed)
  assert_eq(runtime.model().1, 10)
  assert_eq(runtime.set_env_json("{\"viewport_width\":360}").changed_slices, [
    "main",
  ])
}
```

For a layout that reads safe insets and font scale, include those values
or select the entire environment. For a long list, let a
[row source](./rows/rows.mbt) track its own data.

## Measure a grid

Use `style.columns` to choose content based on the number of tracks that
fit. Use `page.measure` for the actual groups of a page, including the
section count and the active split. Both use the environment's safe width
and text scale.

```mbt check
///|
test {
  let env = {
    ..@core.Environment::default(),
    viewport_width: 852.0,
    safe_area_leading: 52.0,
    safe_area_trailing: 28.0,
  }
  let style = @ui.UiStyle::default()
  assert_eq(style.columns(env), 2)
  let page = @ui.ui_page(
    "journal",
    Literal("Journal"),
    [@ui.grid([@ui.ui_section("summary", []), @ui.ui_section("options", [])])],
    style~,
  )
  guard page.measure(env) is Ok(plan) else { fail("invalid page") }
  assert_true(
    plan.section("options")
    is Some({ row: 0, column: 1, width: 360.0, leading: 396.0, .. }),
  )
  let larger = { ..env, font_scale: 1.5, reduce_motion: true, }
  guard page.measure(larger) is Ok(stacked) else { fail("invalid page") }
  assert_eq(stacked.groups[0].motion.ms, 0)
  assert_true(stacked.section("options") is Some({ row: 1, column: 0, .. }))
}
```

`leading` starts at the safe edge. The second column begins 448 units
from the window edge in this example. Section positions use zero-based
indices. The host measures row heights. Recreate a `present_detail` page
with the new environment before measuring a resize.

## Show progress from a model

Use [`@ui.progress`](./progress.mbt) for work with a known count or
an unknown duration. A value of `Some(0)` starts an empty bar. `None`
keeps the status visible while the total is unknown.

```mbt check
///|
test "reported progress uses the model count" {
  let done = Some(3)
  let item = @ui.progress(
    "read",
    Literal("Pages read"),
    completed?=done,
    total=8,
  )
  assert_true(
    item.to_json_value()
    is { "completed": 3, "total": 8, "label": { "text": "37%", .. }, .. },
  )
}
```

See the [four-platform example](./driver/fixtures/progress/progress.mbt)
for changing counts and the group motion setting.

## Draw a series or a custom path

Pass a title and a short description that explain the graphic without
requiring the viewer to distinguish colors. Both accept translation keys.
Use the same range on successive charts to keep their scales comparable.

```mbt check
///|
test "draw a series and a path" {
  let ink = @ui.paint(0x126451, dark=0x91e5cd)
  let item = @ui.chart(
    "net",
    Literal("Daily net growth"),
    Literal("Up by 5 today"),
    [4, -2, 5],
    kind=Bars,
    range=(-8, 8),
    color=ink,
  ).unwrap()
  let path = @ui.graphic(
    "slope",
    Literal("Path"),
    Literal("The trail climbs to the right"),
    [@ui.stroke([(0, 800), (1000, 200)], ink), @ui.dot(1000, 200, ink)],
    height=80,
  ).unwrap()
  let session = @ui.UiSession::new()
  let page = @ui.ui_screen("report", Literal("Report"), [
    @ui.ui_section("plots", [item, path]),
  ])
  assert_eq(session.present(page), Ok(()))
  assert_true(
    session.command({ "cmd": "content" })
    is {
      "items": [
        { "item": { "id": "net", "values": [4, -2, 5], .. }, .. },
        { "item": { "id": "slope", "shape_count": 2, .. }, .. },
      ],
      ..
    },
  )
}
```

The [four-platform fixture](./driver/fixtures/graphics/graphics.mbt)
shows two charts sharing a responsive grid and one period switch.

## Compare series on a shared time axis

Pass one record per observation. Use a numeric time coordinate to preserve
uneven intervals. The chart builds the selection actions while constructing
the view. Give each event a stable identifier from the record.

```mbt check
///|
#derive(ToJson)
priv struct SalesDay {
  day : Double
  income : Double
  expense : Double
}

///|
test "compare sales and expenses" {
  let rows : Array[SalesDay] = [
    { day: 1, income: 120.5, expense: 80.2, },
    { day: 3, income: 180.3, expense: 95.6, },
    { day: 10, income: 210.8, expense: 110.4, },
  ]
  let result = @ui.chart(
    "sales",
    Literal("Daily sales"),
    Literal("Income exceeded expenses on all three days"),
    rows,
    x=row => row.day,
    series=[
      @ui.Series(row => row.income, name="Income", curve=Monotone),
      @ui.Series(row => row.expense, name="Expense", dashed=true),
    ],
    zoom=true,
    layers=[Grid, Data(0), Rule(150, @ui.paint(0xa04428)), AllSeries, Axes],
    legend=Bottom,
    tooltip=true,
    x_format=day => "Jan " + day.to_int().to_string(),
    on_select=row => @ui.ui_event(row.day),
    height=220,
  )
  assert_true(result is Ok(_))
}
```

## Exercise the form without a display

For a short headless test, use [`@driver.run`](./driver/README.mbt.md).
When integrating a custom host directly with `UiSession`,
dispatch each successful command's event once and present the resulting
slice. Read the current revision before the next mutation. The following
test also checks atomic batch rejection and trace replay.

```mbt check
///|
test "search and clear through the same reducer" {
  let core = search_core()
  let session = @ui.UiSession::new()
  assert_eq(session.present_json(core.snapshot().slices["form"]), Ok(()))
  let before = core.rev()
  let rejected : Json = [
    { "$dengui_input": { "id": "query", "kind": "text", "value": "partial" } },
    { "$dengui_input": { "id": "missing", "kind": "text", "value": "" } },
  ]
  assert_true(core.dispatch_json(rejected.stringify()) is Err(_))
  assert_eq(core.rev(), before)
  assert_eq(core.model(), "")
  ignore(core.debug_command("{\"cmd\":\"trace_start\"}"))
  for
    (cmd, id, expected) in [
      ("edit", "query", "月光🌙"),
      ("activate", "clear", ""),
    ] {
    guard session.command({ "cmd": "state" }) is { "rev": rev, .. } else {
      fail("missing revision")
    }
    let request : Map[String, Json] = {
      "cmd": Json(cmd),
      "id": Json(id),
      "rev": rev,
    }
    if cmd == "edit" {
      request["value"] = Json(expected)
    }
    guard session.command(Json::object(request)) is { "event_json": event, .. } else {
      fail("missing event")
    }
    guard core.dispatch_json(event.stringify()) is Ok(step) else {
      fail("bad event")
    }
    assert_eq(session.present_json(step.slices["form"]), Ok(()))
    guard session.command({ "cmd": "control", "id": "query" })
      is { "value": value, .. } else {
      fail("missing field")
    }
    assert_eq(value, Json(expected))
    assert_eq(core.model(), expected)
  }
  ignore(core.debug_command("{\"cmd\":\"trace_stop\"}"))
  let result = @json.parse(core.debug_command("{\"cmd\":\"trace_replay\"}"))
  assert_true(result is { "verified": true, "replayed": 2, .. })
}
```

Run `moon test ui --target native --deny-warn`. The [semantic UI guide](../docs/semantic-ui.md)
covers host integration, responsive layouts and the session protocol.
