///|
fn sample_composition() -> @ui.UiLayout {
  let tint = @ui.paint(0x125ea0, dark=0x90ccff)
  let content = @ui.column(
    [
      @ui.text(
        "heading",
        Literal("River"),
        size=24,
        weight=700,
        heading=2,
        color=tint,
      ),
      @ui.item(
        Button(@ui.ui_button("visit", Literal("Visit"), @ui.ui_event(42))),
      ),
    ],
    gap=12,
  )
  let art = @ui.overlay([
    @ui.image(
      "river",
      "images/day.png",
      Literal("Boat"),
      dark="images/night.png",
      ratio=1.6,
      fit=Cover,
    ),
    @ui.text("tag", Literal("West")).padding(x=8, y=4).background(tint),
  ])
  @ui.ui_page("page", Literal("Page"), [
    @ui.compose(
      "card",
      @ui.row([content.grow(), art.grow()], gap=16, collapse_below=640)
      .padding(x=12, y=12)
      .radius(16)
      .border(tint),
    ),
  ])
}

///|
test "composition fixture for all hosts" (t : @test.Test) {
  t.writeln(sample_composition().to_json_value().stringify())
  t.snapshot(filename="composition.json")
}

///|
test "composition preserves actions and rejects invalid slots atomically" {
  let session = @ui.UiSession::new()
  let page = sample_composition()
  assert_eq(session.present_layout(page), Ok(()))
  let wire = page.to_json_value()
  let decoded = @ui.UiSession::new()
  assert_eq(decoded.present_json(wire), Ok(()))
  guard wire
    is {
      "sections": [
        {
          "composition": {
            "children": [{ "children": [_, Object(button)], .. }, _],
            ..
          },
          ..
        },
      ],
      ..
    } else {
    fail("missing layout")
  }
  button["slot"] = 0
  assert_true(decoded.present_json(wire) is Err(_))
  for s in [session, decoded] {
    let activate : Json = { "cmd": "activate", "id": "visit", "rev": 1 }
    assert_true(
      s.command(activate)
      is { "ok": true, "event_json": { "event": 42, .. }, .. },
    )
    assert_true(s.command(activate) is { "ok": false, .. })
  }
}

///|
test "composition accepts https images and rejects unsafe sources and oversized trees" {
  let remote = @ui.ui_page("page", Literal("Page"), [
    @ui.compose(
      "remote",
      @ui.image(
        "photo",
        "https://example.org/day.png",
        Literal("Art"),
        dark="https://example.org/night.png",
      ),
    ),
  ])
  let ok_session = @ui.UiSession::new()
  assert_eq(ok_session.present_layout(remote), Ok(()))
  assert_eq(ok_session.present_json(remote.to_json_value()), Ok(()))
  fn rejected(node : @ui.UiNode) -> Unit raise {
    let page = @ui.ui_page("page", Literal("Page"), [@ui.compose("bad", node)])
    let session = @ui.UiSession::new()
    assert_true(session.present_layout(page) is Err(_))
    assert_true(session.present_json(page.to_json_value()) is Err(_))
  }
  for
    path in [
      "../file", "/root", "http://example.org/a", "javascript:alert(1)",
      "data:image/png;base64,AAAA", "https://example.org/bad space.png",
      "https://example.org/\"quoted\"", "%2e%2e/file", "",
    ] {
    rejected(@ui.image("photo", "art.png", Literal("Art"), dark=path))
  }
  let mut tree = @ui.spacer()
  for _ in 0..<32 {
    tree = @ui.column([tree])
  }
  rejected(tree)
  rejected(@ui.row(Array::make(512, @ui.spacer())))
  let mut shared = @ui.spacer()
  for _ in 0..<28 {
    shared = @ui.column([shared, shared])
  }
  rejected(shared)
}

///|
test "responsive breakpoints respect accessible font scale and safe width" {
  fn size(width : Double, scale : Double) -> Int32 {
    let env : @core.Environment = {
      ..@core.Environment::default(),
      viewport_width: width,
      font_scale: scale,
    }
    @ui.responsive(env, compact=1, medium=2, expanded=3)
  }
  assert_eq(size(599, 0.8), 1)
  assert_eq(size(600, 1), 2)
  assert_eq(size(1024, 1), 3)
  assert_eq(size(1150, 2), 1)
  let inset : @core.Environment = {
    ..@core.Environment::default(),
    viewport_width: 640,
    safe_area_leading: 24,
    safe_area_trailing: 24,
  }
  assert_eq(@ui.responsive(inset, compact=1, medium=2, expanded=3), 1)
}
