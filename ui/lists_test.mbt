///|
fn lists_demo_table(
  sort~ : @ui.UiTableSort? = Some(@ui.table_sort("latency", Ascending)),
) -> @ui.UiItem {
  @ui.data_table(
    "metrics",
    Literal("Latency"),
    [
      @ui.table_column("name", Literal("Service"), sortable=true, width=160),
      @ui.table_column("region", Literal("Region"), align=Center),
      @ui.table_column("latency", Literal("p95 (ms)"), align=End, sortable=true),
    ],
    [
      @ui.table_row(
        "svc-api",
        [Literal("API"), Literal("us-east"), Literal("18")],
        action=@ui.ui_dispatch({ "event": "OpenApi" }),
      ),
      @ui.table_row("svc-worker", [
        Literal("Worker"),
        Literal("eu-west"),
        Literal("42"),
      ]),
    ],
    sort?,
    striped=true,
  )
}

///|
test "default sections preserve v1 wire shape without sticky/reorderable flags" {
  let sec = @ui.ui_section("plain", [Divider], header=Some(Literal("Plain")))
  let wire = @ui.ui_screen("s", Literal("S"), [sec]).to_json_string()
  assert_true(!wire.contains("sticky_header"), msg=wire)
  assert_true(!wire.contains("reorderable"), msg=wire)
  assert_eq(@ui.UiSection::from_json_value(sec.to_json_value()), Ok(sec))
}

///|
test "sticky headers, reorderable sections, and data tables round trip with wire parity" {
  let reorder_sec = @ui.ui_section(
    "tasks",
    [
      @ui.ui_row("t1", Literal("First")),
      @ui.ui_row("t2", Literal("Second")),
      @ui.ui_row("t3", Literal("Third")),
    ],
    header=Some(Literal("Queue")),
    sticky_header=true,
    reorderable=true,
  )
  let table_sec = @ui.ui_section(
    "tbl",
    [lists_demo_table()],
    header=Some(Literal("Services")),
    sticky_header=true,
  )
  let page = @ui.ui_page("ops", Literal("Ops"), [
    @ui.stack([reorder_sec, table_sec]),
  ])
  let wire = page.to_json_string()
  assert_eq(wire, page.to_json_value().stringify())
  assert_true(wire.contains("\"sticky_header\":true"), msg=wire)
  assert_true(wire.contains("\"reorderable\":true"), msg=wire)
  assert_true(wire.contains("\"kind\":\"table\""), msg=wire)
  assert_true(wire.contains("\"align\":\"center\""), msg=wire)
  assert_true(wire.contains("\"align\":\"end\""), msg=wire)
  assert_true(wire.contains("\"sortable\":true"), msg=wire)
  assert_true(wire.contains("\"width\":160"), msg=wire)
  assert_true(wire.contains("\"striped\":true"), msg=wire)
  assert_eq(
    @ui.UiScreen::from_json_value(page.screen.to_json_value()),
    Ok(page.screen),
  )
}

///|
test "session validates reorder permutations, table sort edits, and row activations" {
  let reorder_sec = @ui.ui_section(
    "tasks",
    [
      @ui.ui_row("t1", Literal("First")),
      @ui.ui_row("t2", Literal("Second")),
      @ui.ui_row("t3", Literal("Third")),
    ],
    reorderable=true,
  )
  let table_sec = @ui.ui_section("tbl", [lists_demo_table()])
  let screen = @ui.ui_screen("ops", Literal("Ops"), [reorder_sec, table_sec])
  let session = @ui.UiSession::new()
  assert_eq(session.present(screen), Ok(()))

  let inspected = session.inspect_ui()
  assert_true(
    inspected
    is {
      "controls": [
        { "id": "tasks", "role": "reorder_list", .. },
        { "id": "metrics", "role": "table_sort", .. },
        { "id": "svc-api", "role": "table_row", .. },
      ],
      ..
    },
    msg=inspected.stringify(),
  )

  // Valid reorder permutation
  let ok_reorder = session.command({
    "cmd": "edit",
    "rev": 1,
    "id": "tasks",
    "value": ["t3", "t1", "t2"],
  })
  assert_true(
    ok_reorder
    is {
      "event_json": {
        "$dengui_input": {
          "id": "tasks",
          "kind": "reorder",
          "value": ["t3", "t1", "t2"],
          ..
        },
        ..
      },
      "rev": 2,
      ..
    },
    msg=ok_reorder.stringify(),
  )

  // Invalid permutations (missing or duplicate ID)
  assert_true(
    session.command({
      "cmd": "edit",
      "rev": 2,
      "id": "tasks",
      "value": ["t1", "t1", "t2"],
    })
    is { "ok": false, .. },
  )
  assert_true(
    session.command({
      "cmd": "edit",
      "rev": 2,
      "id": "tasks",
      "value": ["t1", "t2"],
    })
    is { "ok": false, .. },
  )

  // Valid sort edit
  let ok_sort = session.command({
    "cmd": "edit",
    "rev": 2,
    "id": "metrics",
    "value": { "column": "name", "direction": "desc" },
  })
  assert_true(
    ok_sort
    is {
      "event_json": {
        "$dengui_input": {
          "id": "metrics",
          "kind": "sort",
          "value": { "column": "name", "direction": "desc", .. },
          ..
        },
        ..
      },
      "rev": 3,
      ..
    },
    msg=ok_sort.stringify(),
  )

  // Non-sortable column rejected
  assert_true(
    session.command({
      "cmd": "edit",
      "rev": 3,
      "id": "metrics",
      "value": { "column": "region", "direction": "asc" },
    })
    is { "ok": false, .. },
  )

  // Interactive table row activation
  assert_true(
    session.command({ "cmd": "activate", "rev": 3, "id": "svc-api" })
    is { "event_json": { "event": "OpenApi", .. }, "rev": 4, .. },
  )

  // decode_input_event decodes both Reorder and Sort
  let decoded_reorder : Result[Array[String], String] = @ui.decode_input_event(
    {
      "$dengui_input": {
        "id": "tasks",
        "kind": "reorder",
        "value": ["t2", "t3", "t1"],
      },
    },
    (_, input) => {
      match input {
        Reorder(ids) => Ok(ids)
        _ => Err("unexpected")
      }
    },
  )
  assert_eq(decoded_reorder, Ok(["t2", "t3", "t1"]))
  let decoded_sort : Result[(String, String), String] = @ui.decode_input_event(
    {
      "$dengui_input": {
        "id": "metrics",
        "kind": "sort",
        "value": { "column": "latency", "direction": "desc" },
      },
    },
    (_, input) => {
      match input {
        Sort(col, dir) => Ok((col, dir.to_wire()))
        _ => Err("unexpected")
      }
    },
  )
  assert_eq(decoded_sort, Ok(("latency", "desc")))
}

