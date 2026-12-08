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
    Fraction(n) => { "type": "fraction", "value": n }
  }
}

///|
fn scroll_axis_string(axis : ScrollAxis) -> String {
  match axis {
    Vertical => "vertical"
    Horizontal => "horizontal"
  }
}

///|
pub fn prop_json(p : Prop) -> Json {
  match p {
    Width(s) => { "type": "width", "size": size_json(s) }
    Height(s) => { "type": "height", "size": size_json(s) }
    MinWidth(n) => { "type": "min-width", "value": n }
    MaxWidth(n) => { "type": "max-width", "value": n }
    MinHeight(n) => { "type": "min-height", "value": n }
    MaxHeight(n) => { "type": "max-height", "value": n }
    Gap(n) => { "type": "gap", "value": n }
    Padding(n) => { "type": "padding", "value": n }
    PaddingTop(n) => { "type": "padding-top", "value": n }
    PaddingLeading(n) => { "type": "padding-leading", "value": n }
    PaddingBottom(n) => { "type": "padding-bottom", "value": n }
    PaddingTrailing(n) => { "type": "padding-trailing", "value": n }
    LayoutWeight(n) => { "type": "layout-weight", "value": n }
    ScrollAxis(axis) =>
      { "type": "scroll-axis", "value": scroll_axis_string(axis) }
    Offset(x, y) => { "type": "offset", "x": x, "y": y }
    FontSize(n) => { "type": "font-size", "value": n }
    Bold(b) => { "type": "bold", "value": b }
    Strikethrough(b) => { "type": "strikethrough", "value": b }
    Color(c) => { "type": "color", "value": c.reinterpret_as_int() }
    Background(c) => { "type": "background", "value": c.reinterpret_as_int() }
    Placeholder(s) => { "type": "placeholder", "value": s }
    Value(s) => { "type": "value", "value": s }
    InputMode(s) => { "type": "input-mode", "value": s }
    AutoComplete(s) => { "type": "auto-complete", "value": s }
    AutoCorrect(b) => { "type": "auto-correct", "value": b }
    AutoCapitalize(s) => { "type": "auto-capitalize", "value": s }
    CaretHidden(b) => { "type": "caret-hidden", "value": b }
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
    ShapeViewport(n) => { "type": "shape-viewport", "value": n }
    ShapeViewportSize(w, h) =>
      { "type": "shape-viewport-size", "width": w, "height": h }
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
    Shape => "shape"
    Raster => "raster"
    Custom(name) => "custom:" + name
  }
}

///|
///|
/// Numeric event payloads cross the host boundary as decimal strings.
/// Malformed or absent numeric input degrades to zero rather than crashing
/// the owner thread; hosts should send canonical finite values.
pub fn event_number_payload(payload : String) -> Double {
  @string.parse_double(payload) catch { _ => 0.0 }
}

