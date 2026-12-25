///|
/// Native text input variants.
#derive(Eq, Debug)
pub(all) enum InputKind {
  Plain
  Multiline
  Password
  Email
  Number
  Search
}

///|
pub fn InputKind::to_wire_string(self : InputKind) -> String {
  match self {
    Plain => "plain"
    Multiline => "multiline"
    Password => "password"
    Email => "email"
    Number => "number"
    Search => "search"
  }
}

///|
/// Unified orthogonal primitive kinds for the v3 declarative tree.
///
/// Higher-level widgets (Toast, Banner, Card, DataTable, Chart, SearchPicker,
/// Progress) are composed in pure MoonBit on top of these primitives.
#derive(Eq, Debug)
pub(all) enum NodeKind {
  Column
  Row
  Overlay
  Wrap
  Text(String)
  Button(String, String, Bool)
  Input(String, String, String, InputKind, Bool, String)
  Scroll(Bool)
  VirtualList(Bool, Double, Int32)
  Image(String, String)
  Path(String, String, Double)
  Modal(Bool, String)
  CustomSlot(String, String)
  Slider(Double, Double, Double, String, Bool)
}

///|
/// Discriminant tag used by the retained differ to decide whether a host node
/// can be updated in place (`UpdateProps`) or must be replaced (`Remove`+`Mount`).
pub fn NodeKind::tag(self : NodeKind) -> String {
  match self {
    Column => "column"
    Row => "row"
    Overlay => "overlay"
    Wrap => "wrap"
    Text(_) => "text"
    Button(_, _, _) => "button"
    Input(_, _, _, _, _, _) => "input"
    Scroll(_) => "scroll"
    VirtualList(_, _, _) => "virtual_list"
    Image(_, _) => "image"
    Path(_, _, _) => "path"
    Modal(_, _) => "modal"
    CustomSlot(_, _) => "custom_slot"
    Slider(_, _, _, _, _) => "slider"
  }
}

///|
pub fn NodeKind::to_json(self : NodeKind) -> @json.Json {
  match self {
    Column => @json.Json::object({ "kind": @json.Json::string("column") })
    Row => @json.Json::object({ "kind": @json.Json::string("row") })
    Overlay => @json.Json::object({ "kind": @json.Json::string("overlay") })
    Wrap => @json.Json::object({ "kind": @json.Json::string("wrap") })
    Text(content) =>
      @json.Json::object({
        "kind": @json.Json::string("text"),
        "text": @json.Json::string(content),
      })
    Button(label, action, disabled) =>
      @json.Json::object({
        "kind": @json.Json::string("button"),
        "label": @json.Json::string(label),
        "action": @json.Json::string(action),
        "disabled": @json.Json::boolean(disabled),
      })
    Input(value, placeholder, action, input_kind, disabled, on_submit) => {
      let obj : Map[String, @json.Json] = Map([])
      obj["kind"] = @json.Json::string("input")
      obj["value"] = @json.Json::string(value)
      obj["placeholder"] = @json.Json::string(placeholder)
      obj["action"] = @json.Json::string(action)
      obj["input_kind"] = @json.Json::string(input_kind.to_wire_string())
      obj["disabled"] = @json.Json::boolean(disabled)
      if on_submit != "" {
        obj["on_submit"] = @json.Json::string(on_submit)
      }
      @json.Json::object(obj)
    }
    Scroll(horizontal) =>
      @json.Json::object({
        "kind": @json.Json::string("scroll"),
        "horizontal": @json.Json::boolean(horizontal),
      })
    VirtualList(horizontal, item_extent, overscan) =>
      @json.Json::object({
        "kind": @json.Json::string("virtual_list"),
        "horizontal": @json.Json::boolean(horizontal),
        "item_extent": @json.Json::number(item_extent),
        "overscan": @json.Json::number(overscan.to_double()),
      })
    Image(src, alt) =>
      @json.Json::object({
        "kind": @json.Json::string("image"),
        "src": @json.Json::string(src),
        "alt": @json.Json::string(alt),
      })
    Path(d, color, stroke_width) =>
      @json.Json::object({
        "kind": @json.Json::string("path"),
        "d": @json.Json::string(d),
        "color": @json.Json::string(color),
        "stroke_width": @json.Json::number(stroke_width),
      })
    Modal(open, on_dismiss) =>
      @json.Json::object({
        "kind": @json.Json::string("modal"),
        "open": @json.Json::boolean(open),
        "on_dismiss": @json.Json::string(on_dismiss),
      })
    CustomSlot(slot_kind, slice_key) =>
      @json.Json::object({
        "kind": @json.Json::string("custom_slot"),
        "slot_kind": @json.Json::string(slot_kind),
        "slice_key": @json.Json::string(slice_key),
      })
    Slider(value, min, max, action, disabled) =>
      @json.Json::object({
        "kind": @json.Json::string("slider"),
        "value": @json.Json::number(value),
        "min": @json.Json::number(min),
        "max": @json.Json::number(max),
        "action": @json.Json::string(action),
        "disabled": @json.Json::boolean(disabled),
      })
  }
}

