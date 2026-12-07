///|
/// Shared wire protocol and agent/automation projection.
///
/// The semantic tree is the authority. Canvas backends rasterize it;
/// native backends mirror it; agents inspect and drive the same tree.
/// Keeping this serialization in the core prevents backend-specific
/// protocol drift.

///|
fn horizontal_alignment_json(a : HorizontalAlignment) -> String {
  match a {
    Leading => "leading"
    Center => "center"
    Trailing => "trailing"
  }
}

///|
fn vertical_alignment_json(a : VerticalAlignment) -> String {
  match a {
    Top => "top"
    Center => "center"
    Bottom => "bottom"
  }
}

///|
fn alignment_json(a : Alignment) -> String {
  match a {
    TopLeading => "topLeading"
    Top => "top"
    TopTrailing => "topTrailing"
    Leading => "leading"
    Center => "center"
    Trailing => "trailing"
    BottomLeading => "bottomLeading"
    Bottom => "bottom"
    BottomTrailing => "bottomTrailing"
  }
}

///|
pub fn size_json(s : Size) -> Json {
  match s {
    Auto => { "type": "auto" }
    Px(n) => { "type": "px", "value": n }
    Fill => { "type": "fill" }
  }
}

///|
pub fn prop_json(p : Prop) -> Json {
  match p {
    Width(s) => { "type": "width", "size": size_json(s) }
    Height(s) => { "type": "height", "size": size_json(s) }
    Gap(n) => { "type": "gap", "value": n }
    Padding(n) => { "type": "padding", "value": n }
    FontSize(n) => { "type": "font-size", "value": n }
    Bold(b) => { "type": "bold", "value": b }
    Strikethrough(b) => { "type": "strikethrough", "value": b }
    Color(c) => { "type": "color", "value": c.reinterpret_as_int() }
    Background(c) => { "type": "background", "value": c.reinterpret_as_int() }
    Placeholder(s) => { "type": "placeholder", "value": s }
    Value(s) => { "type": "value", "value": s }
    CornerRadius(n) => { "type": "corner-radius", "value": n }
    BackdropBlur(n) => { "type": "backdrop-blur", "value": n }
    FadeTransition(b) => { "type": "fade-transition", "value": b }
    Focused(b) => { "type": "focused", "value": b }
    AnchorBottom(b) => { "type": "anchor-bottom", "value": b }
    HStackAlignment(a) =>
      { "type": "hstack-alignment", "value": vertical_alignment_json(a) }
    VStackAlignment(a) =>
      { "type": "vstack-alignment", "value": horizontal_alignment_json(a) }
    ZStackAlignment(a) =>
      { "type": "zstack-alignment", "value": alignment_json(a) }
    FrameAlignment(a) =>
      { "type": "frame-alignment", "value": alignment_json(a) }
    TestId(s) => { "type": "test-id", "value": s }
    SemanticRole(s) => { "type": "semantic-role", "value": s }
    AccessibilityLabel(s) => { "type": "accessibility-label", "value": s }
    AccessibilityHint(s) => { "type": "accessibility-hint", "value": s }
    SemanticState(s) => { "type": "semantic-state", "value": s }
  }
}

///|
pub fn props_json(props : Array[Prop]) -> Json {
  Json::array(props.map(prop_json))
}

///|
pub fn kind_name(k : Kind) -> String {
  match k {
    Column => "column"
    Overlay => "overlay"
    Row => "row"
    Scroll => "scroll"
    Text => "text"
    Button => "button"
    TextInput => "text-input"
    Image => "image"
    Spacer => "spacer"
    Custom(name) => "custom:" + name
  }
}

///|
pub fn event_name(e : Event) -> String {
  match e {
    Click => "click"
    Input => "input"
    Submit => "submit"
  }
}

///|
fn on_json(on : Array[(Event, Int32)]) -> Json {
  Json::array(
    on.map(pair => {
      Json::array([
        Json::string(event_name(pair.0)),
        Json::number(pair.1.to_double()),
      ])
    }),
  )
}

