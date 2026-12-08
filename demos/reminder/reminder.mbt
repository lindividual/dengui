///|
/// Reminders: a macOS-shaped productivity demo. It exercises a two-pane
/// navigation layout, filtered keyed lists, several independent actions per
/// row, controlled text entry, semantic roles/states, and enough visual
/// structure to make host capture and accessibility inspection meaningful.

///|
#derive(Eq)
pub(all) enum SmartList {
  Today
  Scheduled
  All
  Flagged
}

///|
#derive(Eq)
pub(all) enum ListSelection {
  Smart(SmartList)
  Custom(String)
}

///|
pub(all) struct Reminder {
  id : Int32
  title : String
  notes : String
  list : String
  due : String
  today : Bool
  scheduled : Bool
  flagged : Bool
  done : Bool
}

///|
pub(all) struct ReminderModel {
  reminders : Array[Reminder]
  selection : ListSelection
  draft : String
  mut next_id : Int32
}

///|
pub(all) enum ReminderMsg {
  SelectSmart(SmartList)
  SelectList(String)
  EditDraft(String)
  AddReminder
  ToggleDone(Int32)
  ToggleFlag(Int32)
}

///|
pub fn ReminderModel::new() -> ReminderModel {
  {
    reminders: [
      {
        id: 1,
        title: "Design review with Lin",
        notes: "Bring the navigation prototype",
        list: "Work",
        due: "10:00",
        today: true,
        scheduled: true,
        flagged: true,
        done: false,
      },
      {
        id: 2,
        title: "Pick up milk",
        notes: "Whole milk for weekend baking",
        list: "Groceries",
        due: "Today",
        today: true,
        scheduled: false,
        flagged: false,
        done: false,
      },
      {
        id: 3,
        title: "Water the plants",
        notes: "",
        list: "Personal",
        due: "Today",
        today: true,
        scheduled: false,
        flagged: false,
        done: true,
      },
      {
        id: 4,
        title: "Book flight to Taipei",
        notes: "Compare Friday evening fares",
        list: "Personal",
        due: "Tomorrow",
        today: false,
        scheduled: true,
        flagged: false,
        done: false,
      },
      {
        id: 5,
        title: "Send quarterly invoice",
        notes: "Attach the signed statement of work",
        list: "Work",
        due: "Friday",
        today: false,
        scheduled: true,
        flagged: true,
        done: false,
      },
    ],
    selection: ListSelection::Smart(SmartList::Today),
    draft: "",
    next_id: 6,
  }
}

///|
fn selection_list_name(selection : ListSelection) -> String {
  match selection {
    ListSelection::Custom(name) => name
    ListSelection::Smart(_) => "Personal"
  }
}

///|
pub fn reminder_update(
  msg : ReminderMsg,
  model : ReminderModel,
) -> ReminderModel {
  match msg {
    SelectSmart(smart) => { ..model, selection: ListSelection::Smart(smart), }
    SelectList(name) => { ..model, selection: ListSelection::Custom(name), }
    EditDraft(text) => { ..model, draft: text, }
    AddReminder => {
      let title = model.draft.trim().to_owned()
      if title == "" {
        return model
      }
      let reminders = model.reminders
      reminders.push({
        id: model.next_id,
        title,
        notes: "",
        list: selection_list_name(model.selection),
        due: if model.selection == ListSelection::Smart(SmartList::Today) {
          "Today"
        } else {
          ""
        },
        today: model.selection == ListSelection::Smart(SmartList::Today),
        scheduled: false,
        flagged: false,
        done: false,
      })
      {
        reminders,
        selection: model.selection,
        draft: "",
        next_id: model.next_id + 1,
      }
    }
    ToggleDone(id) => {
      let reminders = model.reminders.map(fn(item) {
        if item.id == id {
          { ..item, done: !item.done, }
        } else {
          item
        }
      })
      { ..model, reminders, }
    }
    ToggleFlag(id) => {
      let reminders = model.reminders.map(fn(item) {
        if item.id == id {
          { ..item, flagged: !item.flagged, }
        } else {
          item
        }
      })
      { ..model, reminders, }
    }
  }
}

