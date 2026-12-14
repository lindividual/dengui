///|
/// Alignment across the main direction of a row or column.
pub(all) enum UiAlign {
  Start
  Center
  End
  Stretch
}

///|
pub(all) enum UiImageFit {
  Contain
  Cover
}

///|
/// An immutable layout description. Leaves still live in the section's
/// ordinary item list so that sessions retain one source of actions and text.
pub struct UiNode {
  priv spec : NodeSpec
  priv leaf : UiItem?
  priv children : Array[UiNode]
  priv preset : UiControlStyle?
  priv labels : ControlContent?
}

///|
#derive(FromJson, ToJson)
priv struct NodeSpec {
  kind : String
  slot : Int32
  children : Array[NodeSpec]
  gap : Int32
  align : String
  below : Int32
  grow : Bool
  width : Int32
  height : Int32
  pad_x : Int32
  pad_y : Int32
  radius : Int32
  background : UiPaint?
  border : UiPaint?
  typography : TypeSpec?
  image : ImageSpec?
  control : ControlSpec?
  caption : Json?
}

///|
#derive(FromJson, ToJson)
priv struct TypeSpec {
  size : Int32
  weight : Int32
  line_height : Double
  tracking : Double
  color : UiPaint?
  heading : Int32
}

///|
#derive(FromJson, ToJson)
priv struct ImageSpec {
  src : String
  dark : String
  fit : String
  ratio : Double
}

///|
fn node(
  kind : String,
  children~ : Array[UiNode] = [],
  leaf? : UiItem,
  align~ : UiAlign = Stretch,
  gap~ : Int32 = 0,
  below~ : Int32 = 0,
  typography? : TypeSpec,
  image? : ImageSpec,
) -> UiNode {
  let spec : NodeSpec = {
    kind,
    slot: -1,
    children: [],
    gap: gap.clamp(min=0, max=512),
    align: match align {
      Start => "start"
      Center => "center"
      End => "end"
      Stretch => "stretch"
    },
    below: below.clamp(min=0, max=8192),
    grow: false,
    width: 0,
    height: 0,
    pad_x: 0,
    pad_y: 0,
    radius: 0,
    background: None,
    border: None,
    typography,
    image,
    control: None,
    caption: None,
  }
  { spec, leaf, children: children.copy(), preset: None, labels: None, }
}

///|
/// Embed any existing section item, including a button, a field or a chart.
pub fn item(value : UiItem) -> UiNode {
  node("item", leaf=value)
}

///|
/// Change to a column below a local content width in logical units, scaled
/// for the user's font size. Zero keeps a horizontal row at every width.
pub fn row(
  children : Array[UiNode],
  gap~ : Int32 = 0,
  align~ : UiAlign = Center,
  collapse_below~ : Int32 = 0,
) -> UiNode {
  node("row", children~, gap~, align~, below=collapse_below)
}

///|
pub fn column(
  children : Array[UiNode],
  gap~ : Int32 = 0,
  align~ : UiAlign = Stretch,
) -> UiNode {
  node("column", children~, gap~, align~)
}

///|
/// Paint children back to front in the same space.
pub fn overlay(children : Array[UiNode], align~ : UiAlign = Center) -> UiNode {
  node("overlay", children~, align~)
}

///|
pub fn spacer() -> UiNode {
  node("spacer").grow()
}

///|
/// Font size and tracking are logical units. Line height is a multiplier.
/// Heading levels 1–6 identify headings to assistive technology.
pub fn text(
  id : String,
  title : UiText,
  size~ : Int32 = 16,
  weight~ : Int32 = 400,
  line_height~ : Double = 1.5,
  tracking~ : Double = 0.0,
  color? : UiPaint,
  heading~ : Int32 = 0,
) -> UiNode {
  node("text", leaf=ui_row(id, title), typography={
    size: size.clamp(min=8, max=256),
    weight: weight.clamp(min=100, max=900),
    line_height: line_height.clamp(min=1.0, max=4.0),
    tracking: tracking.clamp(min=-8.0, max=32.0),
    color,
    heading: heading.clamp(min=0, max=6),
  })
}

///|
/// Local application asset. Supply an accessible description, a width/height
/// ratio, and optionally a second asset for dark appearance.
pub fn image(
  id : String,
  src : String,
  alt : UiText,
  dark? : String,
  fit~ : UiImageFit = Contain,
  ratio~ : Double = 1.0,
) -> UiNode {
  node("image", leaf=ui_row(id, alt), image={
    src,
    dark: dark.unwrap_or(src),
    fit: if fit is Cover {
      "cover"
    } else {
      "contain"
    },
    ratio: ratio.clamp(min=0.05, max=20.0),
  })
}

