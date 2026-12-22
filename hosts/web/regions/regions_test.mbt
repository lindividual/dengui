///|
test "command regions preserve literal actions and reject mismatched handlers" {
  let sample = fn(event : String) {
    @ui.ui_screen("page", Literal("Page"), [
      @ui.ui_section("tools", [
        Button(@ui.ui_button("open", Literal("Open"), @ui.ui_event(event))),
      ]),
    ])
  }
  assert_true(@regions.project(sample("open")) is Some(_))
  assert_true(@regions.project(sample("other")) is None)
}