///|
pub fn op_json(op : Op) -> Json {
  match op {
    Create(id~, parent~, index~, kind~, key~, props~, text~, on~) =>
      {
        "op": "create",
        "id": id,
        "parent": parent,
        "index": index,
        "kind": kind_name(kind),
        "key": key,
        "props": props_json(props),
        "text": text,
        "on": on_json(on),
      }
    Update(id~, props~, text~, on~) =>
      {
        "op": "update",
        "id": id,
        "props": props_json(props),
        "text": text,
        "on": on_json(on),
      }
    Remove(id~) => { "op": "remove", "id": id }
    Move(id~, parent~, index~) =>
      { "op": "move", "id": id, "parent": parent, "index": index }
  }
}

///|

///|
/// Streaming twins of the Json-tree encoders above. Ops documents are
/// written on every semantic commit; sizes and props dominate the batch,
/// so they stream byte-identical output without the intermediate tree.

///|
fn write_size_json(out : WireWriter, s : Size) -> Unit {
  match s {
    Auto => out.raw("{\"type\":\"auto\"}")
    Px(n) => {
      out.raw("{\"type\":\"px\",\"value\":")
      out.double(n)
      out.chr('}')
    }
    Fill => out.raw("{\"type\":\"fill\"}")
  }
}

///|
fn write_prop_json(out : WireWriter, p : Prop) -> Unit {
  out.chr('{')
  match p {
    Width(s) => {
      out.raw("\"type\":\"width\",\"size\":")
      write_size_json(out, s)
    }
    Height(s) => {
      out.raw("\"type\":\"height\",\"size\":")
      write_size_json(out, s)
    }
    Gap(n) => {
      out.raw("\"type\":\"gap\",\"value\":")
      out.double(n)
    }
    Padding(n) => {
      out.raw("\"type\":\"padding\",\"value\":")
      out.double(n)
    }
    FontSize(n) => {
      out.raw("\"type\":\"font-size\",\"value\":")
      out.double(n)
    }
    Bold(b) => {
      out.raw("\"type\":\"bold\",\"value\":")
      out.boolean(b)
    }
    Strikethrough(b) => {
      out.raw("\"type\":\"strikethrough\",\"value\":")
      out.boolean(b)
    }
    Color(c) => {
      out.raw("\"type\":\"color\",\"value\":")
      out.int(c.reinterpret_as_int())
    }
    Background(c) => {
      out.raw("\"type\":\"background\",\"value\":")
      out.int(c.reinterpret_as_int())
    }
    Placeholder(s) => {
      out.raw("\"type\":\"placeholder\",\"value\":")
      out.json_string(s)
    }
    Value(s) => {
      out.raw("\"type\":\"value\",\"value\":")
      out.json_string(s)
    }
    CornerRadius(n) => {
      out.raw("\"type\":\"corner-radius\",\"value\":")
      out.double(n)
    }
    BackdropBlur(n) => {
      out.raw("\"type\":\"backdrop-blur\",\"value\":")
      out.double(n)
    }
    FadeTransition(b) => {
      out.raw("\"type\":\"fade-transition\",\"value\":")
      out.boolean(b)
    }
    Focused(b) => {
      out.raw("\"type\":\"focused\",\"value\":")
      out.boolean(b)
    }
    AnchorBottom(b) => {
      out.raw("\"type\":\"anchor-bottom\",\"value\":")
      out.boolean(b)
    }
    HStackAlignment(a) => {
      out.raw("\"type\":\"hstack-alignment\",\"value\":")
      out.json_string(vertical_alignment_json(a))
    }
    VStackAlignment(a) => {
      out.raw("\"type\":\"vstack-alignment\",\"value\":")
      out.json_string(horizontal_alignment_json(a))
    }
    ZStackAlignment(a) => {
      out.raw("\"type\":\"zstack-alignment\",\"value\":")
      out.json_string(alignment_json(a))
    }
    FrameAlignment(a) => {
      out.raw("\"type\":\"frame-alignment\",\"value\":")
      out.json_string(alignment_json(a))
    }
    TestId(s) => {
      out.raw("\"type\":\"test-id\",\"value\":")
      out.json_string(s)
    }
    SemanticRole(s) => {
      out.raw("\"type\":\"semantic-role\",\"value\":")
      out.json_string(s)
    }
    AccessibilityLabel(s) => {
      out.raw("\"type\":\"accessibility-label\",\"value\":")
      out.json_string(s)
    }
    AccessibilityHint(s) => {
      out.raw("\"type\":\"accessibility-hint\",\"value\":")
      out.json_string(s)
    }
    SemanticState(s) => {
      out.raw("\"type\":\"semantic-state\",\"value\":")
      out.json_string(s)
    }
  }
  out.chr('}')
}

