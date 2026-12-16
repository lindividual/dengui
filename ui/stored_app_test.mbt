///|
#derive(Eq, Debug)
priv struct ArticleScreen {
  draft : String
  selected : Int32
}

///|
test "a stored form merges a draft with live navigation and preserves row generations" {
  let extra : Map[String, @core.Slice[ArticleScreen]] = {
    "rows": @core.Slice::rows((m, _) => m.selected, count=_ => 100000, item=(
      selected,
      i,
    ) => Json((selected, i))),
  }
  let app : @core.Core[
    @core.Stored[ArticleScreen, String],
    @core.StoredEvent[String],
  ] = @ui.stored_app(
    @core.storage("article", select=m => m.draft, restore=(m, draft) => {
      ..m,
      draft,
    }),
    init=() => @core.pure({ draft: "", selected: 0, }),
    update=(value, m) => {
      if value == "next" {
        @core.pure({ ..m, selected: m.selected + 1, })
      } else {
        @core.pure({ ..m, draft: value, })
      }
    },
    view=(m, status, _) => {
      @ui.ui_page(
        "draft",
        Literal(if status == WriteFailed { "Retry" } else { "Draft" }),
        [
          @ui.stack([
            @ui.ui_section("body", [
              @ui.text_area("notes", Literal("Notes"), m.draft),
            ]),
          ]),
        ],
      )
    },
    storage_action=value => if value == "retry" { Some(Retry) } else { None },
    on_input=(id, input) => {
      match (id, input) {
        ("notes", Text(value)) => Ok(value)
        _ => Err("bad field")
      }
    },
    key="article",
    slices=extra,
  )
  let get = app.snapshot().effects[0]
  let first = app.read_rows("rows", offset=127, limit=1).unwrap()
  ignore(app.dispatch(@core.StoredEvent::send("next")))
  let page = app.read_rows("rows", offset=127, limit=1).unwrap()
  assert_true(page.generation > first.generation)
  let read = app
    .resolve_checked(get.id, kind=get.kind, {
      "ok": true,
      "found": true,
      "value": "{\"version\":1,\"data\":\"restored\"}",
    })
    .unwrap()
  assert_eq(read.changed_slices, ["article"])
  assert_eq(app.model().model, { draft: "restored", selected: 1, })
  let edit = app
    .dispatch_json(
      (
        #|{"$dengui_input":{"id":"notes","kind":"text_area","value":"new\r\n🌙"}}
      ),
    )
    .unwrap()
  assert_eq(app.model().model.draft, "new\n🌙")
  assert_eq(edit.changed_slices, ["article"])
  let write = edit.effects[0]
  assert_eq(write.kind, "storage.set")
  assert_false(write.payload.stringify().contains("selected"))
  let failed = app
    .resolve_checked(write.id, kind=write.kind, { "ok": false })
    .unwrap()
  assert_true(failed.slices["article"].stringify().contains("Retry"))
  let retry = app.dispatch_json("{\"event\":\"retry\"}").unwrap()
  assert_eq(retry.effects[0].payload, write.payload)
  let done = app
    .resolve_checked(retry.effects[0].id, kind=write.kind, { "ok": true })
    .unwrap()
  assert_true(done.changed_slices.is_empty())
  assert_eq(app.model().status, Ready)
  assert_eq(
    app
    .read_rows("rows", generation=page.generation, offset=127, limit=1)
    .unwrap().items,
    page.items,
  )
  assert_true(app.dispatch_json("{\"event\":{\"DidRead\":{}}}") is Err(_))
}

///|
test "a persisted page can skip status and private runtime dependencies" {
  let mut views = 0
  let runtime : @core.Core[
    @core.Stored[BackgroundJob, String],
    @core.StoredEvent[Int32],
  ] = @ui.stored_app_with_selector(
    @core.storage("name", select=m => m.label, restore=(m, label) => {
      ..m,
      label,
    }),
    init=() => {
      @core.pure({ label: "name", ticks: 0, format: n => n.to_string(), })
    },
    update=(event, m) => {
      if event == 0 {
        @core.pure({ ..m, ticks: m.ticks + 1, })
      } else {
        @core.pure({ ..m, label: (m.format)(event), })
      }
    },
    select=(m, _, _) => m.label,
    view=label => {
      views += 1
      @ui.ui_page("name", Literal(label), [])
    },
  )
  let read = runtime.snapshot().effects[0]
  let ready = runtime
    .resolve_checked(read.id, kind=read.kind, { "ok": true, "found": false })
    .unwrap()
  assert_true(ready.effects.is_empty())
  assert_true(runtime.dispatch(@core.StoredEvent::send(0)).effects.is_empty())
  assert_eq(views, 1)
  let write = runtime.dispatch(@core.StoredEvent::send(3)).effects[0]
  ignore(
    runtime.resolve_checked(write.id, kind=write.kind, { "ok": true }).unwrap(),
  )
  assert_eq(views, 2)
  assert_eq(runtime.model().model.ticks, 1)
  assert_eq(runtime.model().model.label, "3")
}
