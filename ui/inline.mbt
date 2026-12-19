///|
/// Embed a semantic screen in a host-owned scrolling surface. The extra
/// metadata names local presentation variants. It cannot replace labels,
/// event payloads, confirmation gates or the order of controls. Older hosts
/// and UiSession can read the unmodified screen in the same value.
///
/// `sections` and `items` are keyed by the corresponding stable identifiers.
/// Sections in `wrap` present their children side by side when they fit.
/// A page with sheets needs the full screen renderer.
///
/// ```mbt check
/// test {
///   let screen = @ui.ui_screen("note", Literal("Note"), [
///     @ui.ui_section("actions", [
///       Button(@ui.ui_button("send", Literal("Send"), @ui.ui_event("send"))),
///     ]),
///   ])
///   let value = screen
///     .inline_content(items={ "send": "primary" }, wrap=["actions"])
///     .unwrap()
///   assert_eq(@ui.UiScreen::from_json_value(value), Ok(screen))
/// }
/// ```
pub fn UiScreen::inline_content(
  self : UiScreen,
  sections~ : Map[String, String] = {},
  items~ : Map[String, String] = {},
  wrap~ : Array[String] = [],
) -> Result[Json, String] {
  if !self.sheets.is_empty() {
    return Err("inline content does not present sheets")
  }
  let errors = audit_safety(self)
  if !errors.is_empty() {
    return Err(errors[0])
  }
  let remaining = items.copy()
  let groups = sections.copy()
  let wrapped : Map[String, Bool] = Map([])
  for key in wrap {
    if wrapped.contains(key) {
      return Err("duplicate wrapping section: " + key)
    }
    wrapped[key] = true
  }
  for section in self.sections {
    groups.remove(section.id)
    wrapped.remove(section.id)
    for item in section.items {
      match item {
        Row(id~, actions~, ..) => {
          remaining.remove(id)
          for b in actions {
            remaining.remove(b.id)
          }
        }
        Toggle(id~, ..)
        | TextField(id~, ..)
        | TextArea(id~, ..)
        | Picker(id~, ..)
        | Slider(id~, ..)
        | SearchPicker(id~, ..)
        | DatePicker(id~, ..) => remaining.remove(id)
        Menu(id~, actions~, ..) => {
          remaining.remove(id)
          for b in actions {
            remaining.remove(b.id)
          }
        }
        Table(id~, rows~, ..) => {
          remaining.remove(id)
          for r in rows {
            if r.action is Some(_) {
              remaining.remove(r.id)
            }
          }
        }
        Graphic(g) => remaining.remove(g.id)
        Banner(b) => remaining.remove(b.id)
        Progress(p) => remaining.remove(p.id)
        Button(b) => remaining.remove(b.id)
        Divider => ()
      }
      if !inline_actions(item) {
        return Err("inline actions require an event and cannot dismiss a sheet")
      }
    }
  }
  for map in [sections, items] {
    for _, value in map {
      if value.trim() == "" || value.length() > 64 {
        return Err("use a short named variant")
      }
    }
  }
  if !remaining.is_empty() || !wrapped.is_empty() || !groups.is_empty() {
    return Err("unknown inline section or item")
  }
  let value = self.to_json_value()
  if value is Object(map) {
    map["inline"] = {
      "sections": Json(sections),
      "items": Json(items),
      "wrap": Json(wrap),
    }
  }
  Ok(value)
}

///|
fn inline_actions(item : UiItem) -> Bool {
  let valid = fn(a : UiAction) {
    !a.dismiss_sheet && a.open_sheet is None && a.event_json is Some(Object(_))
  }
  match item {
    Row(action~, actions~, ..) =>
      (action is None || (action is Some(a) && valid(a))) &&
      actions.iter().all(b => valid(b.action))
    Toggle(action~, ..) => valid(action)
    TextField(on_submit=Some(a), ..) => valid(a)
    Button(b) => valid(b.action)
    Menu(actions~, ..) => actions.iter().all(b => valid(b.action))
    Table(rows~, ..) =>
      rows
      .iter()
      .all(r => r.action is None || (r.action is Some(a) && valid(a)))
    Picker(options~, ..) => options.iter().all(opt => valid(opt.action))
    Banner(b) =>
      b.retry_action is None ||
      (b.retry_action is Some(action) && valid(action))
    _ => true
  }
}
