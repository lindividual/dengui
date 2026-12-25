///|

///|
#derive(Eq, Debug)
struct UiSlot {
  tree : NodeSpec
}

///|
pub fn ui_slot(content : UiNode) -> UiSlot? {
  let tree = content.flatten_passive()
  guard tree.valid_passive() else { return None }
  Some({ tree, })
}

///|
pub fn ui_interactive_slot(content : UiNode) -> UiSlot? {
  let tree = content.flatten_passive()
  guard tree.valid_passive(allow_interactive_slot=true) else { return None }
  Some({ tree, })
}

///|
fn opt_slot_from_node(content : UiNode?) -> UiSlot? {
  match content {
    Some(n) => ui_slot(n)
    None => None
  }
}

///|
fn UiSlot::to_json_value(self : UiSlot) -> Json {
  Json(self.tree)
}

///|
fn UiSlot::from_json_value(json : Json) -> Result[UiSlot, String] {
  let tree = match read_tree(json) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  guard tree.valid_passive() else { return Err("invalid passive slot tree") }
  Ok({ tree, })
}

///|
fn UiSlot::from_json_value_interactive(json : Json) -> Result[UiSlot, String] {
  let tree = match read_tree(json) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  guard tree.valid_passive(allow_interactive_slot=true) else {
    return Err("invalid interactive slot tree")
  }
  Ok({ tree, })
}

///|
pub fn UiButton::with_content(self : UiButton, content : UiNode) -> UiButton {
  match ui_slot(content) {
    Some(slot) => { ..self, content: Some(slot), }
    None => self
  }
}

///|
pub fn UiTableRow::with_cell_content(
  self : UiTableRow,
  col_index : Int32,
  content : UiNode,
) -> UiTableRow {
  guard col_index >= 0 else { return self }
  guard ui_slot(content) is Some(slot) else { return self }
  let next = self.cell_contents.copy()
  next[col_index] = slot
  { ..self, cell_contents: next, }
}

///|
pub fn UiTableRow::with_interactive_cell_content(
  self : UiTableRow,
  col_index : Int32,
  content : UiNode,
) -> UiTableRow {
  guard col_index >= 0 else { return self }
  guard ui_interactive_slot(content) is Some(slot) else { return self }
  let next = self.cell_contents.copy()
  next[col_index] = slot
  { ..self, cell_contents: next, }
}

///|
pub fn button_slot(
  id : String,
  label : UiText,
  action : UiAction,
  content : UiNode,
  icon~ : UiIcon? = None,
  role~ : UiButtonRole = Secondary,
  disabled~ : Bool = false,
  style~ : UiControlStyle = Plain,
) -> UiNode {
  item(Button(ui_button(id, label, action, icon~, role~, disabled~)))
  .style(style)
  .content(_ => content)
}

///|
pub fn row_slot(
  id : String,
  title : UiText,
  content : UiNode,
  subtitle? : UiText,
  value? : UiText,
  icon? : UiIcon,
  tone~ : UiTone = Default,
  accessory~ : UiAccessory = Empty,
  disabled~ : Bool = false,
  action? : UiAction,
  actions~ : Array[UiButton] = [],
  style~ : UiControlStyle = Plain,
) -> UiNode {
  item(
    ui_row(
      id,
      title,
      subtitle?,
      value?,
      icon?,
      tone~,
      accessory~,
      disabled~,
      action?,
      actions~,
    ),
  )
  .style(style)
  .content(_ => content)
}

///|
pub fn menu_slot(
  id : String,
  title : UiText,
  actions : Array[UiButton],
  trigger : UiNode,
  icon? : UiIcon,
  disabled~ : Bool = false,
  style~ : UiControlStyle = Plain,
) -> UiNode {
  item(menu(id, title, actions, icon?, disabled~))
  .style(style)
  .content(_ => trigger)
}
