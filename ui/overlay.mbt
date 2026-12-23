///|
/// Sheet presentation style for `UiLayout::present_sheet` / `present_fullscreen`.
/// Maps to native `.sheet` / `.fullScreenCover` (Apple), `ModalBottomSheet` /
/// full-screen `Dialog` (Android), and `data-placement` dialog modes (Web).
#derive(Eq, Debug)
pub(all) enum UiSheetPlacement {
  Modal
  Bottom
  Fullscreen
}

///|
fn UiSheetPlacement::to_wire(self : UiSheetPlacement) -> String {
  match self {
    Modal => "modal"
    Bottom => "bottom"
    Fullscreen => "fullscreen"
  }
}

///|
fn UiSheetPlacement::from_wire(s : String) -> UiSheetPlacement? {
  match s {
    "modal" => Some(Modal)
    "bottom" => Some(Bottom)
    "fullscreen" => Some(Fullscreen)
    _ => None
  }
}

///|
/// One pushed page inside a multi-level `UiNavStack`.
#derive(Eq, Debug)
pub(all) struct UiNavEntry {
  id : String
  title : UiText
  sections : Array[UiSection]
}

///|
/// Construct a pushed navigation stack entry (`@ui.ui_nav_entry`).
pub fn ui_nav_entry(
  id : String,
  title : UiText,
  sections : Array[UiSection],
) -> UiNavEntry {
  { id, title, sections: sections.copy() }
}

///|
/// Declarative multi-level navigation stack rendered natively via
/// `NavigationStack(path:)` on Apple, top-of-stack + `BackHandler` on Android,
/// and view stack + back navigation bar on Web.
#derive(Eq, Debug)
pub(all) struct UiNavStack {
  entries : Array[UiNavEntry]
  on_pop : UiAction
}

///|
/// Construct a multi-level navigation stack (`@ui.ui_nav_stack`).
pub fn ui_nav_stack(
  entries : Array[UiNavEntry],
  on_pop~ : UiAction,
) -> UiNavStack {
  { entries: entries.copy(), on_pop }
}

///|
/// Preferred edge for an anchored `UiPopover`.
#derive(Eq, Debug)
pub(all) enum UiPopoverEdge {
  Top
  Bottom
  Leading
  Trailing
}

///|
fn UiPopoverEdge::to_wire(self : UiPopoverEdge) -> String {
  match self {
    Top => "top"
    Bottom => "bottom"
    Leading => "leading"
    Trailing => "trailing"
  }
}

///|
fn UiPopoverEdge::from_wire(s : String) -> UiPopoverEdge? {
  match s {
    "top" => Some(Top)
    "bottom" => Some(Bottom)
    "leading" => Some(Leading)
    "trailing" => Some(Trailing)
    _ => None
  }
}

///|
/// Anchored popover overlay bound to any node/control `anchor_id`.
#derive(Eq, Debug)
pub(all) struct UiPopover {
  id : String
  anchor_id : String
  edge : UiPopoverEdge
  sections : Array[UiSection]
  on_dismiss : UiAction
}

///|
/// Construct an anchored popover (`@ui.ui_popover`).
pub fn ui_popover(
  id : String,
  anchor_id : String,
  sections : Array[UiSection],
  on_dismiss~ : UiAction,
  edge~ : UiPopoverEdge = Bottom,
) -> UiPopover {
  { id, anchor_id, edge, sections: sections.copy(), on_dismiss }
}

///|
pub fn UiNavEntry::to_json_value(self : UiNavEntry) -> Json {
  Json::object({
    "id": Json::string(self.id),
    "title": self.title.to_json_value(),
    "sections": Json::array(self.sections.map(UiSection::to_json_value)),
  })
}

///|
pub fn UiNavEntry::from_json_value(value : Json) -> Result[UiNavEntry, String] {
  guard value is Object(obj) else { return Err("expected nav_entry object") }
  guard obj.get("id") is Some(String(id)) && !id.trim().is_empty() else {
    return Err("invalid nav_entry id")
  }
  guard obj.get("title") is Some(raw_title) else {
    return Err("missing nav_entry title")
  }
  let title = match UiText::from_json_value(raw_title) {
    Ok(t) => t
    Err(msg) => return Err("invalid nav_entry title: " + msg)
  }
  guard obj.get("sections") is Some(Array(raw_secs)) else {
    return Err("invalid nav_entry sections")
  }
  let sections : Array[UiSection] = []
  for raw_sec in raw_secs {
    match UiSection::from_json_value(raw_sec) {
      Ok(sec) => sections.push(sec)
      Err(msg) => return Err("invalid nav_entry section: " + msg)
    }
  }
  Ok({ id, title, sections })
}

