///|
/// Todos: the framework's productivity-shaped proof. Controlled text
/// input, a keyed list that shrinks as well as grows (deletion — the
/// reconciler case chat never exercises), click handlers on plain
/// nodes rather than buttons, and filter tabs with ephemeral selection.

///|
#derive(Eq)
pub(all) enum Filter {
  All
  Active
  Done
}

///|
pub(all) struct TodoItem {
  id : Int32
  title : String
  done : Bool
}

///|
pub(all) struct TodoModel {
  items : Array[TodoItem]
  draft : String
  filter : Filter
  mut next_id : Int32
}

///|
pub(all) enum TodoMsg {
  EditDraft(String)
  Add
  AddHostItem(String)
  Toggle(Int32)
  Delete(Int32)
  SetFilter(Filter)
}

///|
pub fn TodoModel::new() -> TodoModel {
  {
    items: [
      { id: 1, title: "Read the framework docs", done: true, },
      { id: 2, title: "Build something with dengui", done: false, },
      { id: 3, title: "Ship it", done: false, },
    ],
    draft: "",
    filter: All,
    next_id: 4,
  }
}

///|
pub fn todo_update(msg : TodoMsg, model : TodoModel) -> TodoModel {
  match msg {
    EditDraft(s) => { ..model, draft: s, }
    Add => {
      let title = model.draft.trim().to_owned()
      if title == "" {
        return model
      }
      let items = model.items
      items.push({ id: model.next_id, title, done: false, })
      { items, draft: "", filter: model.filter, next_id: model.next_id + 1, }
    }
    AddHostItem(title) => {
      let title = title.trim().to_owned()
      if title == "" {
        return model
      }
      let items = model.items
      items.push({ id: model.next_id, title, done: false, })
      { items, draft: model.draft, filter: model.filter, next_id: model.next_id + 1, }
    }
    Toggle(id) => {
      let items = model.items.map(fn(it) {
        if it.id == id {
          { ..it, done: !it.done, }
        } else {
          it
        }
      })
      { ..model, items, }
    }
    Delete(id) => {
      let items = model.items.filter(fn(it) { it.id != id })
      { ..model, items, }
    }
    SetFilter(f) => { ..model, filter: f, }
  }
}

// ---------------------------------------------------------------------------
// view

///|
let accent : UInt32 = @core.rgb(88, 86, 214) // iOS system indigo

///|
let ink : UInt32 = @core.rgb(28, 28, 30)

///|
let dim : UInt32 = @core.rgb(142, 142, 147)

///|
let paper : UInt32 = @core.rgb(242, 242, 247)

///|
fn spacerw() -> @core.Node[TodoMsg] {
  @core.Node::new(@core.Kind::Spacer, props=[@core.Width(@core.Size::Fill)])
}

///|
fn filter_tab(
  label : String,
  f : Filter,
  current : Filter,
) -> @core.Node[TodoMsg] {
  let active = f == current
  let color = if active { accent } else { dim }
  @core.Node::new(
    @core.Kind::Column,
    props=[
      @core.Background(
        if active {
          @core.argb(28, 88, 86, 214)
        } else {
          @core.argb(0, 0, 0, 0)
        },
      ),
      @core.CornerRadius(8.0),
    ],
    children=[
      @core.text(label, props=[
        @core.FontSize(13.0),
        @core.Bold(active),
        @core.Color(color),
        @core.Padding(6.0),
      ]),
    ],
    on=[(@core.Event::Click, @core.Handler::Simple(TodoMsg::SetFilter(f)))],
  ).test_id("todo.filter." + label)
}

///|
fn suggestion_chip(title : String) -> @core.Node[TodoMsg] {
  @core.Node::new(
    @core.Kind::Column,
    props=[
      @core.Height(@core.Size::Px(30.0)),
      @core.PaddingLeading(12.0),
      @core.PaddingTrailing(12.0),
      @core.Background(@core.rgb(229, 229, 234)),
      @core.CornerRadius(15.0),
    ],
    children=[
      @core.text(title, props=[
        @core.FontSize(13.0),
        @core.Color(ink),
      ]),
    ],
    on=[
      (@core.Event::Click, @core.Handler::Simple(TodoMsg::AddHostItem(title))),
    ],
  ).test_id("todo.suggestion." + title.replace(old=" ", new="-"))
}

///|
fn suggestions_row() -> @core.Node[TodoMsg] {
  let suggestions = [
    "buy milk", "call mom", "read 20 pages", "book tickets", "water plants",
    "clean desk", "plan weekend", "pay rent", "stretch", "inbox zero",
  ]
  @core.scroll(
    @core.row(suggestions.map(suggestion_chip), props=[@core.Gap(8.0)]),
    key="suggestions",
    axis=@core.ScrollAxis::Horizontal,
    props=[
      @core.Width(@core.Size::Fill),
      @core.Height(@core.Size::Px(34.0)),
    ],
  ).test_id("todo.suggestions")
}