///|
pub fn UiNode::padding(self : UiNode, x~ : Int32 = 0, y~ : Int32 = 0) -> UiNode {
  {
    ..self,
    spec: {
      ..self.spec,
      pad_x: x.clamp(min=0, max=512),
      pad_y: y.clamp(min=0, max=512),
    },
  }
}

///|
pub fn UiNode::background(self : UiNode, paint : UiPaint) -> UiNode {
  { ..self, spec: { ..self.spec, background: Some(paint), }, }
}

///|
pub fn UiNode::border(self : UiNode, paint : UiPaint) -> UiNode {
  { ..self, spec: { ..self.spec, border: Some(paint), }, }
}

///|
pub fn UiNode::radius(self : UiNode, radius : Int32) -> UiNode {
  { ..self, spec: { ..self.spec, radius: radius.clamp(min=0, max=512), }, }
}

///|
/// Equal share of the remaining horizontal space in a row.
pub fn UiNode::grow(self : UiNode) -> UiNode {
  { ..self, spec: { ..self.spec, grow: true, }, }
}

///|
pub fn UiNode::width(self : UiNode, width : Int32) -> UiNode {
  { ..self, spec: { ..self.spec, width: width.clamp(min=0, max=8192), }, }
}

///|
pub fn UiNode::height(self : UiNode, height : Int32) -> UiNode {
  { ..self, spec: { ..self.spec, height: height.clamp(min=0, max=8192), }, }
}

///|
/// Select a value using safe viewport width in font-scaled logical units.
pub fn[T] responsive(
  env : @core.Environment,
  compact~ : T,
  medium~ : T,
  expanded~ : T,
) -> T {
  let width = env.safe_width() / env.font_scale.max(1.0)
  if width < 600 {
    compact
  } else if width < 1024 {
    medium
  } else {
    expanded
  }
}

///|
fn UiNode::flatten(
  self : UiNode,
  items : Array[UiItem],
  destinations : Map[String, (UiButton, Bool)]?,
) -> NodeSpec {
  // Bound expansion before serialization too. Repeated references to the
  // same child can otherwise expand exponentially in a small input program.
  let mut remaining = 512
  fn visit(
    n : UiNode,
    depth : Int32,
    passive : Bool,
    inherited : UiControlStyle,
    builder : ControlContent?,
  ) -> NodeSpec {
    remaining -= 1
    if remaining < 0 || depth > 32 {
      remaining = -1
      return { ..n.spec, kind: "invalid", }
    }
    // Resolve scopes within the bounded traversal. A control never
    // propagates its own builder into the label it produces.
    let preset = n.preset.unwrap_or(inherited)
    let labels = if n.labels is Some(_) { n.labels } else { builder }
    let n = if n.spec.kind is ("row" | "column" | "overlay") {
      n
    } else if !passive &&
      destinations is Some(routes) &&
      n.leaf is Some(Button(b)) &&
      routes.get(b.id) is Some((original, selected)) {
      // Restore the destination before the builder reads the label or state.
      let target = { ..n, leaf: Some(Button(original)), }
      target.resolve_control(preset, labels, Some(selected))
    } else if !passive {
      n.resolve_control(preset, labels, None)
    } else {
      n
    }
    // Decorative text belongs to the hit target. Keep it out of the flat
    // item list so older hosts still see exactly one control per item.
    if passive &&
      n.leaf is Some(Row(title~, ..)) &&
      n.spec.kind is ("text" | "image") {
      return { ..n.spec, caption: Some(title.to_json_value()), }
    }
    if passive && n.leaf is Some(_) {
      return { ..n.spec, kind: "invalid", }
    }
    let slot = match n.leaf {
      Some(value) => {
        items.push(value)
        items.length() - 1
      }
      None => -1
    }
    let children = []
    for child in n.children {
      children.push(
        visit(
          child,
          depth + 1,
          passive || n.spec.control is Some(_),
          preset,
          labels,
        ),
      )
      if remaining < 0 {
        break
      }
    }
    { ..n.spec, slot, children, }
  }
  visit(self, 1, false, Automatic, None)
}

///|
/// Place a composition alongside existing grid or stack groups in ui_page.
pub fn compose(
  id : String,
  root : UiNode,
  header~ : UiText? = None,
  footer~ : UiText? = None,
) -> UiGroup {
  root.compose_group(id, header, footer, None)
}

