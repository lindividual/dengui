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
  // 1. Select chart point option "4" (day 5)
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

  // 2. Push DayDetail onto Overview stack and verify route depth grows to 2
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

  // 3. Switch to Reports tab and push ReportDetail(2)
  ignore(step({ "cmd": "activate", "id": "reports" }))
  ignore(step({ "cmd": "activate", "id": "report-2" }))
  assert_true(
    step({ "cmd": "layout", "width": 390 })
    is { "route": { "tab": 1, "path": [_, _], .. }, .. },
  )

  // 4. Switch back to Overview and confirm DayDetail is retained
  ignore(step({ "cmd": "activate", "id": "overview" }))
  assert_true(
    step({ "cmd": "content" }) is { "title": { "text": "Day 5", .. }, .. },
  )

  // 5. Open and dismiss ExportSummary sheet
  ignore(step({ "cmd": "activate", "id": "export" }))
  assert_true(step({ "cmd": "state" }) is { "sheet": "export-summary", .. })
  assert_true(
    step({ "cmd": "content" })
    is { "title": { "text": "Export Summary", .. }, .. },
  )
  ignore(step({ "cmd": "dismiss" }))
  assert_true(step({ "cmd": "state" }) is { "sheet": Null, .. })

  // 6. Pop back to Overview root
  ignore(step({ "cmd": "activate", "id": "back" }))
  assert_true(
    step({ "cmd": "layout", "width": 390 })
    is { "route": { "tab": 0, "path": [_], .. }, .. },
  )

  // 7. Switch to Settings, pick Snappy motion preset, toggle allow_exit, edit workspace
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

  // 8. Guarded Restore acceptance and stale-version rejection on runtime directly
  let rt = @pulse.runtime()
  ignore(rt.snapshot())
  ignore(rt.dispatch(OpenDay(3)))
  let root_id = rt.model().nav.path()[0].id
  let cur_ver = rt.model().nav.version
  // Stale expected version is a safe no-op
  ignore(rt.dispatch(Restore(root_id, cur_ver - 1)))
  assert_eq(rt.model().nav.depth(), 1)
  // Matching expected version pops back to root
  ignore(rt.dispatch(Restore(root_id, cur_ver)))
  assert_eq(rt.model().nav.depth(), 0)

  // 9. Wire parity on Pulse layout
  let env = @core.Environment::default()
  let wire_page = @pulse.layout(rt.model(), env)
  assert_eq(wire_page.to_json_string(), wire_page.to_json_value().stringify())
}
