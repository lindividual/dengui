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
/// Scroll snapping behavior for `scroll(child, axis~, snap?)`.
#derive(Eq, Debug)
pub(all) enum UiScrollSnap {
  Page
  Aligned
}

///|
/// Semantic backdrop material level mapped natively on Apple and Web, and as a
/// tonal surface on Android Compose.
#derive(Eq, Debug)
pub(all) enum UiMaterial {
  Thin
  Regular
  Thick
}

///|
#derive(Eq, Debug, FromJson, ToJson)
pub(all) struct UiGradientStop {
  position : Int32
  paint : UiPaint
}

///|
#derive(Eq, Debug)
pub(all) enum UiGradient {
  Linear(angle~ : Int32, stops~ : Array[UiGradientStop])
  Radial(cx~ : Int32, cy~ : Int32, stops~ : Array[UiGradientStop])
}

///|
pub fn gradient_stop(position : Int32, paint : UiPaint) -> UiGradientStop {
  { position: position.clamp(min=0, max=100), paint }
}

///|
pub fn linear_gradient(
  stops : Array[UiGradientStop],
  angle~ : Int32 = 135,
) -> UiGradient {
  Linear(angle=angle.clamp(min=0, max=360), stops=stops.copy())
}

///|
pub fn radial_gradient(
  stops : Array[UiGradientStop],
  cx~ : Int32 = 50,
  cy~ : Int32 = 50,
) -> UiGradient {
  Radial(
    cx=cx.clamp(min=0, max=100),
    cy=cy.clamp(min=0, max=100),
    stops=stops.copy(),
  )
}

///|
#derive(Eq, Debug, FromJson, ToJson)
priv struct GradientSpec {
  kind : String
  angle : Int32
  cx : Int32
  cy : Int32
  stops : Array[UiGradientStop]
}

///|
fn GradientSpec::from_ui(gradient : UiGradient) -> GradientSpec {
  match gradient {
    Linear(angle~, stops~) =>
      {
        kind: "linear",
        angle: angle.clamp(min=0, max=360),
        cx: 50,
        cy: 50,
        stops: stops.map(s => {
          position: s.position.clamp(min=0, max=100),
          paint: s.paint,
        }),
      }
    Radial(cx~, cy~, stops~) =>
      {
        kind: "radial",
        angle: 0,
        cx: cx.clamp(min=0, max=100),
        cy: cy.clamp(min=0, max=100),
        stops: stops.map(s => {
          position: s.position.clamp(min=0, max=100),
          paint: s.paint,
        }),
      }
  }
}

///|
fn GradientSpec::valid(self : GradientSpec) -> Bool {
  guard self.kind is ("linear" | "radial") &&
    self.stops.length() >= 2 &&
    self.stops.length() <= 8 &&
    self.angle >= 0 &&
    self.angle <= 360 &&
    self.cx >= 0 &&
    self.cx <= 100 &&
    self.cy >= 0 &&
    self.cy <= 100 else {
    return false
  }
  for stop in self.stops {
    if stop.position < 0 || stop.position > 100 || !stop.paint.valid() {
      return false
    }
  }
  true
}

///|
/// An immutable layout description. Leaves still live in the section's
/// ordinary item list so that sessions retain one source of actions and text.
pub struct UiNode {
  priv spec : NodeSpec
  priv leaf : UiItem?
  priv children : Array[UiNode]
  priv preset : UiControlStyle?
  priv buttons : UiButtonStyle?
  priv labels : ControlContent?
}

///|
#derive(Eq, Debug, FromJson, ToJson)
priv struct NodeSpec {
  kind : String
  slot : Int32
  children : Array[NodeSpec]
  gap : Int32
  run_gap : Int32
  align : String
  axis : String
  snap : String?
  below : Int32
  weight : Int32
  typography : TypeSpec?
  image : ImageSpec?
  custom : CustomSlotSpec?
  control : ControlSpec?
  caption : Json?
  gesture : GestureSpec?
  pager : PagerSpec?
  refresh : ContainerRefreshSpec?
  modifiers : Array[ModifierSpec]?
}

///|
#derive(Eq, Debug, FromJson, ToJson)
priv struct CustomSlotSpec {
  id : String
  slice : String
  ratio : Double
}

///|
#derive(Eq, Debug, FromJson, ToJson)
priv struct TypeSpec {
  size : Int32
  weight : Int32
  line_height : Double
  tracking : Double
  color : UiPaint?
  gradient : GradientSpec?
  heading : Int32
}

