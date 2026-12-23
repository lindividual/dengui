///|
test "UiScreen and UiLayout to_json_string match to_json_value().stringify() byte-for-byte" {
  let tricky = "a\"b\\c/d\n\t\r\b\f月光🌙"
  let msg_text : @ui.UiText = Key(
    "greeting",
    Map([("who", tricky), ("n", "1")]),
  )
  let confirm : @ui.UiConfirm = {
    title: Literal(tricky),
    body: Some(msg_text),
    confirm_label: Literal("Confirm"),
    cancel_label: Some(Literal("Cancel")),
    destructive: true,
  }
  let action_ev : @ui.UiAction = {
    event_json: Some({ "kind": "tap", "text": Json(tricky) }),
    open_sheet: Some("sheet_1"),
    dismiss_sheet: true,
    confirm: Some(confirm),
  }
  let action_plain = @ui.ui_event(7)
  let btn_primary = @ui.ui_button(
    "btn_p",
    Literal("Go"),
    action_ev,
    icon=Some(Chat),
    role=Primary,
  )
  let btn_secondary = @ui.ui_button(
    "btn_s",
    msg_text,
    action_plain,
    role=Destructive,
    disabled=true,
  )
  let chart_item = match
    @ui.chart(
      "chart_1",
      Literal("Daily sales"),
      Literal("Subtitle"),
      [(1.0, 10.0), (2.0, 25.5), (3.0, 42.0)],
      x=p => p.0,
      series=[@ui.Series(p => p.1, name="Series", kind=Line, curve=Monotone)],
    ) {
    Ok(item) => item
    Err(err) => fail("unexpected chart error: \{err}")
  }
  let all_items : Array[@ui.UiItem] = [
    Row(
      id="row_1",
      title=Literal("Row"),
      subtitle=Some(msg_text),
      value=Some(Literal("v")),
      icon=Some(Info),
      tone=Positive,
      accessory=Empty,
      disabled=false,
      action=None,
      actions=[],
      content=None,
    ),
    Row(
      id="row_null",
      title=Literal("RowNull"),
      subtitle=None,
      value=None,
      icon=None,
      tone=Default,
      accessory=Empty,
      disabled=false,
      action=None,
      actions=[],
      content=None,
    ),
    Row(
      id="arow_1",
      title=Literal("Action"),
      subtitle=Some(Literal("sub")),
      value=None,
      icon=Some(Wrench),
      tone=Warning,
      accessory=Badge(Literal("3")),
      disabled=true,
      action=Some(action_ev),
      actions=[btn_primary],
      content=None,
    ),
    Row(
      id="arow_2",
      title=Literal("Action2"),
      subtitle=None,
      value=Some(Literal("99")),
      icon=None,
      tone=Destructive,
      accessory=Chevron,
      disabled=false,
      action=Some(action_plain),
      actions=[],
      content=None,
    ),
    Row(
      id="arow_3",
      title=Literal("Action3"),
      subtitle=None,
      value=None,
      icon=None,
      tone=Accent,
      accessory=Checkmark,
      disabled=false,
      action=Some(action_plain),
      actions=[],
      content=None,
    ),
    Row(
      id="arow_4",
      title=Literal("Action4"),
      subtitle=None,
      value=None,
      icon=None,
      tone=Secondary,
      accessory=Empty,
      disabled=false,
      action=Some(action_plain),
      actions=[],
      content=None,
    ),
    TextField(
      id="tf_1",
      title=Literal("Name"),
      value=tricky,
      placeholder=Some(Literal("Enter")),
      disabled=false,
      secure=false,
      keyboard=Default,
      submit_label=Default,
      on_submit=None,
      error=None,
    ),
    TextField(
      id="tf_2",
      title=Literal("Password"),
      value="s3cr\"et",
      placeholder=None,
      disabled=false,
      secure=true,
      keyboard=Email,
      submit_label=Go,
      on_submit=Some(action_plain),
      error=Some(Key("form.error", { "min": "8" })),
    ),
    TextArea(
      id="ta_1",
      title=Literal("Bio"),
      value="",
      placeholder=None,
      disabled=true,
      min_lines=2,
      max_lines=6,
      error=None,
    ),
    TextArea(
      id="ta_2",
      title=Literal("Notes"),
      value="a\nb",
      placeholder=None,
      disabled=false,
      min_lines=2,
      max_lines=6,
      error=Some(Literal("Too long")),
    ),
    @ui.search_picker(
      "sp_1",
      Literal("Country"),
      [
        @ui.choice("cn", Literal("China"), detail=Literal("+86"), icon=Globe),
        @ui.choice("fr", Key("country.fr", {})),
      ],
      selected="fr",
      placeholder=Literal("Search countries"),
      clearable=true,
    ),
    @ui.search_picker("sp_2", Literal("Zone"), [
      @ui.choice("utc", Literal("UTC")),
    ]),
    @ui.data_table(
      "tbl_1",
      Literal("Services"),
      [
        @ui.table_column("name", Literal("Name"), sortable=true, width=140),
        @ui.table_column("ms", Literal("Latency"), align=End),
      ],
      [
        @ui.table_row(
          "r1",
          [Literal("API"), Literal("18")],
          action=action_plain,
        ),
        @ui.table_row("r2", [Literal("Worker"), Literal("42")]),
      ],
      sort=@ui.table_sort("name", Descending),
      striped=true,
    ),
    Toggle(
      id="tg_1",
      title=Literal("Sync"),
      subtitle=Some(Literal("Auto")),
      checked=true,
      action=action_plain,
    ),
    Picker(id="pk_1", title=Literal("Mode"), style=Segmented, selected="b", options=[
      { value: "a", label: Literal("A"), action: action_plain, },
      { value: "b", label: msg_text, action: action_ev, },
    ]),
    @ui.slider(
      "sl_1",
      Literal("Volume"),
      25.0,
      min=0.0,
      max=100.0,
      step=5.0,
      label=Literal("25%"),
    ),
    @ui.date_picker(
      "dp_1",
      Literal("Due"),
      "2026-12-16",
      mode=Date,
      min="2026-01-01",
      max="2026-12-31",
    ),
    @ui.menu(
      "mn_1",
      Literal("Actions"),
      [btn_primary, btn_secondary],
      icon=Wrench,
    ),
    Banner({
      id: "bn_1",
      text: Literal("Alert"),
      tone: Warning,
      icon: Some(Warning),
      retry_action: Some(action_plain),
      retry_label: Some(Literal("Retry")),
    }),
    @ui.progress("pr_1", Literal("Load"), label=msg_text, completed=3, total=10),
    @ui.progress("pr_2", Literal("Spin"), label=Literal("Wait")),
    chart_item,
    Button(btn_primary),
    Divider,
  ]
  let sec0 = @ui.ui_section(
    "sec_0",
    all_items,
    header=Some(msg_text),
    footer=Some(Literal("Footer")),
  )
  let sec1 = @ui.composed_section(
    "sec_1",
    @ui.scroll(
      @ui.wrap(
        [
          @ui.text("w1", Literal("Tag"), size=13)
          .padding_edges(top=2, trailing=8, bottom=2, leading=8)
          .elevation(1),
          @ui.item(Button(btn_secondary)),
        ],
        gap=8,
        run_gap=6,
      ),
    ),
  )
  let sheet : @ui.UiSheet = {
    id: "sheet_1",
    title: Literal(tricky),
    sections: [sec1],
  }
  let screen : @ui.UiScreen = {
    id: "screen_1",
    title: msg_text,
    title_mode: Large,
    sections: [sec0, sec1],
    sheets: [sheet],
  }
  assert_eq(screen.to_json_string(), screen.to_json_value().stringify())

  let nav : @navigation.Navigation[String, String, String] = @navigation.Navigation::new(
      "explore", "home",
    )
    .add_tab("saved", "library")
    .push("detail")
  let routes = @ui.navigation(
    "routes",
    Literal("Sections"),
    [@ui.destination("explore", Literal("Explore"), "explore", icon=Home)],
    selected="explore",
  )
  let style = @ui.UiStyle::default()
  let styled_layout = @ui.ui_page(
    "screen_1",
    msg_text,
    [
      @ui.compose(
        "sec_0",
        @ui.row(
          [@ui.text("lead", msg_text), @ui.item(Button(btn_primary))],
          gap=12,
        ),
        header=Some(msg_text),
        footer=Some(Literal("Footer")),
      ),
      @ui.stack(
        [sec1],
        motion=@ui.motion(220, [Fade, Rise(6), Scale(95)], curve=EaseOut),
      ),
    ],
    title_mode=Inline,
    sheets=[sheet],
    style~,
    labels={ done: "Done", cancel: "Cancel", retry: "Retry", },
    navigation=routes,
    route=nav.projection(),
    allows_exit=true,
    motion_theme=@motion.MotionTheme::new(card_ms=320, corner=14),
    rows="rows",
    selected_row="r1",
    sheet_rows=Map([("sheet_1", "srows")]),
    on_refresh=action_plain,
    refreshing=true,
  ).present_detail(sheet, on_dismiss=99, env=@core.Environment::default())
  assert_eq(
    styled_layout.to_json_string(),
    styled_layout.to_json_value().stringify(),
  )

  // Non-default valid UiStyle + present_sheet (split=false) comparison
  let valid_style : @ui.UiStyle = {
    ..@ui.UiStyle::default(),
    inset: 18,
    gap: 12,
    serif: true,
  }
  let valid_page = @ui.ui_page(
    "valid",
    Literal("Valid"),
    [@ui.stack([sec1])],
    style=valid_style,
  ).present_sheet(sheet, on_dismiss=42)
  assert_eq(valid_page.to_json_string(), valid_page.to_json_value().stringify())

  // Invalid UiStyle should be omitted cleanly on both paths
  let invalid_style : @ui.UiStyle = { ..@ui.UiStyle::default(), inset: -1, }
  let invalid_page = @ui.ui_page(
    "invalid",
    Literal("Invalid"),
    [@ui.stack([sec1])],
    style=invalid_style,
  )
  assert_eq(
    invalid_page.to_json_string(),
    invalid_page.to_json_value().stringify(),
  )
}