///|
pub fn visible_reminders(model : ReminderModel) -> Array[Reminder] {
  model.reminders.filter(fn(item) {
    match model.selection {
      ListSelection::Custom(name) => item.list == name
      ListSelection::Smart(smart) =>
        match smart {
          Today => item.today
          Scheduled => item.scheduled
          All => true
          Flagged => item.flagged
        }
    }
  })
}

// ---------------------------------------------------------------------------
// view

///|
let accent_blue : UInt32 = @core.rgb(0, 122, 255)

///|
let accent_orange : UInt32 = @core.rgb(255, 149, 0)

///|
let accent_green : UInt32 = @core.rgb(52, 199, 89)

///|
let accent_red : UInt32 = @core.rgb(255, 59, 48)

///|
let ink : UInt32 = @core.rgb(28, 28, 30)

///|
let dim : UInt32 = @core.rgb(108, 108, 112)

///|
let faint : UInt32 = @core.rgb(142, 142, 147)

///|
let sidebar_bg : UInt32 = @core.rgb(238, 238, 242)

///|
let selected_bg : UInt32 = @core.rgb(218, 232, 252)

///|
let card_bg : UInt32 = @core.rgb(250, 250, 252)

///|
let white : UInt32 = @core.rgb(255, 255, 255)

///|
/// App-owned input styling: one helper, every text field in the product
/// looks the same on all three platforms because the mirrors carry no
/// chrome of their own.
fn app_input(
  value : String,
  on_edit : (String) -> ReminderMsg,
  placeholder~ : String,
  on_submit~ : ReminderMsg? = None,
  key~ : String = "",
) -> @core.Node[ReminderMsg] {
  @core.text_input(value, on_edit, on_submit~, key~, props=[
    @core.Placeholder(placeholder),
    @core.Width(@core.Size::Fill),
    @core.Height(@core.Size::Px(34.0)),
    @core.Background(@core.rgb(242, 242, 247)),
    @core.CornerRadius(8.0),
    @core.Padding(8.0),
  ])
}

///|
fn spacerw() -> @core.Node[ReminderMsg] {
  @core.Node::new(@core.Kind::Spacer, props=[@core.Width(@core.Size::Fill)])
}

///|
fn semantic_button(
  node : @core.Node[ReminderMsg],
  label : String,
  hint : String,
) -> @core.Node[ReminderMsg] {
  node
  .with_prop(@core.Prop::SemanticRole("button"))
  .accessibility(label~, hint~)
}

///|
fn smart_count(model : ReminderModel, smart : SmartList) -> Int32 {
  model.reminders
  .filter(fn(item) {
    if item.done {
      false
    } else {
      match smart {
        Today => item.today
        Scheduled => item.scheduled
        All => true
        Flagged => item.flagged
      }
    }
  })
  .length()
}

///|
fn custom_count(model : ReminderModel, name : String) -> Int32 {
  model.reminders.filter(fn(item) { item.list == name && !item.done }).length()
}

///|
fn sidebar_row(
  title : String,
  count : Int32,
  color : UInt32,
  selected : Bool,
  click : ReminderMsg,
  test_id : String,
) -> @core.Node[ReminderMsg] {
  semantic_button(
    @core.hstack(
      [
        @core.text("●", props=[@core.FontSize(13.0), @core.Color(color)]),
        @core.text(title, props=[
          @core.FontSize(13.0),
          @core.Bold(selected),
          @core.Color(if selected { ink } else { dim }),
          @core.Width(@core.Size::Fill),
          @core.FrameAlignment(@core.Alignment::Leading),
        ]),
        @core.text(count.to_string(), props=[
          @core.FontSize(12.0),
          @core.Color(faint),
        ]),
      ],
      alignment=@core.VerticalAlignment::Center,
      spacing=9.0,
      props=[
        @core.Width(@core.Size::Fill),
        @core.Padding(7.0),
        @core.CornerRadius(7.0),
        @core.Background(
          if selected {
            selected_bg
          } else {
            @core.argb(0, 0, 0, 0)
          },
        ),
      ],
    )
    .on_click(click)
    .test_id(test_id)
    .semantic_state(if selected { "selected" } else { "idle" }),
    title,
    "Show reminders in " + title,
  )
}

