///|
test "all Nod surfaces are valid" {
  let app = @nod.runtime()
  let session = @ui.UiSession::new()
  for
    e in [
      "home", "down", "down", "up", "explore", "search", "edit:cash", "send", "back",
    ] {
    ignore(app.dispatch(e))
    assert_eq(
      session.present_json(@json.parse(app.slice_raw("main").unwrap())),
      Ok(()),
    )
  }
}
