///|
// One client for navigation, sheet, split view and resize conformance.
#derive(Eq, FromJson, ToJson)
pub(all) enum Route {
  Today
  Saved
  Profile
}

///|
#derive(Eq)
pub struct Model {
  route : Route
  saved : Bool
  reading : Bool
  name : String
  note : String
}

///|
#derive(FromJson, ToJson)
pub(all) enum Event {
  Go(Route)
  Read
  Dismiss
  Save
  Forget
  Rename(String)
  Note(String)
}

///|
fn update(event : Event, model : Model) -> @core.UpdateResult[Model, Event] {
  @core.pure(
    match event {
      Go(route) => { ..model, route, reading: false, }
      Read => { ..model, reading: true, }
      Dismiss => { ..model, reading: false, }
      Save => { ..model, saved: true, reading: false, }
      Forget => { ..model, saved: false, }
      Rename(name) => { ..model, name, }
      Note(note) => { ..model, note, }
    },
  )
}

///|
fn view(m : Model, env : @core.Environment) -> @ui.UiLayout {
  let (id, title, items) : (String, @ui.UiText, Array[@ui.UiItem]) = match
    m.route {
    Today =>
      (
        "today",
        Literal("Today"),
        [
          @ui.ui_row(
            "open",
            Literal("A walk by the river"),
            action=@ui.ui_event(Read),
            subtitle=Literal("Field notes · 3 min"),
            icon=Globe,
            accessory=Chevron,
          ),
        ],
      )
    Saved if m.saved =>
      (
        "saved",
        Literal("Saved"),
        [
          @ui.ui_row(
            "article",
            Literal("A walk by the river"),
            subtitle=Literal("Field notes · 3 min"),
            icon=Globe,
          ),
          Button(
            @ui.ui_button(
              "remove",
              Literal("Remove from saved"),
              @ui.ui_event(Forget),
            ),
          ),
        ],
      )
    Saved =>
      (
        "saved",
        Literal("Saved"),
        [
          @ui.ui_row(
            "empty",
            Literal("No saved stories"),
            subtitle=Literal("Save a story from Today to read it here."),
          ),
        ],
      )
    Profile =>
      (
        "profile",
        Literal("Profile"),
        [
          @ui.text_field(
            "name",
            Literal("Display name"),
            m.name,
            placeholder=Literal("Name"),
          ),
          @ui.text_area(
            "note",
            Literal("Bio"),
            m.note,
            placeholder=Literal("Tell your story"),
            min_lines=2,
            max_lines=5,
          ),
        ],
      )
  }
  let nav = @ui.navigation(
    "routes",
    Literal("Journal"),
    [
      @ui.destination("today", Literal("Today"), Go(Today), icon=Clock),
      @ui.destination("saved", Literal("Saved"), Go(Saved), icon=Bookmark),
      @ui.destination("profile", Literal("Profile"), Go(Profile), icon=Person),
    ],
    selected=id,
    env~,
  )
  let page = @ui.ui_page(
    id,
    title,
    [
      @ui.stack(
        [@ui.ui_section("body", items)],
        motion=@ui.motion(180, [Fade, Rise(4)]),
      ),
    ],
    navigation=nav,
  )
  guard m.reading else { return page }
  page.present_detail(
    {
      id: "story",
      title: Literal("Field notes"),
      sections: [
        @ui.ui_section("story-actions", [
          @ui.ui_row(
            "heading",
            Literal("A walk by the river"),
            subtitle=Literal(
              "Mist lifted from the water as the first ferry arrived.",
            ),
          ),
          Button(
            @ui.ui_button(
              "save",
              Literal("Save story"),
              @ui.ui_event(Save, dismiss_sheet=true),
              role=Primary,
            ),
          ),
        ]),
      ],
    },
    env~,
    on_dismiss=Dismiss,
  )
}

///|
pub fn runtime() -> @core.Core[Model, Event] {
  @ui.app(
    init=() => {
      @core.pure({
        route: Today,
        saved: false,
        reading: false,
        name: "",
        note: "",
      })
    },
    update~,
    view~,
    on_input=(id, input) => {
      match (id, input) {
        ("name", Text(value)) => Ok(Rename(value))
        ("note", Text(value)) => Ok(Note(value))
        _ => Err("unknown field")
      }
    },
  )
}