///|
pub fn event_name(e : Event) -> String {
  match e {
    Click => "click"
    Input => "input"
    Submit => "submit"
    Hover => "hover"
    Scroll => "scroll"
    Viewport => "viewport"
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
fn raster_spec_json(spec : RasterSpec) -> Json {
  {
    "viewport_width": spec.viewport_width,
    "viewport_height": spec.viewport_height,
    "commands": Json::array(spec.commands.map(draw_cmd_json)),
  }
}

///|
fn raster_option_json(raster : RasterSpec?) -> Json {
  match raster {
    Some(spec) => raster_spec_json(spec)
    None => Json::null()
  }
}

///|
pub fn op_json(op : Op) -> Json {
  match op {
    Create(id~, parent~, index~, kind~, key~, props~, text~, raster~, on~) =>
      {
        "op": "create",
        "id": id,
        "parent": parent,
        "index": index,
        "kind": kind_name(kind),
        "key": key,
        "props": props_json(props),
        "text": text,
        "raster": raster_option_json(raster),
        "on": on_json(on),
      }
    Update(id~, props~, text~, raster~, on~) =>
      {
        "op": "update",
        "id": id,
        "props": props_json(props),
        "text": text,
        "raster": raster_option_json(raster),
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
    Fraction(n) => {
      out.raw("{\"type\":\"fraction\",\"value\":")
      out.double(n)
      out.chr('}')
    }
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
    MinWidth(n) => {
      out.raw("\"type\":\"min-width\",\"value\":")
      out.double(n)
    }
    MaxWidth(n) => {
      out.raw("\"type\":\"max-width\",\"value\":")
      out.double(n)
    }
    MinHeight(n) => {
      out.raw("\"type\":\"min-height\",\"value\":")
      out.double(n)
    }
    MaxHeight(n) => {
      out.raw("\"type\":\"max-height\",\"value\":")
      out.double(n)
    }
    Gap(n) => {
      out.raw("\"type\":\"gap\",\"value\":")
      out.double(n)
    }
    Padding(n) => {
      out.raw("\"type\":\"padding\",\"value\":")
      out.double(n)
    }
    PaddingTop(n) => {
      out.raw("\"type\":\"padding-top\",\"value\":")
      out.double(n)
    }
    PaddingLeading(n) => {
      out.raw("\"type\":\"padding-leading\",\"value\":")
      out.double(n)
    }
    PaddingBottom(n) => {
      out.raw("\"type\":\"padding-bottom\",\"value\":")
      out.double(n)
    }
    PaddingTrailing(n) => {
      out.raw("\"type\":\"padding-trailing\",\"value\":")
      out.double(n)
    }
    LayoutWeight(n) => {
      out.raw("\"type\":\"layout-weight\",\"value\":")
      out.double(n)
    }
    ScrollAxis(axis) => {
      out.raw("\"type\":\"scroll-axis\",\"value\":")
      out.json_string(scroll_axis_string(axis))
    }
    Offset(x, y) => {
      out.raw("\"type\":\"offset\",\"x\":")
      out.double(x)
      out.raw(",\"y\":")
      out.double(y)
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
    InputMode(s) => {
      out.raw("\"type\":\"input-mode\",\"value\":")
      out.json_string(s)
    }
    AutoComplete(s) => {
      out.raw("\"type\":\"auto-complete\",\"value\":")
      out.json_string(s)
    }
    AutoCorrect(b) => {
      out.raw("\"type\":\"auto-correct\",\"value\":")
      out.boolean(b)
    }
    AutoCapitalize(s) => {
      out.raw("\"type\":\"auto-capitalize\",\"value\":")
      out.json_string(s)
    }
    CaretHidden(b) => {
      out.raw("\"type\":\"caret-hidden\",\"value\":")
      out.boolean(b)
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
    ShapeViewport(n) => {
      out.raw("\"type\":\"shape-viewport\",\"value\":")
      out.double(n)
    }
    ShapeViewportSize(w, h) => {
      out.raw("\"type\":\"shape-viewport-size\",\"width\":")
      out.double(w)
      out.raw(",\"height\":")
      out.double(h)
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
fn write_raster_option_json(out : WireWriter, raster : RasterSpec?) -> Unit {
  match raster {
    Some(spec) => {
      out.raw("{\"viewport_width\":")
      out.double(spec.viewport_width)
      out.raw(",\"viewport_height\":")
      out.double(spec.viewport_height)
      out.raw(",\"commands\":[")
      for i, cmd in spec.commands {
        if i > 0 {
          out.chr(',')
        }
        write_cmd(out, cmd)
      }
      out.raw("]}")
    }
    None => out.raw("null")
  }
}

///|
fn write_op_json(out : WireWriter, op : Op) -> Unit {
  match op {
    Create(id~, parent~, index~, kind~, key~, props~, text~, raster~, on~) => {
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
      out.raw(",\"raster\":")
      write_raster_option_json(out, raster)
      out.raw(",\"on\":")
      write_on_json(out, on)
      out.chr('}')
    }
    Update(id~, props~, text~, raster~, on~) => {
      out.raw("{\"op\":\"update\",\"id\":")
      out.int(id)
      out.raw(",\"props\":")
      write_props_json(out, props)
      out.raw(",\"text\":")
      out.json_string(text)
      out.raw(",\"raster\":")
      write_raster_option_json(out, raster)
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
fn write_ops_document_json(
  ops : Array[Op],
  seq : Int64,
  input_seq : Int64?,
) -> String {
  let out = WireWriter::new()
  out.raw("{\"version\":1,\"seq\":")
  out.double(seq.to_double())
  match input_seq {
    Some(value) => {
      out.raw(",\"input_seq\":")
      out.double(value.to_double())
    }
    None => ()
  }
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
pub fn ops_document_json(ops : Array[Op], seq : Int64) -> String {
  write_ops_document_json(ops, seq, None)
}

///|
/// Semantic-shell op document with the causal input cursor. `input_seq` is
/// the number of `input` events the core had accepted into the app's update
/// queue before rendering this batch; backends compare it with the local
/// sequence numbers they assign to committed text candidates.
pub fn ops_document_json_with_input_seq(
  ops : Array[Op],
  seq : Int64,
  input_seq : Int64,
) -> String {
  write_ops_document_json(ops, seq, Some(input_seq))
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
/// All automation-relevant props extracted in a single scan. The
/// projection used to re-scan the same array once per field — up to
/// seven passes per node — and profiling indicted string_prop directly.
priv struct AutomationProps {
  test_id : String
  role : String
  label : String
  hint : String
  state : String
  placeholder : String
  focused : Bool
}

///|
fn automation_props(props : Array[Prop]) -> AutomationProps {
  let mut test_id = ""
  let mut role = ""
  let mut label = ""
  let mut hint = ""
  let mut state = ""
  let mut placeholder = ""
  let mut focused = false
  for p in props {
    match p {
      TestId(v) => test_id = v
      SemanticRole(v) => role = v
      AccessibilityLabel(v) => label = v
      AccessibilityHint(v) => hint = v
      SemanticState(v) => state = v
      Placeholder(v) => placeholder = v
      Focused(b) => focused = b
      _ => ()
    }
  }
  { test_id, role, label, hint, state, placeholder, focused }
}

///|
/// Streaming twin of automation_node_json. Agents poll this projection
/// interactively, so large trees must not pay the Json object tree cost
/// on every query. Byte-identical output is pinned in wirejson tests.
fn[Msg] write_automation_node_json(
  out : WireWriter,
  node : Node[Msg],
  path : String,
  depth_left : Int32,
) -> Unit {
  out.raw("{\"path\":")
  out.json_string(path)
  // One scan extracts every automation prop; re-scanning the array once
  // per field cost several passes per node on every query.
  let aprops = automation_props(node.props)
  out.raw(",\"kind\":")
  out.json_string(kind_name(node.kind))
  out.raw(",\"role\":")
  let role = if aprops.role != "" {
    aprops.role
  } else {
    match node.kind {
      Button => "button"
      TextInput => "text-input"
      Text => "text"
      Scroll => "scroll"
      Image => "image"
      _ => "container"
    }
  }
  out.json_string(role)
  out.raw(",\"key\":")
  out.json_string(node.key)
  out.raw(",\"test_id\":")
  out.json_string(aprops.test_id)
  out.raw(",\"label\":")
  out.json_string(
    first_nonempty([
      aprops.label, node.text, aprops.placeholder, aprops.test_id, node.key,
    ]),
  )
  out.raw(",\"hint\":")
  out.json_string(aprops.hint)
  out.raw(",\"state\":")
  out.json_string(aprops.state)
  out.raw(",\"text\":")
  out.json_string(node.text)
  out.raw(",\"focused\":")
  out.boolean(aprops.focused)
  out.raw(",\"events\":[")
  for i, pair in node.on {
    if i > 0 {
      out.chr(',')
    }
    out.json_string(event_name(pair.0))
  }
  out.raw("],\"children\":[")
  if depth_left == 0 && node.children.length() > 0 {
    // A scoped query cut the tree here: say so explicitly instead of
    // letting an empty children array look like a leaf.
    out.raw("],\"truncated_children\":")
    out.int(node.children.length())
    out.chr('}')
    return
  }
  for i, child in node.children {
    if i > 0 {
      out.chr(',')
    }
    write_automation_node_json(
      out,
      child,
      path + "/" + i.to_string(),
      depth_left - 1,
    )
  }
  out.raw("]}")
}

///|
/// Scoped agent-facing projection: `test_id` selects one subtree (empty
/// string keeps the whole forest), `depth` caps how many levels of
/// children are included — nodes cut by the depth limit carry an explicit
/// `truncated_children` count so agents can tell a cut from a leaf. Both
/// dimensions exist because interactive agents should ask for the slice
/// they need rather than paying tokens and serialization for the whole
/// tree on every query.
pub fn[Msg] automation_tree_scoped_json(
  nodes : Array[Node[Msg]],
  test_id~ : String = "",
  depth~ : Int32 = -1,
  backend~ : String = "semantic",
) -> String {
  let out = WireWriter::new()
  out.raw("{\"version\":1,\"backend\":")
  out.json_string(backend)
  out.raw(",\"tree\":[")
  if test_id == "" {
    for i, node in nodes {
      if i > 0 {
        out.chr(',')
      }
      write_automation_node_json(out, node, "/" + i.to_string(), depth)
    }
  } else {
    match find_test_id(nodes, test_id) {
      Some(node) => write_automation_node_json(out, node, "", depth)
      None => ()
    }
  }
  out.raw("]}")
  out.finish()
}

///|
/// Versioned agent-facing projection of the current semantic tree.
pub fn[Msg] automation_tree_json(
  nodes : Array[Node[Msg]],
  backend~ : String = "semantic",
) -> String {
  let out = WireWriter::new()
  out.raw("{\"version\":1,\"backend\":")
  out.json_string(backend)
  out.raw(",\"tree\":[")
  for i, node in nodes {
    if i > 0 {
      out.chr(',')
    }
    write_automation_node_json(out, node, "/" + i.to_string(), -1)
  }
  out.raw("]}")
  out.finish()
}

///|
fn[Msg] events_summary(on : Array[(Event, Handler[Msg])]) -> String {
  let mut result = ""
  for pair in on {
    if result != "" {
      result = result + ","
    }
    result = result + event_name(pair.0)
  }
  result
}

///|
fn[Msg] automation_identity(node : Node[Msg]) -> String {
  let test_id = node_test_id(node)
  if test_id != "" {
    "test-id:" + test_id
  } else if node.key != "" {
    "key:" + node.key
  } else {
    ""
  }
}

///|
/// Recursive structural diff over two automation projections. Children
/// first match by unique test-id, then unique key; anonymous or ambiguous
/// children fall back to index-wise pairing. A subtree insertion or
/// removal is reported at its root only — agents that need detail can
/// issue a scoped ui_tree query for exactly that subtree instead of
/// receiving the whole subtree in every diff. Scalar fields are the same
/// ones the automation projection exposes: the diff answers "what did the
/// user/agent change" rather than re-serializing what stayed the same.
///
/// Added/modified paths name the new tree; removed paths name the old
/// tree. Ordering-only moves are matched rather than rewritten as
/// remove+add, but they are not separately reported yet.
fn[Msg] write_diff_nodes(
  out : WireWriter,
  old : Array[Node[Msg]],
  new : Array[Node[Msg]],
  old_path : String,
  new_path : String,
  first~ : Bool,
) -> Bool {
  let mut first = first
  let old_identity_counts : Map[String, Int] = Map([])
  let old_identity_index : Map[String, Int] = Map([])
  let new_identity_counts : Map[String, Int] = Map([])
  for i, node in old {
    let identity = automation_identity(node)
    if identity != "" {
      old_identity_counts[identity] = old_identity_counts.get_or_default(
          identity, 0,
        ) +
        1
      old_identity_index[identity] = i
    }
  }
  for node in new {
    let identity = automation_identity(node)
    if identity != "" {
      new_identity_counts[identity] = new_identity_counts.get_or_default(
          identity, 0,
        ) +
        1
    }
  }

  let used_old = Array::make(old.length(), false)
  let used_new = Array::make(new.length(), false)
  let reserved_old = Array::make(old.length(), false)
  let reserved_new = Array::make(new.length(), false)
  let old_for_new = Array::make(new.length(), -1)
  for new_index, node in new {
    let identity = automation_identity(node)
    if identity != "" &&
      new_identity_counts.get_or_default(identity, 0) == 1 &&
      old_identity_counts.get_or_default(identity, 0) == 1 {
      match old_identity_index.get(identity) {
        Some(old_index) => {
          used_old[old_index] = true
          used_new[new_index] = true
          old_for_new[new_index] = old_index
        }
        None => ()
      }
    }
  }
  // A unique identity that disappeared or appeared is a remove/add fact,
  // not an anonymous node that may be index-paired with an unrelated
  // neighbor. Ambiguous duplicates still fall back because identity cannot
  // safely distinguish them.
  for new_index, node in new {
    let identity = automation_identity(node)
    if identity != "" &&
      new_identity_counts.get_or_default(identity, 0) == 1 &&
      old_identity_counts.get_or_default(identity, 0) == 0 {
      reserved_new[new_index] = true
    }
  }
  for old_index, node in old {
    let identity = automation_identity(node)
    if identity != "" &&
      old_identity_counts.get_or_default(identity, 0) == 1 &&
      new_identity_counts.get_or_default(identity, 0) == 0 {
      reserved_old[old_index] = true
    }
  }

  let shared = if old.length() < new.length() {
    old.length()
  } else {
    new.length()
  }
  for i in 0..<shared {
    if !used_old[i] && !used_new[i] && !reserved_old[i] && !reserved_new[i] {
      used_old[i] = true
      used_new[i] = true
      old_for_new[i] = i
    }
  }

  for new_index, node in new {
    let child_new_path = new_path + "/" + new_index.to_string()
    if used_new[new_index] && old_for_new[new_index] >= 0 {
      let old_index = old_for_new[new_index]
      first = write_diff_node(
        out,
        old[old_index],
        node,
        old_path + "/" + old_index.to_string(),
        child_new_path,
        first~,
      )
    } else {
      if !first {
        out.chr(',')
      }
      first = false
      out.raw("{\"change\":\"added\",")
      write_node_summary_body(out, node, child_new_path)
      out.chr('}')
    }
  }
  for old_index, node in old {
    if !used_old[old_index] {
      if !first {
        out.chr(',')
      }
      first = false
      let child_old_path = old_path + "/" + old_index.to_string()
      out.raw("{\"change\":\"removed\",")
      write_node_summary_body(out, node, child_old_path)
      out.chr('}')
    }
  }
  first
}

///|
fn[Msg] write_node_summary_body(
  out : WireWriter,
  node : Node[Msg],
  path : String,
) -> Unit {
  out.raw("\"path\":")
  out.json_string(path)
  out.raw(",\"kind\":")
  out.json_string(kind_name(node.kind))
  out.raw(",\"test_id\":")
  out.json_string(node_test_id(node))
  out.raw(",\"label\":")
  out.json_string(automation_label(node))
}

///|
fn[Msg] write_diff_node(
  out : WireWriter,
  old : Node[Msg],
  new : Node[Msg],
  old_path : String,
  new_path : String,
  first~ : Bool,
) -> Bool {
  let mut first = first
  // Kind or identity change is a remove+add pair, not a scalar edit.
  if kind_name(old.kind) != kind_name(new.kind) {
    if !first {
      out.chr(',')
    }
    first = false
    out.raw("{\"change\":\"removed\",")
    write_node_summary_body(out, old, old_path)
    out.raw("},{\"change\":\"added\",")
    write_node_summary_body(out, new, new_path)
    out.chr('}')
    return first
  }
  // Scalar field comparison emits one entry only when something differs.
  let fields : Array[(String, String, String)] = []
  if node_test_id(old) != node_test_id(new) {
    fields.push(("test_id", node_test_id(old), node_test_id(new)))
  }
  if automation_label(old) != automation_label(new) {
    fields.push(("label", automation_label(old), automation_label(new)))
  }
  let old_hint = string_prop(old.props, "accessibility-hint").unwrap_or("")
  let new_hint = string_prop(new.props, "accessibility-hint").unwrap_or("")
  if old_hint != new_hint {
    fields.push(("hint", old_hint, new_hint))
  }
  let old_state = string_prop(old.props, "semantic-state").unwrap_or("")
  let new_state = string_prop(new.props, "semantic-state").unwrap_or("")
  if old_state != new_state {
    fields.push(("state", old_state, new_state))
  }
  if old.text != new.text {
    fields.push(("text", old.text, new.text))
  }
  let old_focused = bool_prop(old.props, "focused").to_string()
  let new_focused = bool_prop(new.props, "focused").to_string()
  if old_focused != new_focused {
    fields.push(("focused", old_focused, new_focused))
  }
  if events_summary(old.on) != events_summary(new.on) {
    fields.push(("events", events_summary(old.on), events_summary(new.on)))
  }
  if fields.length() > 0 {
    if !first {
      out.chr(',')
    }
    first = false
    out.raw("{\"change\":\"modified\",")
    write_node_summary_body(out, new, new_path)
    out.raw(",\"fields\":{")
    for i, field in fields {
      if i > 0 {
        out.chr(',')
      }
      let (name, before, after) = field
      out.json_string(name)
      out.raw(":[")
      out.json_string(before)
      out.chr(',')
      out.json_string(after)
      out.chr(']')
    }
    out.raw("}}")
  }
  write_diff_nodes(
    out,
    old.children,
    new.children,
    old_path,
    new_path,
    first~,
  )
}

///|
/// Semantic diff between two automation trees: added/removed/modified
/// entries in document order. An empty result means nothing observable
/// changed. This is the agent-facing answer to "what did my last action
/// do" — much cheaper to scan than a full tree, and truthful because it
/// derives from the same view trees the framework rendered.
pub fn[Msg] automation_diff_json(
  old : Array[Node[Msg]],
  new : Array[Node[Msg]],
) -> String {
  let out = WireWriter::new()
  out.raw("{\"version\":1,\"changes\":[")
  ignore(write_diff_nodes(out, old, new, "", "", first=true))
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
