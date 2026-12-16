///|
// Single-file conformance fixture. The native hosts and the headless
// driver run this exact MoonBit module, without platform callbacks.
#derive(Eq)
pub struct Model {
  selected : Int32?
  dismissed : Int32
  saved : Int32
}

///|
#derive(FromJson, ToJson)
pub(all) enum Event {
  Open(Int32)
  Close(Int32)
  Save(Int32)
}

///|
fn update(event : Event, model : Model) -> @core.UpdateResult[Model, Event] {
  @core.pure(
    match event {
      Open(i) => { ..model, selected: Some(i), }
      Close(i) if model.selected == Some(i) =>
        { ..model, selected: None, dismissed: model.dismissed + 1, }
      Save(i) if model.selected == Some(i) =>
        { ..model, selected: None, saved: model.saved + 1, }
      _ => model
    },
  )
}

///|
fn view(m : Model, env : @core.Environment) -> @ui.UiLayout {
  let page = @ui.ui_page(
    "inbox",
    Literal("Inbox"),
    [
      @ui.stack([
        @ui.ui_section("totals", [
          @ui.ui_row(
            "status",
            Literal("Saved \{m.saved}"),
            value=Literal("Closed \{m.dismissed}"),
          ),
        ]),
      ]),
    ],
    rows="messages",
    selected_row?=m.selected.map(i => "message-\{i}"),
  )
  guard m.selected is Some(i) else { return page }
  page.present_detail(
    {
      id: "detail-\{i}",
      title: Literal("Message \{i + 1}"),
      sections: [
        @ui.ui_section("actions", [
          Button(
            @ui.ui_button(
              "save",
              Literal("Save message"),
              @ui.ui_event(Save(i), dismiss_sheet=true),
              role=Primary,
            ),
          ),
        ]),
      ],
    },
    env~,
    on_dismiss=Close(i),
    rows="lines",
  )
}

///|
pub fn runtime() -> @core.Core[Model, Event] {
  @ui.app(
    init=() => @core.pure({ selected: None, dismissed: 0, saved: 0, }),
    update~,
    view~,
    slices={
      "messages": @rows.source((_, _) => 0, count=_ => 1000000, item=(_, i) => {
        @ui.ui_row(
          "message-\{i}",
          Literal("Read \{i + 1}"),
          action=@ui.ui_event(Open(i)),
        )
      }),
      "lines": @rows.source(
        (m, _) => m.selected,
        count=s => if s is Some(_) { 2 } else { 0 },
        item=(s, j) => {
          @ui.ui_row(
            "line-\{j}",
            Literal("Part \{j+1} of message \{s.unwrap_or(-1)+1}"),
          )
        },
      ),
    },
  )
}
