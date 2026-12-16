///|
/// This entire file can also run through dengui inspect/build --source.
#derive(Eq)
pub struct Model {
  count : Int32
  descending : Bool
  selected : Int32?
}

///|
#derive(ToJson, FromJson)
pub(all) enum Event {
  ChangeSize
  Reverse
  Select(Int32)
}

///|
fn update(event : Event, model : Model) -> @core.UpdateResult[Model, Event] {
  @core.pure(
    match event {
      ChangeSize =>
        {
          ..model,
          count: if model.count == 10000 {
            1000000
          } else {
            10000
          },
          selected: None,
        }
      Reverse => { ..model, descending: !model.descending, }
      Select(i) if i >= 0 && i < model.count => { ..model, selected: Some(i), }
      Select(_) => model
    },
  )
}

///|
fn page(model : Model, _ : @core.Environment) -> @ui.UiLayout {
  let size = if model.count == 10000 { "10,000" } else { "1,000,000" }
  let selected = match model.selected {
    Some(i) => "#\{i + 1}"
    None => "None"
  }
  let summary = @ui.composed_section(
    "summary",
    @ui.column(
      [
        @ui.metric_strip("counts", [
          { label: Literal("Orders"), value: Literal(size), },
          { label: Literal("Selected"), value: Literal(selected), },
        ]),
        @ui.item(
          Button(
            @ui.ui_button(
              "size",
              Literal(
                if model.count == 10000 {
                  "Show 1,000,000 orders"
                } else {
                  "Show 10,000 orders"
                },
              ),
              @ui.ui_event(ChangeSize),
            ),
          ),
        ),
      ],
      gap=12,
    ),
  )
  let order = @ui.ui_section("sorting", [
    @ui.ui_row(
      "sort",
      Literal("Order ID"),
      value=Literal(if model.descending { "Descending" } else { "Ascending" }),
    ),
    Button(
      @ui.ui_button(
        "reverse",
        Literal("Reverse order"),
        @ui.ui_event(Reverse),
        icon=Some(Refresh),
        role=Primary,
      ),
    ),
  ])
  @ui.ui_page(
    "orders",
    Literal("Orders"),
    [@ui.grid([summary, order], motion=@ui.motion(180, [Fade, Rise(4)]))],
    rows="orders",
  )
}

///|
// Keep the GUI Bench amount sequence without allocating a record array.
fn amount(i : Int32) -> String {
  let cents = (i.reinterpret_as_uint() % 500000U * 7919U % 500000U).reinterpret_as_int() +
    1000
  "$\{cents / 100}.\{cents / 10 % 10}\{cents % 10}"
}

///|
fn order(model : Model, index : Int32) -> @ui.UiItem {
  let i = if model.descending { model.count - 1 - index } else { index }
  @ui.ui_row(
    "order-\{i}",
    Literal("Order #\{i + 1}"),
    action=@ui.ui_event(Select(i)),
    value=Literal(amount(i)),
    accessory=if model.selected == Some(i) { Checkmark } else { Empty },
  )
}

///|
pub fn runtime() -> @core.Core[Model, Event] {
  @ui.app(
    init=() => {
      @core.pure({ count: 1000000, descending: false, selected: None, })
    },
    update~,
    view=page,
    slices={
      "orders": @rows.source((m, _) => m, count=m => m.count, item=order),
    },
  )
}