///|
test "table decoder rejects duplicate IDs, malformed rows and unavailable sorts" {
  let col = @ui.table_column("name", Literal("Name"))
  let row = @ui.table_row("r", [Literal("A")])
  for
    table in [
      @ui.data_table("t", Literal("T"), [col, col], []),
      @ui.data_table("t", Literal("T"), [col], [row, row]),
      @ui.data_table("t", Literal("T"), [col], [@ui.table_row("r", [])]),
      @ui.data_table(
        "t",
        Literal("T"),
        [col],
        [row],
        sort=@ui.table_sort("name", Ascending),
      ),
    ] {
    assert_true(@ui.UiItem::from_json_value(table.to_json_value()) is Err(_))
  }
}

///|
test "invalid list flags and control ID collisions fail before session indexing" {
  let session = @ui.UiSession::new()
  let row = @ui.ui_row("task", Literal("Task"))
  for
    section in [
      @ui.ui_section("queue", [row], sticky_header=true),
      @ui.ui_section("task", [row], reorderable=true),
      @ui.ui_section("svc-api", [lists_demo_table()], reorderable=true),
    ] {
    assert_true(
      session.present(@ui.ui_screen("s", Literal("S"), [section])) is Err(_),
    )
  }
  let result : Result[Array[String], String] = @ui.decode_input_event(
    { "$dengui_input": { "id": "tasks", "kind": "reorder", "value": [] } },
    (_, _) => Ok([]),
  )
  assert_true(result is Err(_))
}

///|
test "audit rejects invalid reorderable sections and tables, collects i18n keys, and bails out of $values" {
  let bad_reorder = @ui.ui_section(
    "bad-r",
    [@ui.ui_row("r1", Literal("A")), Divider],
    reorderable=true,
  )
  let bad_table = @ui.data_table(
    "bad-t",
    Literal("Bad"),
    [
      @ui.table_column("c1", Literal("One"), width=10),
      @ui.table_column("c2", Literal("Two")),
    ],
    [@ui.table_row("row-1", [Literal("Only one")])],
    sort=@ui.table_sort("c2", Ascending),
  )
  let issues = @ui.audit_safety(
    @ui.ui_screen("s", Literal("S"), [
      bad_reorder,
      @ui.ui_section("sec-t", [bad_table]),
    ]),
  )
  assert_true(
    issues.iter().any(i => i.contains("must have IDs")),
    msg=issues.join("\n"),
  )
  assert_true(issues.iter().any(i => i.contains("invalid width")))
  assert_true(issues.iter().any(i => i.contains("cell count")))
  assert_true(issues.iter().any(i => i.contains("not sortable")))

  let keys = @ui.collect_i18n_keys(
    @ui.ui_screen("s", Literal("S"), [
      @ui.ui_section("t", [
        @ui.data_table(
          "tbl",
          @ui.UiText::key("tbl.title"),
          [@ui.table_column("a", @ui.UiText::key("tbl.col.a"))],
          [@ui.table_row("r1", [@ui.UiText::key("tbl.r1.a")])],
        ),
      ]),
    ]),
  )
  assert_eq(keys, ["tbl.title", "tbl.col.a", "tbl.r1.a"])

  // Changing sticky_header or reorderable bails out of $values patch
  let p1 = @ui.ui_page("p", Literal("P"), [
    @ui.stack([
      @ui.ui_section(
        "sec",
        [@ui.ui_row("r1", Literal("A"))],
        header=Some(Literal("Items")),
      ),
    ]),
  ])
  let p2 = @ui.ui_page("p", Literal("P"), [
    @ui.stack([
      @ui.ui_section(
        "sec",
        [@ui.ui_row("r1", Literal("A"))],
        header=Some(Literal("Items")),
        sticky_header=true,
      ),
    ]),
  ])
  assert_true(p1.diff_values_patch(p2) is None)
  let p3 = @ui.ui_page("p", Literal("P"), [
    @ui.stack([
      @ui.ui_section(
        "sec",
        [@ui.ui_row("r1", Literal("A"))],
        header=Some(Literal("Items")),
        reorderable=true,
      ),
    ]),
  ])
  assert_true(p1.diff_values_patch(p3) is None)
}