///|
/// Pure declarative UI node returned by `view(model, env) -> Node`.
///
/// - `key`: explicit reconciliation identity for dynamic siblings.
/// - `memo_hash`: optional Rune-style version/dependency hash enabling O(1)
///   early-cutoff skipping during retained-tree diffing.
#derive(Eq, Debug)
pub(all) struct Node {
  key : String?
  memo_hash : Int64?
  kind : NodeKind
  modifiers : Array[Modifier]
  children : Array[Node]
}

///|
pub fn Node::new(
  kind : NodeKind,
  key? : String,
  memo_hash? : Int64,
  modifiers~ : Array[Modifier] = [],
  children~ : Array[Node] = [],
) -> Node {
  { key, memo_hash, kind, modifiers, children, }
}

///|
pub fn Node::with_key(self : Node, key : String) -> Node {
  { ..self, key: Some(key), }
}

///|
pub fn Node::with_memo(self : Node, hash : Int64) -> Node {
  { ..self, memo_hash: Some(hash), }
}

///|
pub fn Node::to_json(self : Node) -> @json.Json {
  let obj : Map[String, @json.Json] = Map([])
  obj["spec"] = self.kind.to_json()
  match self.key {
    Some(k) => obj["key"] = @json.Json::string(k)
    None => ()
  }
  if !self.modifiers.is_empty() {
    obj["modifiers"] = encode_modifiers(self.modifiers)
  }
  if !self.children.is_empty() {
    obj["children"] = @json.Json::array(self.children.map(Node::to_json))
  }
  @json.Json::object(obj)
}

///|
pub fn column(
  key? : String,
  modifiers~ : Array[Modifier] = [],
  children~ : Array[Node] = [],
) -> Node {
  Node::new(NodeKind::Column, key?, modifiers~, children~)
}

///|
pub fn row(
  key? : String,
  modifiers~ : Array[Modifier] = [],
  children~ : Array[Node] = [],
) -> Node {
  Node::new(NodeKind::Row, key?, modifiers~, children~)
}

///|
pub fn overlay(
  key? : String,
  modifiers~ : Array[Modifier] = [],
  children~ : Array[Node] = [],
) -> Node {
  Node::new(NodeKind::Overlay, key?, modifiers~, children~)
}

///|
pub fn wrap(
  key? : String,
  modifiers~ : Array[Modifier] = [],
  children~ : Array[Node] = [],
) -> Node {
  Node::new(NodeKind::Wrap, key?, modifiers~, children~)
}

///|
pub fn text(
  content : String,
  key? : String,
  modifiers~ : Array[Modifier] = [],
) -> Node {
  Node::new(NodeKind::Text(content), key?, modifiers~)
}

///|
pub fn button(
  label : String,
  action~ : String,
  disabled~ : Bool = false,
  key? : String,
  modifiers~ : Array[Modifier] = [],
) -> Node {
  Node::new(NodeKind::Button(label, action, disabled), key?, modifiers~)
}

///|
pub fn input(
  value : String,
  action~ : String,
  placeholder~ : String = "",
  input_kind~ : InputKind = InputKind::Plain,
  disabled~ : Bool = false,
  on_submit~ : String = "",
  key? : String,
  modifiers~ : Array[Modifier] = [],
) -> Node {
  Node::new(
    NodeKind::Input(
      value, placeholder, action, input_kind, disabled, on_submit,
    ),
    key?,
    modifiers~,
  )
}

///|
pub fn scroll(
  horizontal~ : Bool = false,
  key? : String,
  modifiers~ : Array[Modifier] = [],
  children~ : Array[Node] = [],
) -> Node {
  Node::new(NodeKind::Scroll(horizontal), key?, modifiers~, children~)
}

///|
pub fn virtual_list(
  item_extent~ : Double = 48.0,
  horizontal~ : Bool = false,
  overscan~ : Int32 = 4,
  key? : String,
  modifiers~ : Array[Modifier] = [],
  children~ : Array[Node] = [],
) -> Node {
  let safe_extent = if item_extent > 0.0 { item_extent } else { 48.0 }
  let safe_overscan = if overscan >= 0 { overscan } else { 0 }
  Node::new(
    NodeKind::VirtualList(horizontal, safe_extent, safe_overscan),
    key?,
    modifiers~,
    children~,
  )
}