///|
fn item_row(it : TodoItem) -> @core.Node[TodoMsg] {
  // the checkbox: a circle that fills when done. Shape carries the
  // state, not color alone — the check glyph is the second channel
  let toggle_on : Array[(@core.Event, @core.Handler[TodoMsg])] = [
    (@core.Event::Click, @core.Handler::Simple(TodoMsg::Toggle(it.id))),
  ]
  let check = if it.done {
    @core.Node::new(
      @core.Kind::Overlay,
      props=[
        @core.Width(@core.Size::Px(22.0)),
        @core.Height(@core.Size::Px(22.0)),
        @core.Background(accent),
        @core.CornerRadius(11.0),
        @core.ZStackAlignment(@core.Alignment::Center),
      ],
      children=[
        @core.text("✓", props=[
          @core.FontSize(13.0),
          @core.Bold(true),
          @core.Color(@core.rgb(255, 255, 255)),
          // Optical centering: the glyph's font metrics sit slightly low in
          // the circular badge. Offset moves paint and hit-testing without
          // changing the 22px layout footprint.
          @core.Offset(0.0, -1.0),
        ]).test_id("todo.item." + it.id.to_string() + ".checkmark"),
      ],
      on=toggle_on,
    ).test_id("todo.item." + it.id.to_string() + ".toggle")
  } else {
    // The ring is two centered circles in an overlay rather than padding
    // arithmetic: a slightly larger gray circle with a white circle inlaid.
    @core.Node::new(
      @core.Kind::Overlay,
      props=[
        @core.Width(@core.Size::Px(22.0)),
        @core.Height(@core.Size::Px(22.0)),
        @core.Background(@core.rgb(199, 199, 204)),
        @core.CornerRadius(11.0),
        @core.ZStackAlignment(@core.Alignment::Center),
      ],
      children=[
        @core.Node::new(@core.Kind::Column, props=[
          @core.Width(@core.Size::Px(18.0)),
          @core.Height(@core.Size::Px(18.0)),
          @core.Background(@core.rgb(255, 255, 255)),
          @core.CornerRadius(9.0),
        ]).test_id("todo.item." + it.id.to_string() + ".ring.inner"),
      ],
      on=toggle_on,
    ).test_id("todo.item." + it.id.to_string() + ".toggle")
  }
  let title_color = if it.done { dim } else { ink }
  let title = @core.text(it.title, props=[
    @core.FontSize(15.0),
    @core.Color(title_color),
    @core.Width(@core.Size::Fill),
    @core.FrameAlignment(@core.Alignment::Leading),
  ])
  let delete = @core.Node::new(
    @core.Kind::Column,
    children=[
      @core.text("×", props=[
        @core.FontSize(18.0),
        @core.Color(dim),
        @core.Padding(6.0),
      ]),
    ],
    on=[(@core.Event::Click, @core.Handler::Simple(TodoMsg::Delete(it.id)))],
  ).test_id("todo.item." + it.id.to_string() + ".delete")
  @core.row([check, title, delete], props=[
    @core.Width(@core.Size::Fill),
    @core.Gap(10.0),
    @core.Padding(12.0),
    @core.Background(@core.rgb(255, 255, 255)),
    @core.CornerRadius(12.0),
  ]).keyed(it.id.to_string())
}

///|
pub fn todo_view(model : TodoModel) -> Array[@core.Node[TodoMsg]] {
  let visible = model.items.filter(fn(it) {
    match model.filter {
      All => true
      Active => !it.done
      Done => it.done
    }
  })
  let remaining = model.items.filter(fn(it) { !it.done }).length()
  let rows = visible.map(item_row)
  let list_child : @core.Node[TodoMsg] = if rows.length() == 0 {
    let empty_hint = match model.filter {
      All => "nothing here — add your first task below"
      Active => "all done — nothing left to do"
      Done => "nothing finished yet"
    }
    @core.row(
      [
        spacerw(),
        @core.column(
          [
            @core.text("☕", props=[@core.FontSize(34.0)]),
            @core.text(empty_hint, props=[
              @core.FontSize(14.0),
              @core.Color(dim),
            ]),
          ],
          props=[@core.Gap(10.0), @core.Padding(30.0)],
        ),
        spacerw(),
      ],
      props=[@core.Width(@core.Size::Fill)],
    )
  } else {
    @core.column(rows, props=[@core.Gap(8.0), @core.Width(@core.Size::Fill)])
  }
  let header = @core.row(
    [
      @core.text("todos", props=[
        @core.FontSize(28.0),
        @core.Bold(true),
        @core.Color(ink),
      ]),
      spacerw(),
      @core.text(remaining.to_string() + " left", props=[
        @core.FontSize(13.0),
        @core.Color(dim),
      ]),
    ],
    props=[@core.Width(@core.Size::Fill), @core.Padding(2.0)],
  )
  let tabs = @core.row(
    [
      filter_tab("all", All, model.filter),
      filter_tab("active", Active, model.filter),
      filter_tab("done", Done, model.filter),
    ],
    props=[@core.Gap(4.0)],
  )
  let composer = @core.row(
    [
      @core.text_input(
        model.draft,
        fn(s) { TodoMsg::EditDraft(s) },
        on_submit=Some(TodoMsg::Add),
        key="composer",
        props=[
          @core.Placeholder("what needs doing?"),
          @core.Width(@core.Size::Fill),
        ],
      ).test_id("todo.composer.input"),
      @core.button("add", TodoMsg::Add, props=[
        @core.Background(accent),
        @core.CornerRadius(10.0),
      ]).test_id("todo.composer.add"),
    ],
    props=[@core.Width(@core.Size::Fill), @core.Gap(8.0), @core.Padding(2.0)],
  )
  let page = @core.column(
    [
      header,
      tabs,
      if model.draft == "" {
        suggestions_row()
      } else {
        @core.column([], props=[@core.Height(@core.Size::Px(0.0))])
      },
      @core.scroll(
        @core.column([list_child], props=[@core.Width(@core.Size::Fill)]),
        key="todos",
        props=[@core.Height(@core.Size::Fill), @core.Width(@core.Size::Fill)],
      ).test_id("todo.items"),
      composer,
    ],
    props=[
      @core.Width(@core.Size::Fill),
      @core.Height(@core.Size::Fill),
      @core.Gap(12.0),
      @core.Padding(20.0),
      @core.Background(paper),
    ],
  )
  [page]
}
