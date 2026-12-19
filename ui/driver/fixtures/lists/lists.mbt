///|
// One reducer drives the browser, simulator and emulator interaction tests.
#derive(Eq)
pub struct Model {
  queue : Array[String]
  descending : Bool
  selected : String
  nav : @navigation.Navigation[Unit, String, Unit]
  code : String
  country : String?
  submitted : Bool
}

///|
#derive(FromJson, ToJson)
pub(all) enum Event {
  Move(Array[String])
  SortByLatency(Bool)
  Select(String)
  Edit
  Back
  Code(String)
  Country(String)
  Submit
}

///|
fn view(model : Model, _env : @core.Environment) -> @ui.UiLayout {
  if model.nav.current().route == "editor" {
    let valid = model.code.length() == 3 &&
      model.code.iter().all(c => c >= '0' && c <= '9')
    let error = if model.submitted && !valid {
      Some(@ui.UiText::Literal("Enter three digits"))
    } else {
      None
    }
    return @ui.ui_page(
      "editor",
      Literal("Edit entry"),
      [
        @ui.compose(
          "actions",
          @ui.item(
            Button(
              @ui.ui_button(
                "back",
                Literal("Return to log"),
                @ui.ui_event(Back),
                role=Primary,
              ),
            ),
          )
          .button_style(@ui.button_style(radius=16))
          .content(c => c.label()),
        ),
        @ui.stack([
          @ui.ui_section("entry", [
            @ui.search_picker(
              "country",
              Literal("Country"),
              [
                @ui.choice("fr", Literal("France")),
                @ui.choice("jp", Literal("Japan")),
              ],
              selected?=model.country,
              placeholder=Literal("Find country"),
            ),
            @ui.text_field(
              "code",
              Literal("Entry code"),
              model.code,
              error?,
              submit_label=Done,
              on_submit=@ui.ui_event(Submit),
            ),
            @ui.ui_row(
              "result",
              Literal(
                if model.submitted && valid {
                  "Saved " + model.code + " " + model.country.unwrap_or("none")
                } else {
                  "Unsaved"
                },
              ),
            ),
          ]),
        ]),
      ],
      route=model.nav.projection(),
    )
  }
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
  @ui.ui_page(
    "lists",
    Literal("Operations"),
    [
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
            if i == 14 {
              return Button(
                @ui.ui_button(
                  "edit",
                  Literal("Edit entry"),
                  @ui.ui_event(Edit),
                  role=Primary,
                ),
              )
            }
            @ui.ui_row("log-" + i.to_string(), Literal("Log " + i.to_string()))
          }),
          header=Some(Literal("Activity")),
        ),
      ]),
    ],
    route=model.nav.projection(),
  )
}

///|
pub fn runtime() -> @core.Core[Model, Event] {
  let primary = @ui.button_style(preset=Filled, radius=24, min_height=52).on(
    Apple,
    material=Glass,
  )
  @ui.app(
    theme=@ui.theme().button(Primary, primary),
    init=() => {
      @core.pure({
        queue: ["Plan", "Build", "Review", "Ship"],
        descending: false,
        selected: "none",
        nav: @navigation.Navigation::new((), "lists"),
        code: "",
        country: None,
        submitted: false,
      })
    },
    update=(event, model) => {
      @core.pure(
        match event {
          Move(queue) => { ..model, queue, }
          SortByLatency(descending) => { ..model, descending, }
          Select(selected) => { ..model, selected, }
          Edit => { ..model, nav: model.nav.push("editor"), }
          Back => { ..model, nav: model.nav.pop(), }
          Code(code) => { ..model, code, submitted: false, }
          Country(country) =>
            { ..model, country: Some(country), submitted: false, }
          Submit => { ..model, submitted: true, }
        },
      )
    },
    view~,
    on_input=(id, input) => {
      match (id, input) {
        ("tasks", Reorder(ids)) => Ok(Move(ids))
        ("code", Text(value)) => Ok(Code(value))
        ("country", Text(value)) => Ok(Country(value))
        ("metrics", Sort("latency", dir)) =>
          Ok(SortByLatency(dir == Descending))
        _ => Err("unexpected list input")
      }
    },
  )
}