///|
fn write_props_json(out : WireWriter, props : Array[Prop]) -> Unit {
  out.chr('[')
  for i, p in props {
    if i > 0 {
      out.chr(',')
    }
    write_prop_json(out, p)
  }
  out.chr(']')
}

///|
fn write_on_json(out : WireWriter, on : Array[(Event, Int32)]) -> Unit {
  out.chr('[')
  for i, pair in on {
    if i > 0 {
      out.chr(',')
    }
    out.raw("[")
    out.json_string(event_name(pair.0))
    out.chr(',')
    out.double(pair.1.to_double())
    out.chr(']')
  }
  out.chr(']')
}

///|
fn write_op_json(out : WireWriter, op : Op) -> Unit {
  match op {
    Create(id~, parent~, index~, kind~, key~, props~, text~, on~) => {
      out.raw("{\"op\":\"create\",\"id\":")
      out.int(id)
      out.raw(",\"parent\":")
      out.int(parent)
      out.raw(",\"index\":")
      out.int(index)
      out.raw(",\"kind\":")
      out.json_string(kind_name(kind))
      out.raw(",\"key\":")
      out.json_string(key)
      out.raw(",\"props\":")
      write_props_json(out, props)
      out.raw(",\"text\":")
      out.json_string(text)
      out.raw(",\"on\":")
      write_on_json(out, on)
      out.chr('}')
    }
    Update(id~, props~, text~, on~) => {
      out.raw("{\"op\":\"update\",\"id\":")
      out.int(id)
      out.raw(",\"props\":")
      write_props_json(out, props)
      out.raw(",\"text\":")
      out.json_string(text)
      out.raw(",\"on\":")
      write_on_json(out, on)
      out.chr('}')
    }
    Remove(id~) => {
      out.raw("{\"op\":\"remove\",\"id\":")
      out.int(id)
      out.chr('}')
    }
    Move(id~, parent~, index~) => {
      out.raw("{\"op\":\"move\",\"id\":")
      out.int(id)
      out.raw(",\"parent\":")
      out.int(parent)
      out.raw(",\"index\":")
      out.int(index)
      out.chr('}')
    }
  }
}

///|
pub fn ops_document_json(ops : Array[Op], seq : Int64) -> String {
  let out = WireWriter::new()
  out.raw("{\"version\":1,\"seq\":")
  out.double(seq.to_double())
  out.raw(",\"ops\":[")
  for i, op in ops {
    if i > 0 {
      out.chr(',')
    }
    write_op_json(out, op)
  }
  out.raw("]}")
  out.finish()
}

///|
fn string_prop(props : Array[Prop], which : String) -> String? {
  for p in props {
    match (which, p) {
      ("test-id", TestId(s)) => return Some(s)
      ("semantic-role", SemanticRole(s)) => return Some(s)
      ("accessibility-label", AccessibilityLabel(s)) => return Some(s)
      ("accessibility-hint", AccessibilityHint(s)) => return Some(s)
      ("semantic-state", SemanticState(s)) => return Some(s)
      ("placeholder", Placeholder(s)) => return Some(s)
      _ => ()
    }
  }
  None
}

///|
fn bool_prop(props : Array[Prop], which : String) -> Bool {
  for p in props {
    match (which, p) {
      ("focused", Focused(b)) => return b
      ("anchor-bottom", AnchorBottom(b)) => return b
      _ => ()
    }
  }
  false
}

