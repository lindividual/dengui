///|
test "journal wire fixture consumed by both native host suites" (t : @test.Test) {
  let core = @core.Core::new(@reading.spec())
  let step = core.dispatch(Log)
  t.writeln(step.slices["journal"].stringify(indent=2))
  t.snapshot(filename="journal.json")
}

///|
test "shared history page for native lazy row caches" (t : @test.Test) {
  let c = @reading.runtime()
  ignore(c.snapshot())
  let step = c.dispatch(LoadExample)
  guard c.read_rows("entries", generation=2, limit=16) is Ok(page) else {
    fail("missing initial history page")
  }
  let fixture = Json::object({
    "screen": step.slices["journal"],
    "source": step.slices["entries"],
    "page": page.to_json_value(),
  })
  t.writeln(fixture.stringify(indent=2))
  t.snapshot(filename="history.json")
}

///|
test "history uses a stable descriptor for every nonempty list" {
  let c = @reading.runtime()
  ignore(c.snapshot())
  let step = c.dispatch(LoadExample)
  assert_eq(c.model().total, 30000)
  assert_true(step.to_json_string().length() < 16000)
  let session = @ui.UiSession::new()
  assert_eq(session.present_json(step.slices["journal"]), Ok(()))
  let open = Json::object({ "cmd": "activate", "id": "entries", "rev": 1 })
  assert_true(session.command(open) is { "row_source": "entries", .. })
  let invalid = @reading.layout(c.model(), paged=true).to_json_value()
  if invalid is Object(obj) {
    obj["sheet_rows"] = Json::object({ "missing": "entries" })
  }
  assert_true(session.present_json(invalid) is Err(_))
  assert_true(session.inspect_ui() is { "row_source": "entries", .. })
  let unchanged = c.dispatch(SetGoal(Fifty))
  assert_false(unchanged.slices.contains("entries"))
  guard c.read_rows("entries", offset=2999, generation=2) is Ok(last) else {
    fail("stale source after changing goal")
  }
  assert_true(
    last.items is [{ "id": "entry-1", "value": { "text": "+5 pages", .. }, .. }],
  )
  ignore(c.dispatch(Undo))
  assert_true(c.read_rows("entries", generation=2) is Err(_))
  let single = c.dispatch_batch([Reset, Log])
  assert_true(
    single.slices["journal"]
    is { "sheet_rows": { "history": "entries", .. }, .. },
  )
  assert_true(
    c.read_rows("entries")
    is Ok({ total: 1, items: [{ "id": "entry-1", .. }], .. }),
  )
  let batch = c.dispatch_batch(Array::make(20, @reading.Event::Log))
  assert_true(
    batch.slices["journal"]
    is { "sheet_rows": { "history": "entries", .. }, .. },
  )
  let smaller = c.dispatch(Undo)
  assert_true(
    smaller.slices["journal"]
    is { "sheet_rows": { "history": "entries", .. }, .. },
  )
  let empty = c.dispatch(Reset)
  assert_true(
    empty.slices["journal"] is Object(obj) && !obj.contains("sheet_rows"),
  )
  assert_true(c.read_rows("entries") is Ok({ total: 0, items: [], .. }))
}

///|
test "live updates keep only the three latest rows on the wire and reuse unchanged slices" {
  let c = @reading.runtime()
  ignore(c.snapshot())
  assert_false(c.dispatch(Undo).changed)
  let stats = @json.parse(c.debug_command("{\"cmd\":\"stats\"}"))
  assert_true(stats is { "slice_hits": 2, "slice_misses": 2, .. })
  for n in 1..<=40 {
    let step = c.dispatch(Log)
    let wire = step.to_json_string()
    assert_true(wire.length() < 15000)
    assert_false(wire.contains("$dengui_row"))
    let screen = @reading.layout(c.model(), paged=true).screen
    assert_eq(screen.sections[2].items.length(), n.min(3))
    assert_true(screen.sheets[0].sections[0].items is [Button(_), Button(_)])
    assert_eq(
      step.slices["journal"],
      @reading.layout(c.model(), paged=true).to_json_value(),
    )
  }
}

///|
test "history window stays bounded and undo restores earlier entries" {
  let core = @core.Core::new(@reading.spec())
  ignore(core.dispatch_batch(Array::make(1000, @reading.Event::Log)))
  let previous = core.model()
  ignore(core.dispatch_batch([SetIncrement(Five), Log]))
  let m = core.model()
  assert_eq(previous.entries, 1000)
  assert_eq(m.entries, 1001)
  assert_eq(m.total, 10005)
  let items = @reading.screen(m).sheets[0].sections[0].items
  assert_eq(items.length(), 23)
  assert_true(
    items[0] is Row(id="entry-1001", value=Some(Literal("+5 pages")), ..),
  )
  assert_true(items[19] is Row(id="entry-982", ..))
  ignore(core.dispatch(Undo))
  assert_eq(core.model().total, previous.total)
  assert_eq(core.model().history, previous.history)
  ignore(core.dispatch_batch([Reset, Undo]))
  assert_eq(core.model().entries, 0)
  assert_eq(core.model().total, 0)
}

///|
test "headless semantic actions change the model, preserve sheets and replay" {
  let core = @core.Core::new(@reading.spec())
  let session = @ui.UiSession::new()
  let initial = core.snapshot()
  assert_eq(session.present_json(initial.slices["journal"]), Ok(()))
  assert_eq(
    initial.slices["journal"],
    @reading.layout(core.model()).to_json_value(),
  )
  ignore(core.debug_command("{\"cmd\":\"trace_start\"}"))
  for
    (cmd, id, option) in [
      ("activate", "goal", "20"),
      ("activate", "increment", "5"),
      ("activate", "progress", ""),
      ("activate", "show_history", ""),
      ("activate", "first", ""),
      ("activate", "log", ""),
      ("activate", "entries", ""),
      ("activate", "undo", ""),
      ("activate", "reset", ""),
      ("cancel", "", ""),
      ("activate", "reset", ""),
      ("confirm", "", ""),
    ] {
    guard session.inspect_ui() is { "rev": rev, .. } else {
      fail("missing UI revision")
    }
    let result = session.command(
      Json::object({
        "cmd": Json(cmd),
        "id": Json(id),
        "rev": rev,
        "option": if option == "" {
          Json::null()
        } else {
          Json(option)
        },
      }),
    )
    guard result is { "ok": true, .. } else { fail(result.stringify()) }
    if result is { "event_json": event, .. } {
      let step = match core.dispatch_json(event.stringify()) {
        Ok(step) => step
        Err(msg) => fail("decoder rejected \{event.stringify()}: \{msg}")
      }
      assert_eq(
        @reading.layout(core.model()).to_json_value(),
        step.slices["journal"],
      )
      assert_eq(session.present_json(step.slices["journal"]), Ok(()))
    }
    if cmd == "cancel" {
      assert_eq(core.model().total, 5)
    }
  }
  assert_eq(core.model().total, 0)
  assert_false(core.model().progress)
  assert_true(session.inspect_ui() is { "sheet": Null, .. })
  ignore(core.debug_command("{\"cmd\":\"trace_stop\"}"))
  let replay = @json.parse(core.debug_command("{\"cmd\":\"trace_replay\"}"))
  assert_true(replay is { "verified": true, "compared_final_state": true, .. })
  assert_true(core.dispatch_json("{}") is Err(_))
  let invalid = @ui.ui_event(@reading.Event::SetGoal(Five))
  assert_true(
    core.dispatch_json(invalid.event_json.unwrap().stringify()) is Err(_),
  )
}
