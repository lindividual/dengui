///|
test "a million rows, one shared screen, no eager reads and no modal fallthrough" {
  let reads = Ref(0)
  let app : @core.Core[Int32, Int32] = @ui.app(
    init=() => @core.pure(-1),
    update=(index, _) => @core.pure(index),
    view=(n, _) => {
      @ui.ui_page(
        "page",
        Literal("Selected \{n}"),
        [
          @ui.stack([
            @ui.ui_section("filters", [
              Button(
                @ui.ui_button(
                  "help",
                  Literal("Help"),
                  @ui.ui_open_sheet("help"),
                ),
              ),
              Button(
                @ui.ui_button(
                  "recent",
                  Literal("Recent"),
                  @ui.ui_open_sheet("recent"),
                ),
              ),
            ]),
          ]),
        ],
        rows="all",
        sheets=[
          { id: "help", title: Literal("Help"), sections: [], },
          { id: "recent", title: Literal("Recent"), sections: [], },
        ],
        sheet_rows={ "recent": "history" },
      )
    },
    slices={
      "all": @rows.source((n, _) => n, count=_ => 1000000, item=(selected, i) => {
        reads.val += 1
        @ui.ui_row(
          "id-\{i}",
          Literal("Item \{i}"),
          action=@ui.ui_event(i),
          accessory=if selected == i { Checkmark } else { Empty },
        )
      }),
      "history": @rows.source((n, _) => n, count=_ => 1, item=(n, _) => {
        @ui.ui_row("last", Literal("Last"), value=Literal(n.to_string()))
      }),
    },
  )
  guard @driver.Driver::new(app) is Ok(d) else { fail("no page") }
  assert_true(
    d.command({ "cmd": "inspect" }) is { "row_source": "all", "rev": 1, .. },
  )
  assert_true(
    d.command({ "cmd": "layout", "width": 320 }) is { "ok": true, .. },
  )
  assert_eq(reads.val, 0)
  let query : Json = { "cmd": "rows", "offset": 999998, "limit": 20 }
  let end = d.command(query)
  assert_true(
    end
    is {
      "total": 1000000,
      "generation": 1,
      "items": [_, { "id": "id-999999", .. }],
      "next_offset": Null,
      ..
    },
  )
  assert_false(end.stringify().contains("event_json"))
  assert_eq(reads.val, 2)
  assert_true(
    d.command({ "cmd": "activate", "id": "help", "rev": 1 }) is { "rev": 2, .. },
  )
  assert_true(d.command(query) is { "ok": false, .. })
  assert_true(
    d.command({ "cmd": "dismiss", "rev": 2 }) is { "row_source": "all", .. },
  )
  assert_true(
    d.command({ "cmd": "activate", "id": "recent", "rev": 3 })
    is { "row_source": "history", .. },
  )
  assert_true(
    d.command({ "cmd": "rows" }) is { "items": [{ "id": "last", .. }], .. },
  )
  assert_true(d.command({ "cmd": "rows", "key": "all" }) is { "ok": false, .. })
  assert_eq(reads.val, 2)
  assert_true(
    d.command({ "cmd": "dismiss", "rev": 4 }) is { "row_source": "all", .. },
  )
  let pick : Json = {
    "cmd": "activate_row",
    "key": "all",
    "generation": 1,
    "index": 999999,
    "id": "id-999999",
    "rev": 5,
  }
  assert_true(d.command(pick) is { "ok": true, "rev": 7, .. })
  assert_eq(app.model(), 999999)
  assert_true(d.command(pick) is { "ok": false, .. })
  assert_true(
    d.command({ "cmd": "rows", "generation": 1 }) is { "ok": false, .. },
  )
  assert_true(d.command(query) is { "generation": 2, .. })
}