///|
pub fn image(
  src : String,
  alt~ : String = "",
  key? : String,
  modifiers~ : Array[Modifier] = [],
) -> Node {
  Node::new(NodeKind::Image(src, alt), key?, modifiers~)
}

///|
pub fn path(
  d : String,
  color~ : String = "currentColor",
  stroke_width~ : Double = 1.5,
  key? : String,
  modifiers~ : Array[Modifier] = [],
) -> Node {
  Node::new(NodeKind::Path(d, color, stroke_width), key?, modifiers~)
}

///|
pub fn modal(
  open : Bool,
  on_dismiss~ : String,
  key? : String,
  modifiers~ : Array[Modifier] = [],
  children~ : Array[Node] = [],
) -> Node {
  Node::new(NodeKind::Modal(open, on_dismiss), key?, modifiers~, children~)
}

///|
pub fn custom_slot(
  slot_kind : String,
  slice_key~ : String,
  key? : String,
  modifiers~ : Array[Modifier] = [],
) -> Node {
  Node::new(NodeKind::CustomSlot(slot_kind, slice_key), key?, modifiers~)
}

///|
pub fn slider(
  value : Double,
  min~ : Double = 0.0,
  max~ : Double = 1.0,
  action~ : String,
  disabled~ : Bool = false,
  key? : String,
  modifiers~ : Array[Modifier] = [],
) -> Node {
  Node::new(
    NodeKind::Slider(value, min, max, action, disabled),
    key?,
    modifiers~,
  )
}

///|
/// Minimal 5-op Wire v3 incremental protocol.
///
/// - `Mount(id, parent, index, kind, modifiers)`: allocate and insert a node.
/// - `UpdateProps(id, kind, modifiers)`: patch props/modifiers in place.
/// - `Move(id, parent, index)`: move an existing node to its final child index.
/// - `Remove(id)`: detach and release a node and its entire subtree.
/// - `Reset(root)`: self-healing full-tree replacement fallback.
#derive(Eq, Debug)
pub(all) enum TreeOp {
  Mount(Int32, Int32, Int32, NodeKind, Array[Modifier])
  UpdateProps(Int32, NodeKind, Array[Modifier])
  Move(Int32, Int32, Int32)
  Remove(Int32)
  Reset(Node)
}

///|
fn node_id_json(id : Int32) -> @json.Json {
  @json.Json::number(id.to_double())
}

///|
pub fn TreeOp::to_json(self : TreeOp) -> @json.Json {
  match self {
    Mount(id, parent, index, kind, modifiers) => {
      let obj : Map[String, @json.Json] = Map([])
      obj["op"] = @json.Json::string("mount")
      obj["id"] = node_id_json(id)
      obj["parent"] = node_id_json(parent)
      obj["index"] = node_id_json(index)
      obj["spec"] = kind.to_json()
      if !modifiers.is_empty() {
        obj["modifiers"] = encode_modifiers(modifiers)
      }
      @json.Json::object(obj)
    }
    UpdateProps(id, kind, modifiers) => {
      let obj : Map[String, @json.Json] = Map([])
      obj["op"] = @json.Json::string("update_props")
      obj["id"] = node_id_json(id)
      obj["spec"] = kind.to_json()
      obj["modifiers"] = encode_modifiers(modifiers)
      @json.Json::object(obj)
    }
    Move(id, parent, index) =>
      @json.Json::object({
        "op": @json.Json::string("move"),
        "id": node_id_json(id),
        "parent": node_id_json(parent),
        "index": node_id_json(index),
      })
    Remove(id) =>
      @json.Json::object({
        "op": @json.Json::string("remove"),
        "id": node_id_json(id),
      })
    Reset(root) =>
      @json.Json::object({
        "op": @json.Json::string("reset"),
        "root": root.to_json(),
      })
  }
}

///|
pub fn encode_tree_ops(ops : Array[TreeOp]) -> @json.Json {
  @json.Json::array(ops.map(TreeOp::to_json))
}

///|
/// Encode a complete Wire v3 transaction message envelope.
pub fn encode_wire_message(rev : Int32, ops : Array[TreeOp]) -> @json.Json {
  @json.Json::object({
    "version": @json.Json::number(3.0),
    "rev": @json.Json::number(rev.to_double()),
    "ops": encode_tree_ops(ops),
  })
}