///|
fn sidebar(model : ReminderModel) -> @core.Node[ReminderMsg] {
  let selection = model.selection
  let smart_row = fn(
    title : String,
    smart : SmartList,
    color : UInt32,
    id : String,
  ) -> @core.Node[ReminderMsg] {
    sidebar_row(
      title,
      smart_count(model, smart),
      color,
      selection == ListSelection::Smart(smart),
      ReminderMsg::SelectSmart(smart),
      "reminder.sidebar." + id,
    )
  }
  let custom_row = fn(
    title : String,
    color : UInt32,
  ) -> @core.Node[ReminderMsg] {
    let slug = match title {
      "Personal" => "personal"
      "Work" => "work"
      _ => "groceries"
    }
    sidebar_row(
      title,
      custom_count(model, title),
      color,
      selection == ListSelection::Custom(title),
      ReminderMsg::SelectList(title),
      "reminder.sidebar.list." + slug,
    )
  }
  @core.vstack(
    alignment=@core.HorizontalAlignment::Leading,
    [
      @core.vstack(
        alignment=@core.HorizontalAlignment::Leading,
        [
          smart_row("Today", Today, accent_blue, "today"),
          smart_row("Scheduled", Scheduled, accent_red, "scheduled"),
          smart_row("All", All, accent_orange, "all"),
          smart_row("Flagged", Flagged, accent_orange, "flagged"),
        ],
        props=[@core.Gap(2.0), @core.Width(@core.Size::Fill)],
      ),
      @core.text("My Lists", props=[
        @core.FontSize(11.0),
        @core.Bold(true),
        @core.Color(faint),
        @core.Padding(4.0),
      ]).with_prop(@core.Prop::SemanticRole("header")),
      @core.vstack(
        alignment=@core.HorizontalAlignment::Leading,
        [
          custom_row("Personal", accent_blue),
          custom_row("Work", accent_orange),
          custom_row("Groceries", accent_green),
        ],
        props=[@core.Gap(2.0), @core.Width(@core.Size::Fill)],
      ),
      spacerw(),
    ],
    props=[
      @core.Width(@core.Size::Px(226.0)),
      @core.Height(@core.Size::Fill),
      @core.Padding(12.0),
      @core.Gap(10.0),
      @core.Background(sidebar_bg),
    ],
  ).test_id("reminder.sidebar")
}

///|
fn done_circle(item : Reminder) -> @core.Node[ReminderMsg] {
  let id = item.id.to_string()
  if item.done {
    semantic_button(
      @core.zstack(
        [
          @core.text("✓", props=[
            @core.FontSize(12.0),
            @core.Bold(true),
            @core.Color(white),
          ]),
        ],
        alignment=@core.Alignment::Center,
        props=[
          @core.Width(@core.Size::Px(22.0)),
          @core.Height(@core.Size::Px(22.0)),
          @core.Background(accent_blue),
          @core.CornerRadius(11.0),
        ],
      )
      .on_click(ReminderMsg::ToggleDone(item.id))
      .test_id("reminder.item." + id + ".toggle"),
      "Mark incomplete",
      item.title,
    )
  } else {
    semantic_button(
      @core.zstack(
        [
          @core.Node::new(@core.Kind::Column, props=[
            @core.Width(@core.Size::Px(17.0)),
            @core.Height(@core.Size::Px(17.0)),
            @core.Background(white),
            @core.CornerRadius(8.5),
          ]),
        ],
        alignment=@core.Alignment::Center,
        props=[
          @core.Width(@core.Size::Px(22.0)),
          @core.Height(@core.Size::Px(22.0)),
          @core.Background(@core.rgb(190, 190, 195)),
          @core.CornerRadius(11.0),
        ],
      )
      .on_click(ReminderMsg::ToggleDone(item.id))
      .test_id("reminder.item." + id + ".toggle"),
      "Mark complete",
      item.title,
    )
  }
}

