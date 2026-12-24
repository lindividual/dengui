///|
test "pulse exercises chart selection, tab stacks, sheet, motion theme, and restore guards" {
  let driver = match @driver.Driver::new(@pulse.runtime()) {
    Ok(d) => d
    Err(err) => fail("unexpected driver init error: \{err}")
  }
  fn step(cmd : Json) -> Json {
    let payload = match cmd {
      Object(fields) if !fields.contains("rev") &&
        (
          fields.get("cmd") == Some("activate") ||
          fields.get("cmd") == Some("edit") ||
          fields.get("cmd") == Some("dismiss")
        ) => {
        let rev = match driver.command({ "cmd": "state" }) {
          { "rev": r, .. } => r
          _ => Json(1)
        }
        let next = fields.copy()
        next["rev"] = rev
        Json::object(next)
      }
      _ => cmd
    }
    let res = driver.command(payload)
    if res is { "ok": false, "error": String(err), .. } {
      abort("driver command failed: \{err}")
    }
    res
  }
  ignore(step({ "cmd": "activate", "id": "weekly-traffic", "option": "4" }))
  assert_true(
    step({ "cmd": "content" })
    is {
      "items": [
        _,
        _,
        _,
        _,
        _,
        {
          "section": "pulse-chart",
          "item": {
            "kind": "row",
            "id": "day-metrics-value-0",
            "title": { "text": "Day 5", .. },
            ..
          },
          ..
        },
        ..,
      ],
      ..
    },
  )

  ignore(step({ "cmd": "activate", "id": "open-day" }))
  let day_layout = step({ "cmd": "layout", "width": 390 })
  assert_true(
    day_layout
    is {
      "route": { "tab": 0, "path": [_, _], "presented": false, .. },
      "allows_exit": true,
      "motion_theme": { "route_ms": 340, .. },
      ..
    },
  )

  ignore(step({ "cmd": "activate", "id": "reports" }))
  ignore(step({ "cmd": "activate", "id": "report-2" }))
  assert_true(
    step({ "cmd": "layout", "width": 390 })
    is { "route": { "tab": 1, "path": [_, _], .. }, .. },
  )

  ignore(step({ "cmd": "activate", "id": "overview" }))
  assert_true(
    step({ "cmd": "content" }) is { "title": { "text": "Day 5", .. }, .. },
  )

  ignore(step({ "cmd": "activate", "id": "export" }))
  assert_true(step({ "cmd": "state" }) is { "sheet": "export-summary", .. })
  assert_true(
    step({ "cmd": "content" })
    is { "title": { "text": "Export Summary", .. }, .. },
  )
  ignore(step({ "cmd": "dismiss" }))
  assert_true(step({ "cmd": "state" }) is { "sheet": Null, .. })

  ignore(step({ "cmd": "activate", "id": "back" }))
  assert_true(
    step({ "cmd": "layout", "width": 390 })
    is { "route": { "tab": 0, "path": [_], .. }, .. },
  )

  ignore(step({ "cmd": "activate", "id": "settings" }))
  ignore(step({ "cmd": "activate", "id": "preset", "option": "snappy" }))
  ignore(step({ "cmd": "activate", "id": "allow-exit" }))
  ignore(step({ "cmd": "edit", "id": "workspace", "value": "Aurora Grid" }))
  assert_true(
    step({ "cmd": "layout", "width": 390 })
    is {
      "allows_exit": false,
      "motion_theme": { "route_ms": 220, "tab_ms": 160, "corner": 16, .. },
      ..
    },
  )
  ignore(step({ "cmd": "activate", "id": "overview" }))
  assert_true(
    step({ "cmd": "content" })
    is {
      "items": [
        _,
        _,
        _,
        {
          "section": "pulse-chart",
          "header": { "text": "Aurora Grid", .. },
          ..
        },
        ..,
      ],
      ..
    },
  )

  let rt = @pulse.runtime()
  ignore(rt.snapshot())
  ignore(rt.dispatch(OpenDay(3)))
  let root_id = rt.model().nav.path()[0].id
  let cur_ver = rt.model().nav.version
  ignore(rt.dispatch(Restore(root_id, cur_ver - 1)))
  assert_eq(rt.model().nav.depth(), 1)
  ignore(rt.dispatch(Restore(root_id, cur_ver)))
  assert_eq(rt.model().nav.depth(), 0)

  let env = @core.Environment::default()
  let wire_page = @pulse.layout(rt.model(), env)
  assert_eq(wire_page.to_json_string(), wire_page.to_json_value().stringify())
}