///|
fn UiNode::compose_group(
  self : UiNode,
  id : String,
  header : UiText?,
  footer : UiText?,
  destinations : Map[String, (UiButton, Bool)]?,
) -> UiGroup {
  let items = []
  let tree = self.flatten(items, destinations)
  { ..stack([ui_section(id, items, header~, footer~)]), tree: Some(tree), }
}

///|
fn local_asset(path : String) -> Bool {
  guard path.length() > 0 &&
    path.length() <= 512 &&
    !path.has_prefix("/") &&
    !path.contains("..") &&
    !path.contains("//") else {
    return false
  }
  for c in path {
    guard c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '.' | '/' | '-' | '_') else {
      return false
    }
  }
  true
}

///|
fn NodeSpec::valid(self : NodeSpec, items : Array[UiItem]) -> Bool {
  let mut count = 0
  let mut next = 0
  fn visit(n : NodeSpec, depth : Int32, passive : Bool) -> Bool {
    count += 1
    guard (n.control is None || (n.kind == "item" && !passive)) &&
      (n.caption is Some(_)) == (passive && n.kind is ("text" | "image")) &&
      count <= 512 &&
      depth <= 32 &&
      n.align is ("start" | "center" | "end" | "stretch") &&
      n.gap >= 0 &&
      n.gap <= 512 &&
      n.below >= 0 &&
      n.below <= 8192 &&
      n.pad_x >= 0 &&
      n.pad_x <= 512 &&
      n.pad_y >= 0 &&
      n.pad_y <= 512 &&
      n.width >= 0 &&
      n.width <= 8192 &&
      n.height >= 0 &&
      n.height <= 8192 &&
      n.radius >= 0 &&
      n.radius <= 512 &&
      n.background.map(p => p.valid()).unwrap_or(true) &&
      n.border.map(p => p.valid()).unwrap_or(true) else {
      return false
    }
    match n.kind {
      "column" | "row" | "overlay" => {
        guard n.slot == -1 else { return false }
        for child in n.children {
          if !visit(child, depth + 1, passive) {
            return false
          }
        }
      }
      "spacer" => if n.slot != -1 || !n.children.is_empty() { return false }
      "text" | "image" => {
        guard n.children.is_empty() else { return false }
        if n.caption is Some(raw) {
          guard n.slot == -1 && UiText::from_json_value(raw) is Ok(_) else {
            return false
          }
        } else {
          guard n.slot == next &&
            next < items.length() &&
            items[next] is Row(..) else {
            return false
          }
          next += 1
        }
      }
      "item" => {
        guard !passive && n.slot == next && next < items.length() else {
          return false
        }
        next += 1
        if n.control is Some(spec) {
          guard spec.valid(items[n.slot], n.children.length()) else {
            return false
          }
          for child in n.children {
            if !visit(child, depth + 1, true) {
              return false
            }
          }
        } else if !n.children.is_empty() {
          return false
        }
      }
      _ => return false
    }
    guard (n.kind == "text") == (n.typography is Some(_)) &&
      (n.kind == "image") == (n.image is Some(_)) else {
      return false
    }
    if n.typography is Some(t) {
      guard t.size >= 8 &&
        t.size <= 256 &&
        t.weight >= 100 &&
        t.weight <= 900 &&
        t.line_height >= 1 &&
        t.line_height <= 4 &&
        t.tracking >= -8 &&
        t.tracking <= 32 &&
        t.heading >= 0 &&
        t.heading <= 6 &&
        t.color.map(p => p.valid()).unwrap_or(true) else {
        return false
      }
    }
    if n.image is Some(img) {
      guard local_asset(img.src) &&
        local_asset(img.dark) &&
        img.fit is ("cover" | "contain") &&
        img.ratio >= 0.05 &&
        img.ratio <= 20.0 else {
        return false
      }
    }
    true
  }
  visit(self, 1, false) && next == items.length()
}

///|
/// Check traversal bounds before asking the derived decoder to recurse.
fn read_tree(raw : Json) -> Result[NodeSpec, String] {
  let mut remaining = 512
  fn fits(value : Json, depth : Int32) -> Bool {
    guard remaining > 0 &&
      depth <= 32 &&
      value is { "children": Array(children), .. } else {
      return false
    }
    remaining -= 1
    for child in children {
      if !fits(child, depth + 1) {
        return false
      }
    }
    true
  }
  guard fits(raw, 1) else { return Err("invalid composition depth or count") }
  Ok(@json.from_json(raw) catch { _ => return Err("invalid composition") })
}
