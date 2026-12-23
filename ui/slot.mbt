///|
/// Compose-style first-class Slot API for `Button`, `Row`, `Menu`, and `Table` cells.
///
/// Every slot preserves the underlying semantic item (`label`, `title`,
/// `actions`, `cells`) so `UiSession`, `dengui inspect`, and screen readers
/// remain 100% discoverable while native hosts render the custom passive
/// `UiNode` subtree.

///|
/// Validated passive `UiNode` subtree attached as a first-class slot on a
/// `UiButton`, `UiItem::Row`, `UiItem::Menu`, or `UiTableRow` cell.
#derive(Eq, Debug)
pub struct UiSlot {
  priv tree : NodeSpec
}

///|
/// Validate and flatten a passive `UiNode` into a `UiSlot`.
/// Returns `None` if the subtree contains interactive controls, gestures, or
/// exceeds passive slot bounds.
pub fn ui_slot(content : UiNode) -> UiSlot? {
  let tree = content.flatten_passive()
  guard tree.valid_passive() else { return None }
  Some({ tree, })
}

///|
/// Validate and flatten a `UiNode` into an interactive `UiSlot` (for `TableCell` slots).
/// Allows `on_tap` and `context_menu` modifiers in addition to passive layout/visual nodes.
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
/// Attach a custom passive `UiNode` slot to this `UiButton`.
pub fn UiButton::with_content(self : UiButton, content : UiNode) -> UiButton {
  match ui_slot(content) {
    Some(slot) => { ..self, content: Some(slot) }
    None => self
  }
}

///|
/// Attach a custom passive `UiNode` slot to a specific 0-based `col_index` cell
/// on this `UiTableRow`. The row's `UiText` cell value remains the semantic and
/// accessibility fallback.
pub fn UiTableRow::with_cell_content(
  self : UiTableRow,
  col_index : Int,
  content : UiNode,
) -> UiTableRow {
  guard col_index >= 0 else { return self }
  guard ui_slot(content) is Some(slot) else { return self }
  let next = self.cell_contents.copy()
  next[col_index] = slot
  { ..self, cell_contents: next }
}

///|
/// Attach an interactive `UiNode` slot (allowing `on_tap` and `context_menu`)
/// to a specific 0-based `col_index` cell on this `UiTableRow`.
pub fn UiTableRow::with_interactive_cell_content(
  self : UiTableRow,
  col_index : Int,
  content : UiNode,
) -> UiTableRow {
  guard col_index >= 0 else { return self }
  guard ui_interactive_slot(content) is Some(slot) else { return self }
  let next = self.cell_contents.copy()
  next[col_index] = slot
  { ..self, cell_contents: next }
}

///|
/// Build a `UiNode` interactive `Button` whose visible content is a custom
/// passive `UiNode` subtree, while `label` stays semantic/accessible.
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
/// Build a `UiNode` semantic `Row` (tappable or informational) whose visible
/// content is a custom passive `UiNode` subtree.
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
/// Build a `UiNode` semantic `Menu` whose trigger surface is a custom passive
/// `UiNode` subtree while `title` and `actions` remain natively accessible.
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