///|
pub fn[Msg] node_test_id(node : Node[Msg]) -> String {
  match string_prop(node.props, "test-id") {
    Some(id) => id
    None => ""
  }
}

///|
fn[Msg] inferred_role(node : Node[Msg]) -> String {
  match string_prop(node.props, "semantic-role") {
    Some(role) => role
    None =>
      match node.kind {
        Button => "button"
        TextInput => "text-input"
        Text => "text"
        Scroll => "scroll"
        Image => "image"
        _ => "container"
      }
  }
}

///|
fn first_nonempty(values : Array[String]) -> String {
  for value in values {
    if value != "" {
      return value
    }
  }
  ""
}

///|
fn[Msg] automation_label(node : Node[Msg]) -> String {
  let explicit = match string_prop(node.props, "accessibility-label") {
    Some(label) => label
    None => ""
  }
  let placeholder = match string_prop(node.props, "placeholder") {
    Some(value) => value
    None => ""
  }
  first_nonempty([
    explicit,
    node.text,
    placeholder,
    node_test_id(node),
    node.key,
  ])
}

///|
/// Streaming twin of automation_node_json. Agents poll this projection
/// interactively, so large trees must not pay the Json object tree cost
/// on every query. Byte-identical output is pinned in wirejson tests.
fn[Msg] write_automation_node_json(
  out : WireWriter,
  node : Node[Msg],
  path : String,
) -> Unit {
  out.raw("{\"path\":")
  out.json_string(path)
  out.raw(",\"kind\":")
  out.json_string(kind_name(node.kind))
  out.raw(",\"role\":")
  out.json_string(inferred_role(node))
  out.raw(",\"key\":")
  out.json_string(node.key)
  out.raw(",\"test_id\":")
  out.json_string(node_test_id(node))
  out.raw(",\"label\":")
  out.json_string(automation_label(node))
  out.raw(",\"hint\":")
  let hint = match string_prop(node.props, "accessibility-hint") {
    Some(value) => value
    None => ""
  }
  out.json_string(hint)
  out.raw(",\"state\":")
  let state = match string_prop(node.props, "semantic-state") {
    Some(value) => value
    None => ""
  }
  out.json_string(state)
  out.raw(",\"text\":")
  out.json_string(node.text)
  out.raw(",\"focused\":")
  out.boolean(bool_prop(node.props, "focused"))
  out.raw(",\"events\":[")
  for i, pair in node.on {
    if i > 0 {
      out.chr(',')
    }
    out.json_string(event_name(pair.0))
  }
  out.raw("],\"children\":[")
  for i, child in node.children {
    if i > 0 {
      out.chr(',')
    }
    write_automation_node_json(out, child, path + "/" + i.to_string())
  }
  out.raw("]}")
}

///|
/// Versioned agent-facing projection of the current semantic tree.
pub fn[Msg] automation_tree_json(nodes : Array[Node[Msg]]) -> String {
  let out = WireWriter::new()
  out.raw("{\"version\":1,\"backend\":\"semantic\",\"tree\":[")
  for i, node in nodes {
    if i > 0 {
      out.chr(',')
    }
    write_automation_node_json(out, node, "/" + i.to_string())
  }
  out.raw("]}")
  out.finish()
}

///|
pub fn[Msg] find_test_id(
  nodes : Array[Node[Msg]],
  test_id : String,
) -> Node[Msg]? {
  for node in nodes {
    if node_test_id(node) == test_id {
      return Some(node)
    }
    match find_test_id(node.children, test_id) {
      Some(found) => return Some(found)
      None => ()
    }
  }
  None
}

///|
/// Resolve a semantic action against the current pure view tree. This
/// deliberately bypasses backend hit testing: agents address intent,
/// not pixels.
pub fn[Msg] handler_for_test_id(
  nodes : Array[Node[Msg]],
  test_id : String,
  event : Event,
) -> Handler[Msg]? {
  match find_test_id(nodes, test_id) {
    Some(node) => {
      for pair in node.on {
        let (candidate, handler) = pair
        if candidate == event {
          return Some(handler)
        }
      }
      None
    }
    None => None
  }
}