///|
#derive(Eq, Debug, FromJson, ToJson)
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
  run_gap~ : Int32 = 0,
  axis~ : String = "",
  snap? : String,
  below~ : Int32 = 0,
  typography? : TypeSpec,
  image? : ImageSpec,
  custom? : CustomSlotSpec,
) -> UiNode {
  let spec : NodeSpec = {
    kind,
    slot: -1,
    children: [],
    gap: gap.clamp(min=0, max=512),
    run_gap: run_gap.clamp(min=0, max=512),
    align: match align {
      Start => "start"
      Center => "center"
      End => "end"
      Stretch => "stretch"
    },
    axis,
    snap,
    below: below.clamp(min=0, max=8192),
    weight: 0,
    typography,
    image,
    custom,
    control: None,
    caption: None,
    gesture: None,
    pager: None,
    refresh: None,
    modifiers: None,
  }
  {
    spec,
    leaf,
    children: children.copy(),
    preset: None,
    buttons: None,
    labels: None,
  }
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
/// Flow children horizontally and wrap onto subsequent lines when space runs out.
pub fn wrap(
  children : Array[UiNode],
  gap~ : Int32 = 0,
  run_gap? : Int32,
  align~ : UiAlign = Start,
) -> UiNode {
  node(
    "wrap",
    children~,
    gap~,
    run_gap=run_gap.unwrap_or(gap),
    align~,
  )
}

///|
/// Scroll a single child node along the given axis, with optional snapping.
pub fn scroll(
  child : UiNode,
  axis~ : UiScrollAxis = Horizontal,
  snap? : UiScrollSnap,
) -> UiNode {
  let wire = match axis {
    Horizontal => "horizontal"
    Vertical => "vertical"
  }
  let snap_wire = snap.map(fn(s) {
    match s {
      Page => "page"
      Aligned => "aligned"
    }
  })
  node("scroll", children=[child], axis=wire, snap?=snap_wire)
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
  gradient? : UiGradient,
  heading~ : Int32 = 0,
) -> UiNode {
  node("text", leaf=ui_row(id, title), typography={
    size: size.clamp(min=8, max=256),
    weight: weight.clamp(min=100, max=900),
    line_height: line_height.clamp(min=1.0, max=4.0),
    tracking: tracking.clamp(min=-8.0, max=32.0),
    color,
    gradient: gradient.map(GradientSpec::from_ui),
    heading: heading.clamp(min=0, max=6),
  })
}

///|
/// Local application asset or HTTPS remote image URL. Supply an accessible
/// description, a width/height ratio, and optionally a second source for dark
/// appearance.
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
/// Embed a host-rendered native view subscribed to a `view_slices` slice inside
/// a composition tree. Hosts render an accessible `fallback` placeholder when no
/// custom renderer is registered for `(id, slice)`.
pub fn custom_slot(
  id : String,
  slice : String,
  fallback : UiText,
  ratio~ : Double = 0.0,
) -> UiNode {
  node("custom", leaf=ui_row(id, fallback), custom={
    id,
    slice,
    ratio: if ratio <= 0.0 {
      0.0
    } else {
      ratio.clamp(min=0.05, max=20.0)
    },
  })
}

///|
/// Proportional share of the remaining horizontal space in a row (1..12).
pub fn UiNode::weight(self : UiNode, weight : Int32) -> UiNode {
  { ..self, spec: { ..self.spec, weight: weight.clamp(min=1, max=12), }, }
}

///|
/// Equal share (`weight(1)`) of the remaining horizontal space in a row.
pub fn UiNode::grow(self : UiNode) -> UiNode {
  self.weight(1)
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
  button_styles : Map[String, UiButtonStyle],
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
    button_defaults : UiButtonStyle?,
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
    let buttons = match (n.buttons, button_defaults) {
      (Some(rule), None) if inherited is (Filled | Plain | Outlined) =>
        Some(rule.over(Some(button_style(preset=inherited))))
      (Some(rule), parent) => Some(rule.over(parent))
      (None, parent) => parent
    }
    let buttons = match (n.preset, buttons) {
      (Some(style), Some(parent)) =>
        Some(button_style(preset=style).over(Some(parent)))
      _ => buttons
    }
    let labels = if n.labels is Some(_) { n.labels } else { builder }
    let n = if n.spec.kind
      is ("row"
      | "column"
      | "overlay"
      | "wrap"
      | "scroll"
      | "pager"
      | "refresh") {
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
        if value is Button(b) && buttons is Some(rule) && destinations is None {
          button_styles[b.id] = rule
        }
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
          buttons,
          labels,
        ),
      )
      if remaining < 0 {
        break
      }
    }
    { ..n.spec, slot, children, }
  }
  visit(self, 1, false, Automatic, None, None)
}