///|
test "ui.app and ui.app_with_selector stream wire JSON identically to Json value path" {
  let make_app = () => {
    @ui.app(
      init=() => @core.pure(0),
      update=(ev : Int32, m) => @core.pure(m + ev),
      view=(m, _) => {
        @ui.ui_page(
          "home",
          Literal("Count \{m}"),
          [
            @ui.stack([
              @ui.ui_section("main", [
                Button(
                  @ui.ui_button("inc", Literal("Increment"), @ui.ui_event(1)),
                ),
              ]),
            ]),
          ],
          allows_exit=false,
        )
      },
    )
  }
  let wire_app = make_app()
  let ref_app = make_app()
  assert_eq(wire_app.host_step(Snapshot), ref_app.snapshot().to_json_string())
  assert_eq(
    wire_app.host_step(Dispatch("{\"event\":1}")),
    ref_app.dispatch(1).to_json_string(),
  )
  // Interleaved typed dispatch uses Json path after host_step
  assert_eq(
    wire_app.dispatch(2).to_json_string(),
    ref_app.dispatch(2).to_json_string(),
  )
  assert_eq(wire_app.host_step(Snapshot), ref_app.snapshot().to_json_string())

  let make_sel = () => {
    @ui.app_with_selector(
      init=() => @core.pure((10, "ok")),
      update=(ev : Int32, state) => @core.pure((state.0 + ev, state.1)),
      select=(state, _) => state.0,
      view=count => {
        @ui.ui_page("sel", Literal("Sel \{count}"), [
          @ui.stack([
            @ui.ui_section("s", [@ui.ui_row("r", Literal("\{count}"))]),
          ]),
        ])
      },
    )
  }
  let ws = make_sel()
  let rs = make_sel()
  assert_eq(ws.host_step(Snapshot), rs.snapshot().to_json_string())
  assert_eq(
    ws.host_step(Dispatch("{\"event\":5}")),
    rs.dispatch(5).to_json_string(),
  )
  assert_eq(ws.host_step(Snapshot), rs.snapshot().to_json_string())
}
