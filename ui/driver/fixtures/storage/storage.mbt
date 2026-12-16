///|
#derive(Eq, FromJson, ToJson)
pub struct Draft {
  title : String
  body : String
}

///|
#derive(Eq)
pub struct Editor {
  draft : Draft
  preview : Bool
}

///|
#derive(FromJson, ToJson)
pub(all) enum Event {
  Rename(String)
  Edit(String)
  Preview
  TryAgain
  Reset
}

///|
pub fn runtime() -> @core.Core[
  @core.Stored[Editor, Draft],
  @core.StoredEvent[Event],
] {
  @ui.stored_app(
    @core.storage("dengui.fixture.draft", select=m => m.draft, restore=(
      m,
      draft,
    ) => { ..m, draft, }),
    init=() => @core.pure({ draft: { title: "", body: "", }, preview: false, }),
    update=(event, m) => {
      @core.pure(
        match event {
          Rename(title) => { ..m, draft: { ..m.draft, title, }, }
          Edit(body) => { ..m, draft: { ..m.draft, body, }, }
          Preview => { ..m, preview: !m.preview, }
          TryAgain | Reset => m
        },
      )
    },
    storage_action=event => {
      match event {
        TryAgain => Some(Retry)
        Reset => Some(ReplaceInvalid)
        _ => None
      }
    },
    on_input=(id, input) => {
      match (id, input) {
        ("title", Text(s)) => Ok(Rename(s))
        ("body", Text(s)) => Ok(Edit(s))
        _ => Err("unknown field")
      }
    },
    view=(m, status, _) => {
      let phase = match status {
        Restoring => "Loading"
        Ready => "Ready"
        Saving => "Saving"
        ReadFailed => "Read failed"
        WriteFailed => "Save failed"
        UnsupportedVersion(_) => "Unsupported version"
        InvalidRecord => "Invalid data"
        InvalidConfiguration => "Invalid configuration"
      }
      let items = [
        @ui.text_field("title", Literal("Title"), m.draft.title),
        @ui.text_area("body", Literal("Notes"), m.draft.body),
        Button(
          @ui.ui_button("preview", Literal("Preview"), @ui.ui_event(Preview)),
        ),
      ]
      match status {
        ReadFailed | WriteFailed | InvalidRecord | UnsupportedVersion(_) =>
          items.push(
            Button(
              @ui.ui_button("retry", Literal("Retry"), @ui.ui_event(TryAgain)),
            ),
          )
        _ => ()
      }
      if status == InvalidRecord {
        items.push(
          Button(
            @ui.ui_button("reset", Literal("Replace"), @ui.ui_event(Reset)),
          ),
        )
      }
      let title = if m.preview { "Preview · " + m.draft.title } else { phase }
      @ui.ui_page("draft", Literal(title), [
        @ui.stack([@ui.ui_section("edit", items)]),
      ])
    },
  )
}
