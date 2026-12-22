///|
fn container_sample() -> @ui.UiLayout {
  let button = @ui.item(
    Button(@ui.ui_button("open", Literal("Open"), @ui.ui_event("open"))),
  )
  let card = @ui.column([@ui.text("title", Literal("Story")), button]).gestures(
    "card",
    [Tap, Drag],
    axis=Horizontal,
    preview=true,
    live=true,
  )
  let feed = @ui.refresh_container(
    "feed",
    @ui.column([card, @ui.text("details", Literal("Details")).height(600)]),
    on_refresh=@ui.ui_event("reload"),
    height=240,
  )
  let pages = @ui.pager(
    "tabs",
    [feed, @ui.text("about", Literal("About"))],
    selected=0,
    on_change=i => @ui.ui_event(i),
    height=240,
  )
  @ui.ui_page(
    "demo",
    Literal("Demo"),
    [@ui.compose("gallery", pages)],
    on_refresh=@ui.ui_event("root"),
  )
}

///|
test "shared interactive container fixture" (t : @test.Test) {
  let layout = container_sample()
  let session = @ui.UiSession::new()
  assert_eq(session.present_layout(layout), Ok(()))
  let wire = layout.to_json_value()
  assert_eq(session.present_json(wire), Ok(()))
  t.writeln(wire.stringify())
  t.snapshot(filename="containers.json")
  guard wire
    is {
      "sections": [{ "composition": { "pager": Object(pager), .. }, .. }],
      ..
    } else {
    fail("missing pager")
  }
  pager["selected"] = 2
  assert_true(session.present_json(wire) is Err(_))
  pager["selected"] = 0
  pager["actions"] = []
  assert_true(session.present_json(wire) is Err(_))
}

///|
test "container validation rejects ambiguous events and unbounded viewports" {
  let label = @ui.text("label", Literal("Hello"))
  let session = @ui.UiSession::new()
  fn invalid(node : @ui.UiNode) -> Bool {
    let layout = @ui.ui_page("demo", Literal("Demo"), [@ui.compose("box", node)])
    session.present_json(layout.to_json_value()) is Err(_)
  }
  assert_true(
    invalid(@ui.pager("empty", [], selected=0, on_change=i => @ui.ui_event(i))),
  )
  assert_true(
    invalid(
      @ui.refresh_container(
        "feed",
        label,
        on_refresh=@ui.ui_open_sheet("dialog"),
      ),
    ),
  )
  assert_true(
    invalid(
      @ui.refresh_container(
        "feed",
        label,
        height=0,
        on_refresh=@ui.ui_event("reload"),
      ),
    ),
  )
  assert_true(
    invalid(
      @ui.item(@ui.text_field("query", Literal("Search"), "")).gestures(
        "field",
        [Tap],
      ),
    ),
  )
}
