///|
#derive(Eq, FromJson)
priv struct Sample {
  key : String
  name : String
  source : String
}

///|
#derive(Eq)
priv struct Model {
  samples : Array[Sample]
  drafts : Array[String]
  selected : Int32
  location : String
  menu : Bool
  expanded : Bool
  preference : String
  revision : Int32
  clipboard : (Int32, String)
}

///|
#derive(FromJson, ToJson)
priv enum Event {
  Choose(Int32)
  Edit(String)
  Run
  Restore
  Menu
  Visit(String)
  ScrollTo(String)
  Dismiss
  Expand
  Appearance(String)
  Copy(String)
}

///|
fn initial(samples : Array[Sample], preference : String) -> Model {
  {
    samples,
    drafts: samples.map(s => s.source),
    selected: 0,
    location: "home",
    menu: false,
    expanded: false,
    preference,
    revision: 0,
    clipboard: (0, ""),
  }
}

///|
fn Model::edit(self : Model, source : String) -> Model {
  let drafts = self.drafts.copy()
  drafts[self.selected] = source
  { ..self, drafts, }
}

///|
fn update(event : Event, m : Model) -> @core.UpdateResult[Model, Event] {
  let next = match event {
    Visit(id) | ScrollTo(id) => {
      guard id is ("home" | "playground" | "features" | "examples" | "start") else {
        return @core.pure(m)
      }
      { ..m, location: id, menu: m.menu && event is ScrollTo(_), }
    }
    Menu => { ..m, menu: !m.menu, }
    Dismiss => { ..m, menu: false, expanded: false, }
    Expand => { ..m, expanded: !m.expanded, menu: false, }
    Appearance(preference) => { ..m, preference, menu: false, }
    Edit(code) => m.edit(code)
    Copy(key) => { ..m, clipboard: (m.clipboard.0 + 1, key), }
    Choose(i) => {
      guard i >= 0 && i < m.samples.length() else { return @core.pure(m) }
      { ..m, selected: i, revision: m.revision + 1, menu: false, }
    }
    Run => { ..m, revision: m.revision + 1, }
    Restore =>
      { ..m.edit(m.samples[m.selected].source), revision: m.revision + 1, }
  }
  @core.pure(next)
}

///|
fn scheme(m : Model, env : @core.Environment) -> String {
  match m.preference {
    "dark" | "light" => m.preference
    _ => if env.color_scheme == "dark" { "dark" } else { "light" }
  }
}

///|
fn runtime(
  samples : Array[Sample],
  preference : String,
) -> @core.Core[Model, Event] {
  @ui.app(
    init=() => @core.pure(initial(samples, preference)),
    update~,
    view~,
    on_input=(id, input) => {
      match (id, input) {
        ("source", Text(value)) => Ok(Edit(value))
        _ => Err("Unknown editor")
      }
    },
    slices={
      "appearance": @core.Slice::select(
        (m, env) => {
          (m.preference, scheme(m, env), m.menu, m.expanded, m.selected)
        },
        state => {
          "preference": Json(state.0),
          "scheme": Json(state.1),
          "menu": Json(state.2),
          "expanded": Json(state.3),
          "selected": Json(state.4),
        },
      ),
      // Editing a draft does not execute user code. Only a new revision runs.
      "execute": @core.Slice::select((m, _) => m.revision, rev => Json(rev)),
      "clipboard": @core.Slice::select((m, _) => m.clipboard, value => {
        Json(value)
      }),
    },
  )
}
