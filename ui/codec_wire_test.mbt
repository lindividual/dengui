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
  let hero : @ui.UiHeroItem = {
    id: "hero_1",
    title: msg_text,
    subtitle: Some(Literal("sub")),
    mono_detail: Some(tricky),
    avatar_seed: Some("seed-1"),
    icon: Some(Sparkles),
    primary_action: Some(btn_primary),
    secondary_action: Some(btn_secondary),
  }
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
    Hero(hero),
    Row(
      id="row_1",
      title=Literal("Row"),
      subtitle=Some(msg_text),
      value=Some(Literal("v")),
      icon=Some(Info),
      avatar_seed=Some("av"),
      tone=Positive,
    ),
    Row(
      id="row_null",
      title=Literal("RowNull"),
      subtitle=None,
      value=None,
      icon=None,
      avatar_seed=None,
      tone=Default,
    ),
    ActionRow(
      id="arow_1",
      title=Literal("Action"),
      subtitle=Some(Literal("sub")),
      value=None,
      icon=Some(Wrench),
      avatar_seed=None,
      tone=Warning,
      accessory=Badge(Literal("3")),
      disabled=true,
      action=action_ev,
    ),
    ActionRow(
      id="arow_2",
      title=Literal("Action2"),
      subtitle=None,
      value=Some(Literal("99")),
      icon=None,
      avatar_seed=Some("s"),
      tone=Destructive,
      accessory=Chevron,
      disabled=false,
      action=action_plain,
    ),
    ActionRow(
      id="arow_3",
      title=Literal("Action3"),
      subtitle=None,
      value=None,
      icon=None,
      avatar_seed=None,
      tone=Accent,
      accessory=Checkmark,
      disabled=false,
      action=action_plain,
    ),
    ActionRow(
      id="arow_4",
      title=Literal("Action4"),
      subtitle=None,
      value=None,
      icon=None,
      avatar_seed=None,
      tone=Secondary,
      accessory=Empty,
      disabled=false,
      action=action_plain,
    ),
    TextField(
      id="tf_1",
      title=Literal("Name"),
      value=tricky,
      placeholder=Some(Literal("Enter")),
      disabled=false,
    ),
    TextArea(
      id="ta_1",
      title=Literal("Bio"),
      value="",
      placeholder=None,
      disabled=true,
      min_lines=2,
      max_lines=6,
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
    MetricStrip(id="ms_1", items=[
      { label: Literal("FPS"), value: Literal("120"), },
      { label: msg_text, value: Literal("0ms"), },
    ]),
    Button(btn_primary),
    EmptyState(
      id="es_1",
      title=Literal("Empty"),
      body=msg_text,
      icon=Some(@ui.svg_icon("M3 13h4l3-7 4 14 3-7h4")),
      action=Some(btn_secondary),
    ),
    EmptyState(
      id="es_2",
      title=Literal("Empty2"),
      body=Literal("None"),
      icon=Some(@ui.asset_icon("icons/pulse.png")),
      action=None,
    ),
    Divider,
  ]
  let sec0 : @ui.UiSection = {
    id: "sec_0",
    header: Some(msg_text),
    footer: Some(Literal("Footer")),
    items: all_items,
  }
  let sec1 : @ui.UiSection = {
    id: "sec_1",
    header: None,
    footer: None,
    items: [Divider],
  }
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
