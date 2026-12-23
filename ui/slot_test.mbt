///|
test "Slot API: first-class slots on Button, Row, Menu, TableRow round-trip JSON, wire, DGW2, and Session" {
  let badge = @ui.text("b", Literal("PRO"), size=11, weight=700)
    .padding(x=6, y=2)
    .background(@ui.paint(0x2563EB, dark=0x3B82F6))
    .clip_rounded(6)
  let btn_view = @ui.row(
      [@ui.text("lbl", Literal("Upgrade"), size=15, weight=600), badge],
      gap=8,
    )
    .padding(x=12, y=8)
  let row_view = @ui.column(
    [
      @ui.text("r1", Literal("AAPL"), size=16, weight=700),
      @ui.text("r2", Literal("+2.4%"), size=13),
    ],
    gap=2,
  )
  let menu_trigger = @ui.row(
    [@ui.text("mt", Literal("Actions"), size=14, weight=600)],
    gap=4,
  )
  let cell_view = @ui.text("c1", Literal("Active"), size=12, weight=600)
    .padding(x=6, y=2)
    .background(@ui.paint(0xDCFCE7, dark=0x14532D))
    .clip_rounded(6)

  let sec = @ui.ui_section("positions", [
    Button(
      @ui.ui_button(
        "upgrade",
        Literal("Upgrade"),
        @ui.ui_dispatch({ "type": "upgrade" }),
        content=btn_view,
      ),
    ),
    @ui.ui_row(
      "aapl",
      Literal("AAPL"),
      value=Literal("+2.4%"),
      action=@ui.ui_dispatch({ "type": "open_aapl" }),
      content=row_view,
    ),
    @ui.menu(
      "more",
      Literal("Actions"),
      [
        @ui.ui_button(
          "export",
          Literal("Export CSV"),
          @ui.ui_dispatch({ "type": "export" }),
        ),
      ],
      content=menu_trigger,
    ),
    Table(
      id="tbl",
      title=Literal("Holdings"),
      columns=[
        @ui.table_column("sym", Literal("Symbol")),
        @ui.table_column("status", Literal("Status")),
      ],
      rows=[
        @ui.table_row("row1", [Literal("AAPL"), Literal("Active")])
        .with_cell_content(1, cell_view),
      ],
      sort=None,
      striped=true,
    ),
  ])

  // 1. JSON & streaming wire round-trip
  let json = sec.to_json_value()
  assert_eq(@ui.UiSection::from_json_value(json), Ok(sec))
  let page = @ui.ui_page("home", Literal("Home"), [@ui.stack([sec])])
  assert_eq(page.to_json_string(), page.to_json_value().stringify())
  let wire = json.stringify()
  assert_true(!wire.contains("\"slots\""))
  assert_true(wire.contains("\"content\""))
  assert_true(wire.contains("\"cell_contents\""))

  // 2. DGW2 binary round-trip
  let rt : @core.Core[Bool, String] = @ui.app(
    init=() => @core.pure(false),
    update=(_, st) => @core.pure(st),
    view=(_, _) => page,
  )
  let snap = rt.host_step_binary(Snapshot)
  guard @core.decode_step_dgw2(snap) is Ok(frame) else {
    fail("decode DGW2 first-class slots failed")
  }
  assert_true(
    frame.ok && frame.slices.length() == 1 && frame.slices[0] is Screen("main", _),
  )

  // 3. Agent-Native Session still discovers Button, Row, and Menu actions
  let session = @ui.UiSession::new()
  assert_eq(session.present_layout(page), Ok(()))
  let r1 = session.command({ "cmd": "activate", "id": "upgrade", "rev": 1 })
  assert_true(r1 is { "event_json": { "type": "upgrade", .. }, .. })
  let r2 = session.command({ "cmd": "activate", "id": "export", "rev": 2 })
  assert_true(r2 is { "event_json": { "type": "export", .. }, .. })
}

///|
test "Slot API: button_slot, row_slot, menu_slot work inside composed_section" {
  let tree = @ui.column(
    [
      @ui.button_slot(
        "buy",
        Literal("Buy"),
        @ui.ui_dispatch({ "type": "buy" }),
        @ui.text("b_lbl", Literal("Buy Now"), size=15, weight=600),
      ),
      @ui.row_slot(
        "info",
        Literal("Summary"),
        @ui.text("r_lbl", Literal("All systems nominal"), size=14),
      ),
      @ui.menu_slot(
        "opts",
        Literal("Options"),
        [
          @ui.ui_button(
            "opt1",
            Literal("Refresh"),
            @ui.ui_dispatch({ "type": "refresh" }),
          ),
        ],
        @ui.text("m_lbl", Literal("More ▾"), size=14, weight=500),
      ),
    ],
    gap=8,
  )
  let sec = @ui.composed_section("controls", tree)
  let json = sec.to_json_value()
  assert_eq(@ui.UiSection::from_json_value(json), Ok(sec))
}

///|
test "Items without slots omit content and cell_contents" {
  let sec = @ui.ui_section("plain", [@ui.ui_row("r1", Literal("Plain"))])
  let wire = sec.to_json_value().stringify()
  assert_true(!wire.contains("\"slots\""))
  assert_true(!wire.contains("\"content\""))
  assert_true(!wire.contains("\"cell_contents\""))
}

///|
test "P1-B interactive TableCell slot supports on_tap and context_menu across JSON and UiSession" {
  let cell_chip = @ui.text("act_lbl", Literal("Retry"), size=12, weight=600)
    .on_tap("cell_retry", @ui.ui_dispatch({ "type": "retry_row", "row": "r1" }))
    .context_menu([
      @ui.ui_button(
        "cell_inspect",
        Literal("Inspect"),
        @ui.ui_dispatch({ "type": "inspect_row", "row": "r1" }),
      ),
    ])
  assert_true(@ui.ui_slot(cell_chip) is None)
  assert_true(@ui.ui_interactive_slot(cell_chip) is Some(_))

  let sec = @ui.ui_section("jobs", [
    Table(
      id="jobs_tbl",
      title=Literal("Jobs"),
      columns=[
        @ui.table_column("name", Literal("Job")),
        @ui.table_column("action", Literal("Action")),
      ],
      rows=[
        @ui.table_row("r1", [Literal("Sync"), Literal("Retry")])
        .with_interactive_cell_content(1, cell_chip),
      ],
      sort=None,
      striped=false,
    ),
  ])
  let json = sec.to_json_value()
  assert_eq(@ui.UiSection::from_json_value(json), Ok(sec))

  let page = @ui.ui_page("jobs_page", Literal("Jobs"), [@ui.stack([sec])])
  let session = @ui.UiSession::new()
  assert_eq(session.present_layout(page), Ok(()))
  let inspected = session.inspect_ui().stringify()
  assert_true(inspected.contains("\"cell_retry\""))
  assert_true(inspected.contains("\"cell_inspect\""))
  let r1 = session.command({ "cmd": "activate", "id": "cell_retry", "rev": 1 })
  assert_true(r1.stringify().contains("\"retry_row\""))
}
