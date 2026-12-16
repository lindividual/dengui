///|
test "presentation is optional and leaves semantic identity untouched" {
  let screen = sample_full_screen()
  let defaults = @ui.UiStyle::default()
  let style = { ..defaults, motion_ms: 0, min_column: 320, serif: true, }
  assert_eq(@ui.UiStyle::read(screen.to_json_value()), Ok(None))
  assert_eq(@ui.UiStyle::read(screen.styled(style)), Ok(Some(style)))
  assert_eq(@ui.UiScreen::from_json_value(screen.styled(style)), Ok(screen))
  for
    invalid in [
      { ..style, inset: -1, },
      { ..style, motion_ms: 1001, },
      { ..style, max_width: 300, },
      { ..style, dark: { ..style.dark, accent: 0x1000000, }, },
      { ..style, light: { ..style.light, surface: -1, }, },
    ] {
    assert_eq(screen.styled(invalid), screen.to_json_value())
    assert_true(
      @ui.UiStyle::read(Json::object({ "style": Json(invalid) })) is Err(_),
    )
  }
  assert_true(@ui.UiStyle::read({ "style": {} }) is Err(_))
}

///|
test "session reports only the explicit style from the last valid presentation" {
  let s = @ui.UiSession::new()
  let page = @ui.ui_page("account", Literal("Account"), [])
  let style = { ..page.style, gap: 6, }
  assert_eq(s.style(), None)
  assert_eq(s.present_layout(page), Ok(()))
  assert_eq(s.style(), Some(page.style))
  assert_eq(s.present_json(page.screen.styled(style)), Ok(()))
  assert_eq(s.style(), Some(style))
  assert_true(s.present_json({ "style": 42 }) is Err(_))
  assert_eq(s.style(), Some(style))
  assert_eq(s.present_json(page.screen.to_json_value()), Ok(()))
  assert_eq(s.style(), None)
  assert_eq(s.present_layout(page), Ok(()))
  assert_eq(s.present(page.screen), Ok(()))
  assert_eq(s.style(), None)
  assert_eq(s.present_layout(page), Ok(()))
  s.clear()
  assert_eq(s.style(), None)
}