///|
/// Flatten a `UiNode` subtree into a self-contained passive `NodeSpec` suitable
/// for custom component slots (`Button`, `Row`, `Menu`, `TableCell`).
fn UiNode::flatten_passive(self : UiNode) -> NodeSpec {
  let mut remaining = 256
  fn visit(n : UiNode, depth : Int32) -> NodeSpec {
    remaining -= 1
    if remaining < 0 || depth > 24 {
      remaining = -1
      return { ..n.spec, kind: "invalid", }
    }
    if n.leaf is Some(Row(title~, ..)) && n.spec.kind is ("text" | "image") {
      return { ..n.spec, slot: -1, caption: Some(title.to_json_value()), }
    }
    if n.leaf is Some(_) {
      return { ..n.spec, kind: "invalid", }
    }
    let children = []
    for child in n.children {
      children.push(visit(child, depth + 1))
      if remaining < 0 {
        break
      }
    }
    { ..n.spec, slot: -1, children, }
  }
  visit(self, 1)
}

///|
/// Build a section with an attached composition tree, usable in `grid`,
/// `stack`, or `UiSheet`.
pub fn composed_section(
  id : String,
  root : UiNode,
  header~ : UiText? = None,
  footer~ : UiText? = None,
  sticky_header~ : Bool = false,
) -> UiSection {
  root.compose_section(id, header, footer, None, sticky_header~)
}

///|
/// Place a composition alongside existing grid or stack groups in ui_page.
pub fn compose(
  id : String,
  root : UiNode,
  header~ : UiText? = None,
  footer~ : UiText? = None,
) -> UiGroup {
  stack([composed_section(id, root, header~, footer~)])
}

