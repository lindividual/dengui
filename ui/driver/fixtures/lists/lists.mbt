///|
// The same stateful app drives native gestures on both phone hosts.
#derive(Eq)
pub struct Model {
  queue : Array[String]
  descending : Bool
  selected : String
}

///|
#derive(FromJson, ToJson)
pub(all) enum Event {
  Move(Array[String])
  SortByLatency(Bool)
  Select(String)
}

///|
fn view(model : Model, _env : @core.Environment) -> @ui.UiLayout {
  let tasks = model.queue.map(id => {
    let note = if id == "Build" {
      Some(@ui.UiText::Literal("Includes integration tests"))
    } else {
      None
    }
    @ui.ui_row(id, Literal(id), subtitle?=note)
  })
  let rows = Array::makei(24, i => {
    let rank = if model.descending { 24 - i } else { i + 1 }
    let name = "Node " + rank.to_string()
    @ui.table_row(
      "node-" + rank.to_string(),
      [
        Literal(name),
        Literal((rank * 10).to_string()),
        Literal("Online"),
        Literal("Region " + rank.to_string()),
      ],
      action=@ui.ui_event(Select(name)),
    )
  })
  let table = @ui.data_table(
    "metrics",
    Literal("Services"),
    [
      @ui.table_column("name", Literal("Service"), width=128),
      @ui.table_column(
        "latency",
        Literal("Latency"),
        width=128,
        align=End,
        sortable=true,
      ),
      @ui.table_column("status", Literal("Status"), width=128, align=Center),
      @ui.table_column("region", Literal("Location"), width=160),
    ],
    rows,
    sort=@ui.table_sort(
      "latency",
      if model.descending {
        Descending
      } else {
        Ascending
      },
    ),
    striped=true,
  )
  @ui.ui_page("lists", Literal("Operations"), [
    @ui.stack([
      @ui.ui_section(
        "tasks",
        tasks,
        header=Some(Literal("Queue")),
        sticky_header=true,
        reorderable=true,
      ),
      @ui.ui_section(
        "report",
        [table],
        header=Some(Literal("Selected " + model.selected)),
        sticky_header=true,
      ),
      @ui.ui_section(
        "notes",
        Array::makei(18, i => {
          @ui.ui_row("log-" + i.to_string(), Literal("Log " + i.to_string()))
        }),
        header=Some(Literal("Activity")),
      ),
    ]),
  ])
}

///|
pub fn runtime() -> @core.Core[Model, Event] {
  @ui.app(
    init=() => {
      @core.pure({
        queue: ["Plan", "Build", "Review", "Ship"],
        descending: false,
        selected: "none",
      })
    },
    update=(event, model) => {
      @core.pure(
        match event {
          Move(queue) => { ..model, queue, }
          SortByLatency(descending) => { ..model, descending, }
          Select(selected) => { ..model, selected, }
        },
      )
    },
    view~,
    on_input=(id, input) => {
      match (id, input) {
        ("tasks", Reorder(ids)) => Ok(Move(ids))
        ("metrics", Sort("latency", dir)) =>
          Ok(SortByLatency(dir == Descending))
        _ => Err("unexpected list input")
      }
    },
  )
}