///|
fn reminder_row(item : Reminder) -> @core.Node[ReminderMsg] {
  let id = item.id.to_string()
  let title_color = if item.done { faint } else { ink }
  let title : @core.Node[ReminderMsg] = @core.text(item.title, props=[
    @core.FontSize(14.0),
    @core.Color(title_color),
    @core.Width(@core.Size::Fill),
    @core.FrameAlignment(@core.Alignment::Leading),
    @core.Strikethrough(item.done),
  ]).test_id("reminder.item." + id + ".title")
  let text_children : Array[@core.Node[ReminderMsg]] = [title]
  if item.notes != "" {
    text_children.push(
      @core.text(item.notes, props=[
        @core.FontSize(12.0),
        @core.Color(dim),
        @core.Width(@core.Size::Fill),
        @core.FrameAlignment(@core.Alignment::Leading),
      ]),
    )
  }
  if item.due != "" {
    text_children.push(
      @core.text(item.due, props=[
        @core.FontSize(11.0),
        @core.Color(if item.today { accent_red } else { faint }),
        @core.Width(@core.Size::Fill),
        @core.FrameAlignment(@core.Alignment::Leading),
      ]),
    )
  }
  let text_col = @core.vstack(
    text_children,
    alignment=@core.HorizontalAlignment::Leading,
    props=[@core.Gap(3.0), @core.Width(@core.Size::Fill)],
  )
  let flag_color = if item.flagged {
    accent_orange
  } else {
    @core.rgb(205, 205, 210)
  }
  let flag = semantic_button(
    @core.Node::new(
      @core.Kind::Column,
      children=[
        @core.text("⚑", props=[@core.FontSize(15.0), @core.Color(flag_color)]),
      ],
      props=[@core.Padding(5.0)],
      on=[
        (
          @core.Event::Click,
          @core.Handler::Simple(ReminderMsg::ToggleFlag(item.id)),
        ),
      ],
    )
    .test_id("reminder.item." + id + ".flag")
    .semantic_state(if item.flagged { "flagged" } else { "unflagged" }),
    if item.flagged {
      "Remove flag"
    } else {
      "Flag reminder"
    },
    item.title,
  )
  @core.hstack(
    [done_circle(item), text_col, flag],
    alignment=@core.VerticalAlignment::Top,
    spacing=11.0,
    props=[
      @core.Width(@core.Size::Fill),
      @core.Padding(11.0),
      @core.Background(card_bg),
      @core.CornerRadius(10.0),
    ],
  ).keyed(id)
}

///|
fn selected_title(selection : ListSelection) -> String {
  match selection {
    ListSelection::Smart(smart) =>
      match smart {
        Today => "Today"
        Scheduled => "Scheduled"
        All => "All"
        Flagged => "Flagged"
      }
    ListSelection::Custom(name) => name
  }
}

///|
fn selected_color(selection : ListSelection) -> UInt32 {
  match selection {
    ListSelection::Smart(smart) =>
      match smart {
        Today => accent_blue
        Scheduled => accent_red
        All => ink
        Flagged => accent_orange
      }
    ListSelection::Custom(_) => ink
  }
}