///|
fn UiNode::compose_section(
  self : UiNode,
  id : String,
  header : UiText?,
  footer : UiText?,
  destinations : Map[String, (UiButton, Bool)]?,
  sticky_header~ : Bool = false,
) -> UiSection {
  let items = []
  let button_styles = Map([])
  let tree = self.flatten(items, button_styles, destinations)
  {
    id,
    header,
    footer,
    items,
    sticky_header,
    reorderable: false,
    grid: None,
    composition: Some(tree),
    button_styles,
  }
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
fn remote_https_url(url : String) -> Bool {
  guard url.has_prefix("https://") && url.length() >= 9 && url.length() <= 2048
  else {
    return false
  }
  let host_start = url[8]
  guard host_start > ' ' &&
    host_start != '/' &&
    host_start != '?' &&
    host_start != '#' else {
    return false
  }
  for c in url {
    guard c > ' ' &&
      c != '"' &&
      c != '\'' &&
      c != '<' &&
      c != '>' &&
      c != '`' &&
      c != '\\' else {
      return false
    }
  }
  true
}

///|
fn valid_image_src(path : String) -> Bool {
  local_asset(path) || remote_https_url(path)
}

///|
fn valid_slot_ident(s : String) -> Bool {
  guard !s.is_empty() && s.length() <= 128 else { return false }
  for c in s {
    guard (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c is ('.' | '_' | ':' | '-') else {
      return false
    }
  }
  true
}

///|
fn NodeSpec::valid(self : NodeSpec, items : Array[UiItem]) -> Bool {
  let mut count = 0
  let mut next = 0
  fn visit(n : NodeSpec, depth : Int32, passive : Bool, inside : Bool) -> Bool {
    count += 1
    if n.gesture is Some(g) && (passive || inside || !g.valid()) {
      return false
    }
    let surface = inside || n.gesture is Some(_)
    if surface && n.kind is ("pager" | "refresh" | "scroll" | "custom") {
      return false
    }
    guard (n.kind == "pager") == (n.pager is Some(_)) &&
      (n.kind == "refresh") == (n.refresh is Some(_)) else {
      return false
    }
    if n.pager is Some(p) {
      guard !passive &&
        valid_slot_ident(p.id) &&
        n.has_explicit_height() &&
        p.selected >= 0 &&
        p.selected < n.children.length() &&
        p.actions.length() == n.children.length() &&
        p.actions.iter().all(container_action_valid) else {
        return false
      }
    }
    if n.refresh is Some(r) {
      guard !passive &&
        valid_slot_ident(r.id) &&
        n.has_explicit_height() &&
        n.children.length() == 1 &&
        container_action_valid(r.action) else {
        return false
      }
    }
    guard (n.control is None || (n.kind == "item" && !passive)) &&
      (n.caption is Some(_)) == (passive && n.kind is ("text" | "image")) &&
      count <= 512 &&
      depth <= 32 &&
      n.align is ("start" | "center" | "end" | "stretch") &&
      n.gap >= 0 &&
      n.gap <= 512 &&
      n.run_gap >= 0 &&
      n.run_gap <= 512 &&
      n.below >= 0 &&
      n.below <= 8192 &&
      n.weight >= 0 &&
      n.weight <= 12 &&
      n.modifiers.map(ms => ms.length() <= 32 && ms.iter().all(m => m.valid(passive))).unwrap_or(true) else {
      return false
    }
    if n.kind != "scroll" && (n.axis != "" || n.snap is Some(_)) {
      return false
    }
    match n.kind {
      "column" | "row" | "overlay" | "wrap" | "pager" | "refresh" => {
        guard n.slot == -1 else { return false }
        for child in n.children {
          if !visit(child, depth + 1, passive, surface) {
            return false
          }
        }
      }
      "scroll" => {
        guard n.slot == -1 &&
          n.axis is ("horizontal" | "vertical") &&
          n.snap.map(s => s is ("page" | "aligned")).unwrap_or(true) &&
          n.children.length() == 1 else {
          return false
        }
        if !visit(n.children[0], depth + 1, passive, false) {
          return false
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
            items[next] is Row(action=None, actions=[], ..) else {
            return false
          }
          next += 1
        }
      }
      "custom" => {
        guard !passive &&
          n.children.is_empty() &&
          n.slot == next &&
          next < items.length() &&
          items[next] is Row(action=None, actions=[], ..) else {
          return false
        }
        next += 1
      }
      "item" => {
        if surface && !(items.get(next) is Some(Button(_))) {
          return false
        }
        guard !passive && n.slot == next && next < items.length() else {
          return false
        }
        next += 1
        if n.control is Some(spec) {
          guard spec.valid(items[n.slot], n.children.length()) else {
            return false
          }
          for child in n.children {
            if !visit(child, depth + 1, true, false) {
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
      (n.kind == "image") == (n.image is Some(_)) &&
      (n.kind == "custom") == (n.custom is Some(_)) else {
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
        t.color.map(p => p.valid()).unwrap_or(true) &&
        t.gradient.map(GradientSpec::valid).unwrap_or(true) else {
        return false
      }
    }
    if n.image is Some(img) {
      guard valid_image_src(img.src) &&
        valid_image_src(img.dark) &&
        img.fit is ("cover" | "contain") &&
        img.ratio >= 0.05 &&
        img.ratio <= 20.0 else {
        return false
      }
    }
    if n.custom is Some(c) {
      guard valid_slot_ident(c.id) &&
        valid_slot_ident(c.slice) &&
        (c.ratio == 0.0 || (c.ratio >= 0.05 && c.ratio <= 20.0)) else {
        return false
      }
    }
    true
  }
  visit(self, 1, false, false) && next == items.length()
}

///|
fn NodeSpec::has_explicit_height(self : NodeSpec) -> Bool {
  self.modifiers
    .map(ms => ms.iter().any(m => m.kind == "size" && m.height.map(h => h > 0).unwrap_or(false)))
    .unwrap_or(false)
}

///|
fn NodeSpec::valid_passive(
  self : NodeSpec,
  allow_interactive_slot~ : Bool = false,
) -> Bool {
  let mut count = 0
  fn visit(n : NodeSpec, depth : Int32) -> Bool {
    count += 1
    guard count <= 256 &&
      depth <= 24 &&
      n.gesture is None &&
      n.pager is None &&
      n.refresh is None &&
      n.control is None &&
      n.custom is None &&
      n.slot == -1 &&
      (n.caption is Some(_)) == (n.kind is ("text" | "image")) &&
      n.align is ("start" | "center" | "end" | "stretch") &&
      n.gap >= 0 &&
      n.gap <= 512 &&
      n.run_gap >= 0 &&
      n.run_gap <= 512 &&
      n.below >= 0 &&
      n.below <= 8192 &&
      n.weight >= 0 &&
      n.weight <= 12 &&
      n.modifiers.map(ms => ms.length() <= 32 && ms.iter().all(m => m.valid(true, allow_interactive_slot~))).unwrap_or(true) else {
      return false
    }
    if n.kind != "scroll" && (n.axis != "" || n.snap is Some(_)) {
      return false
    }
    match n.kind {
      "column" | "row" | "overlay" | "wrap" =>
        for child in n.children {
          if !visit(child, depth + 1) {
            return false
          }
        }
      "scroll" => {
        guard n.axis is ("horizontal" | "vertical") &&
          n.snap.map(s => s is ("page" | "aligned")).unwrap_or(true) &&
          n.children.length() == 1 else {
          return false
        }
        if !visit(n.children[0], depth + 1) {
          return false
        }
      }
      "spacer" => if !n.children.is_empty() { return false }
      "text" | "image" => {
        guard n.children.is_empty() else { return false }
        guard n.caption is Some(raw) && UiText::from_json_value(raw) is Ok(_) else {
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
        t.color.map(p => p.valid()).unwrap_or(true) &&
        t.gradient.map(GradientSpec::valid).unwrap_or(true) else {
        return false
      }
    }
    if n.image is Some(img) {
      guard valid_image_src(img.src) &&
        valid_image_src(img.dark) &&
        img.fit is ("cover" | "contain") &&
        img.ratio >= 0.05 &&
        img.ratio <= 20.0 else {
        return false
      }
    }
    true
  }
  visit(self, 1)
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
