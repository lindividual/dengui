///|
/// Separate the cost of building a screen index from repeated command lookup.
test "bench session presentation and indexed activation" (b : @bench.T) {
  for size in [10, 5000] {
    let rows : Array[@ui.UiItem] = Array::makei(size, fn(i) {
      Button(@ui.ui_button("b\{i}", Literal("Action \{i}"), @ui.ui_event(i)))
    })
    let screen = @ui.ui_screen("demo", Literal("Demo"), [
      @ui.ui_section("actions", rows),
    ])
    let index = @ui.UiSession::new()
    b.bench(name="present_\{size}", fn() { b.keep(index.present(screen)) })
    let session = @ui.UiSession::new()
    guard session.present(screen) is Ok(_) else { abort("invalid fixture") }
    let id = Json::string("b\{size - 1}")
    let query = Json::object({ "cmd": "control", "id": id })
    b.bench(name="control_wire_\{size}", fn() {
      b.keep(session.command(query).stringify())
    })
    b.bench(name="inspect_wire_\{size}", fn() {
      b.keep(session.inspect_ui().stringify())
    })
    let mut rev = 1
    b.bench(name="activate_last_\{size}", fn() {
      let result = session.command(
        Json::object({ "cmd": "activate", "rev": Json(rev), "id": id }),
      )
      guard result is { "event_json": Object(_), .. } else {
        abort("activation failed")
      }
      rev += 1
      b.keep(result)
    })
    // Replace one control to keep the size fixed. Include construction of
    // the edit request and wire encoding of its reply. No UI or reducer.
    let fields = rows.copy()
    fields[size - 1] = @ui.text_field("query", Literal("Search"), "")
    let form = @ui.UiSession::new()
    guard form.present(
        @ui.ui_screen("form", Literal("Form"), [
          @ui.ui_section("search", fields),
        ]),
      )
      is Ok(_) else {
      abort("invalid form")
    }
    let mut edit_rev = 1
    b.bench(name="edit_last_wire_\{size}", fn() {
      let result = form.command(
        Json::object({
          "cmd": "edit",
          "rev": Json(edit_rev),
          "id": "query",
          "value": "月光🌙",
        }),
      )
      guard result
        is {
          "event_json": {
            "$dengui_input": {
              "id": "query",
              "kind": "text",
              "value": "月光🌙",
              ..
            },
            ..
          },
          ..
        } else {
        abort("edit failed")
      }
      edit_rev += 1
      b.keep(result.stringify())
    })
  }
}