///|
fn main_pane(model : ReminderModel) -> @core.Node[ReminderMsg] {
  let visible = visible_reminders(model)
  let remaining = visible.filter(fn(item) { !item.done }).length()
  let rows = visible.map(reminder_row)
  let list_child : @core.Node[ReminderMsg] = if rows.length() == 0 {
    @core.hstack(
      [
        spacerw(),
        @core.vstack(
          [
            @core.text("No Reminders", props=[
              @core.FontSize(18.0),
              @core.Bold(true),
              @core.Color(dim),
            ]),
            @core.text("Add a reminder below.", props=[
              @core.FontSize(13.0),
              @core.Color(faint),
            ]),
          ],
          props=[@core.Gap(6.0), @core.Padding(28.0)],
        ),
        spacerw(),
      ],
      props=[@core.Width(@core.Size::Fill)],
    )
  } else {
    @core.vstack(rows, alignment=@core.HorizontalAlignment::Leading, props=[
      @core.Gap(6.0),
      @core.Width(@core.Size::Fill),
    ]).test_id("reminder.list")
  }
  let title = selected_title(model.selection)
  let header = @core.hstack(
    [
      @core.vstack(
        alignment=@core.HorizontalAlignment::Leading,
        [
          @core.text(title, props=[
            @core.FontSize(28.0),
            @core.Bold(true),
            @core.Color(selected_color(model.selection)),
          ])
          .test_id("reminder.list.title")
          .with_prop(@core.Prop::SemanticRole("header")),
          @core.text(remaining.to_string() + " remaining", props=[
            @core.FontSize(12.0),
            @core.Color(faint),
          ]),
        ],
        props=[@core.Gap(2.0)],
      ),
      spacerw(),
    ],
    props=[@core.Width(@core.Size::Fill)],
  )
  let add_button = semantic_button(
    @core.zstack(
      [
        @core.text("+", props=[
          @core.FontSize(20.0),
          @core.Bold(true),
          @core.Color(accent_blue),
        ]),
      ],
      alignment=@core.Alignment::Center,
      props=[
        @core.Width(@core.Size::Px(34.0)),
        @core.Height(@core.Size::Px(34.0)),
        @core.CornerRadius(17.0),
        @core.Background(@core.argb(22, 0, 122, 255)),
      ],
    )
    .on_click(ReminderMsg::AddReminder)
    .test_id("reminder.composer.add"),
    "Add reminder",
    "Add the entered reminder",
  )
  let composer = @core.hstack(
    [
      app_input(
        model.draft,
        fn(text) { ReminderMsg::EditDraft(text) },
        placeholder="New Reminder",
        on_submit=Some(ReminderMsg::AddReminder),
        key="composer",
      ).test_id("reminder.composer.input"),
      add_button,
    ],
    alignment=@core.VerticalAlignment::Center,
    spacing=8.0,
    props=[@core.Width(@core.Size::Fill)],
  ).test_id("reminder.composer")
  @core.vstack(
    alignment=@core.HorizontalAlignment::Leading,
    [
      header,
      @core.scroll(
        @core.vstack(
          [list_child],
          alignment=@core.HorizontalAlignment::Leading,
          props=[@core.Width(@core.Size::Fill)],
        ),
        key="reminders",
        props=[@core.Width(@core.Size::Fill), @core.Height(@core.Size::Fill)],
      ).test_id("reminder.items"),
      composer,
    ],
    props=[
      @core.Width(@core.Size::Fill),
      @core.Height(@core.Size::Fill),
      @core.Gap(14.0),
      @core.Padding(24.0),
      @core.Background(white),
    ],
  ).test_id("reminder.main")
}

///|
pub fn reminder_view(model : ReminderModel) -> Array[@core.Node[ReminderMsg]] {
  [
    @core.hstack(
      [
        sidebar(model),
        @core.Node::new(@core.Kind::Column, props=[
          @core.Width(@core.Size::Px(1.0)),
          @core.Height(@core.Size::Fill),
          @core.Background(@core.rgb(210, 210, 214)),
        ]),
        main_pane(model),
      ],
      props=[
        @core.Width(@core.Size::Fill),
        @core.Height(@core.Size::Fill),
        @core.Background(white),
      ],
    ).test_id("reminder.root"),
  ]
}