///|
pub fn UiNavStack::to_json_value(self : UiNavStack) -> Json {
  Json::object({
    "entries": Json::array(self.entries.map(UiNavEntry::to_json_value)),
    "on_pop": self.on_pop.to_json_value(),
  })
}

///|
pub fn UiNavStack::from_json_value(value : Json) -> Result[UiNavStack, String] {
  guard value is Object(obj) else { return Err("expected nav_stack object") }
  guard obj.get("entries") is Some(Array(raw_entries)) else {
    return Err("invalid nav_stack entries")
  }
  guard obj.get("on_pop") is Some(raw_pop) else {
    return Err("missing nav_stack on_pop")
  }
  let on_pop = match UiAction::from_json_value(raw_pop) {
    Ok(a) => a
    Err(msg) => return Err("invalid nav_stack on_pop: " + msg)
  }
  let entries : Array[UiNavEntry] = []
  let seen : Map[String, Bool] = Map([])
  for raw in raw_entries {
    match UiNavEntry::from_json_value(raw) {
      Ok(entry) => {
        if seen.contains(entry.id) {
          return Err("duplicate nav_stack entry id: " + entry.id)
        }
        seen[entry.id] = true
        entries.push(entry)
      }
      Err(msg) => return Err(msg)
    }
  }
  Ok({ entries, on_pop })
}

///|
pub fn UiPopover::to_json_value(self : UiPopover) -> Json {
  Json::object({
    "id": Json::string(self.id),
    "anchor_id": Json::string(self.anchor_id),
    "edge": Json::string(self.edge.to_wire()),
    "sections": Json::array(self.sections.map(UiSection::to_json_value)),
    "on_dismiss": self.on_dismiss.to_json_value(),
  })
}

///|
pub fn UiPopover::from_json_value(value : Json) -> Result[UiPopover, String] {
  guard value is Object(obj) else { return Err("expected popover object") }
  guard obj.get("id") is Some(String(id)) && !id.trim().is_empty() else {
    return Err("invalid popover id")
  }
  guard obj.get("anchor_id") is Some(String(anchor_id)) &&
    !anchor_id.trim().is_empty() else {
    return Err("invalid popover anchor_id")
  }
  let edge = match obj.get("edge") {
    None => UiPopoverEdge::Bottom
    Some(String(s)) =>
      match UiPopoverEdge::from_wire(s) {
        Some(e) => e
        None => return Err("invalid popover edge: " + s)
      }
    Some(_) => return Err("invalid popover edge")
  }
  guard obj.get("sections") is Some(Array(raw_secs)) else {
    return Err("invalid popover sections")
  }
  let sections : Array[UiSection] = []
  for raw_sec in raw_secs {
    match UiSection::from_json_value(raw_sec) {
      Ok(sec) => sections.push(sec)
      Err(msg) => return Err("invalid popover section: " + msg)
    }
  }
  guard obj.get("on_dismiss") is Some(raw_dismiss) else {
    return Err("missing popover on_dismiss")
  }
  let on_dismiss = match UiAction::from_json_value(raw_dismiss) {
    Ok(a) => a
    Err(msg) => return Err("invalid popover on_dismiss: " + msg)
  }
  Ok({ id, anchor_id, edge, sections, on_dismiss })
}

///|
fn write_ui_nav_stack(buf : StringBuilder, stack : UiNavStack) -> Unit {
  buf.write_string("{\"entries\":[")
  for i, entry in stack.entries {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string("{\"id\":")
    write_json_string(buf, entry.id)
    buf.write_string(",\"title\":")
    write_ui_text(buf, entry.title)
    buf.write_string(",\"sections\":")
    write_ui_sections(buf, entry.sections)
    buf.write_char('}')
  }
  buf.write_string("],\"on_pop\":")
  write_ui_action(buf, stack.on_pop)
  buf.write_char('}')
}

///|
fn write_ui_popover(buf : StringBuilder, pop : UiPopover) -> Unit {
  buf.write_string("{\"id\":")
  write_json_string(buf, pop.id)
  buf.write_string(",\"anchor_id\":")
  write_json_string(buf, pop.anchor_id)
  buf.write_string(",\"edge\":")
  write_json_string(buf, pop.edge.to_wire())
  buf.write_string(",\"sections\":")
  write_ui_sections(buf, pop.sections)
  buf.write_string(",\"on_dismiss\":")
  write_ui_action(buf, pop.on_dismiss)
  buf.write_char('}')
}
