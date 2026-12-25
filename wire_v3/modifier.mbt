///|
/// Target property driven by a host render-thread analytic spring track.
#derive(Eq, Debug)
pub(all) enum SpringProp {
  Opacity
  TranslateX
  TranslateY
  Scale
}

///|
pub fn SpringProp::to_wire_string(self : SpringProp) -> String {
  match self {
    Opacity => "opacity"
    TranslateX => "translate_x"
    TranslateY => "translate_y"
    Scale => "scale"
  }
}

///|
/// Analytic spring parameters shared between host render-thread tracks and
/// MoonBit headless virtual-clock evaluation.
#derive(Eq, Debug)
pub(all) struct SpringConfig {
  stiffness : Double
  damping : Double
  mass : Double
}

///|
pub fn SpringConfig::new(
  stiffness~ : Double = 320.0,
  damping~ : Double = 28.0,
  mass~ : Double = 1.0,
) -> SpringConfig {
  let safe_stiffness = if stiffness > 0.0 { stiffness } else { 320.0 }
  let safe_damping = if damping >= 0.0 { damping } else { 28.0 }
  let safe_mass = if mass > 0.0 { mass } else { 1.0 }
  { stiffness: safe_stiffness, damping: safe_damping, mass: safe_mass, }
}

///|
pub fn SpringConfig::snappy() -> SpringConfig {
  SpringConfig::new(stiffness=420.0, damping=34.0, mass=1.0)
}

///|
pub fn SpringConfig::gentle() -> SpringConfig {
  SpringConfig::new(stiffness=180.0, damping=24.0, mass=1.0)
}

///|
pub fn SpringConfig::bouncy() -> SpringConfig {
  SpringConfig::new(stiffness=300.0, damping=18.0, mass=1.0)
}

///|
/// Closed-form damped harmonic oscillator evaluation for deterministic
/// headless virtual-clock testing (initial velocity = 0).
pub fn SpringConfig::evaluate(
  self : SpringConfig,
  from : Double,
  to : Double,
  elapsed_sec : Double,
) -> Double {
  if elapsed_sec <= 0.0 {
    return from
  }
  let x0 = from - to
  if x0 == 0.0 {
    return to
  }
  let omega0 = (self.stiffness / self.mass).sqrt()
  let zeta = self.damping / (2.0 * (self.stiffness * self.mass).sqrt())
  let displacement = if zeta < 1.0 {
    let omega_d = omega0 * (1.0 - zeta * zeta).sqrt()
    let decay = @math.exp(-zeta * omega0 * elapsed_sec)
    let cos_part = @math.cos(omega_d * elapsed_sec)
    let sin_part = zeta * omega0 / omega_d * @math.sin(omega_d * elapsed_sec)
    x0 * decay * (cos_part + sin_part)
  } else if zeta == 1.0 {
    let decay = @math.exp(-omega0 * elapsed_sec)
    x0 * decay * (1.0 + omega0 * elapsed_sec)
  } else {
    let root = (zeta * zeta - 1.0).sqrt()
    let r1 = -omega0 * (zeta - root)
    let r2 = -omega0 * (zeta + root)
    let c2 = r1 * x0 / (r1 - r2)
    let c1 = x0 - c2
    c1 * @math.exp(r1 * elapsed_sec) + c2 * @math.exp(r2 * elapsed_sec)
  }
  to + displacement
}

///|
pub fn SpringConfig::to_json(self : SpringConfig) -> @json.Json {
  @json.Json::object({
    "stiffness": @json.Json::number(self.stiffness),
    "damping": @json.Json::number(self.damping),
    "mass": @json.Json::number(self.mass),
  })
}

///|
/// First-class accessibility role mapped directly to VoiceOver / TalkBack / ARIA.
#derive(Eq, Debug)
pub(all) enum SemanticRole {
  None
  Button
  Heading
  TextField
  Checkbox
  Switch
  Alert
  Status
  Dialog
  Navigation
  List
  ListItem
}

///|
pub fn SemanticRole::to_wire_string(self : SemanticRole) -> String {
  match self {
    None => "none"
    Button => "button"
    Heading => "heading"
    TextField => "textbox"
    Checkbox => "checkbox"
    Switch => "switch"
    Alert => "alert"
    Status => "status"
    Dialog => "dialog"
    Navigation => "navigation"
    List => "list"
    ListItem => "listitem"
  }
}

///|
/// Accessibility live-region politeness for dynamic announcements (e.g. Toasts).
#derive(Eq, Debug)
pub(all) enum LiveRegion {
  Off
  Polite
  Assertive
}

///|
pub fn LiveRegion::to_wire_string(self : LiveRegion) -> String {
  match self {
    Off => "off"
    Polite => "polite"
    Assertive => "assertive"
  }
}

///|
/// First-class accessibility & semantics payload on any primitive node.
#derive(Eq, Debug)
pub(all) struct Semantics {
  role : SemanticRole
  label : String?
  hint : String?
  value : String?
  live_region : LiveRegion
  disabled : Bool
}

///|
pub fn Semantics::new(
  role~ : SemanticRole = SemanticRole::None,
  label? : String,
  hint? : String,
  value? : String,
  live_region~ : LiveRegion = LiveRegion::Off,
  disabled~ : Bool = false,
) -> Semantics {
  { role, label, hint, value, live_region, disabled, }
}

///|
pub fn Semantics::to_json(self : Semantics) -> @json.Json {
  let obj : Map[String, @json.Json] = Map([])
  obj["role"] = @json.Json::string(self.role.to_wire_string())
  match self.label {
    Some(v) => obj["label"] = @json.Json::string(v)
    None => ()
  }
  match self.hint {
    Some(v) => obj["hint"] = @json.Json::string(v)
    None => ()
  }
  match self.value {
    Some(v) => obj["value"] = @json.Json::string(v)
    None => ()
  }
  if self.live_region != LiveRegion::Off {
    obj["live_region"] = @json.Json::string(self.live_region.to_wire_string())
  }
  if self.disabled {
    obj["disabled"] = @json.Json::boolean(true)
  }
  @json.Json::object(obj)
}

///|
#derive(Eq, Debug)
pub(all) enum Align {
  Start
  Center
  End
  Stretch
}

///|
pub fn Align::to_wire_string(self : Align) -> String {
  match self {
    Start => "start"
    Center => "center"
    End => "end"
    Stretch => "stretch"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum Justify {
  Start
  Center
  End
  SpaceBetween
  SpaceAround
}

///|
pub fn Justify::to_wire_string(self : Justify) -> String {
  match self {
    Start => "start"
    Center => "center"
    End => "end"
    SpaceBetween => "space_between"
    SpaceAround => "space_around"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum FontWeight {
  Regular
  Medium
  Semibold
  Bold
}

///|
pub fn FontWeight::to_wire_string(self : FontWeight) -> String {
  match self {
    Regular => "regular"
    Medium => "medium"
    Semibold => "semibold"
    Bold => "bold"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum MaterialStyle {
  Thin
  Regular
  Thick
}

///|
pub fn MaterialStyle::to_wire_string(self : MaterialStyle) -> String {
  match self {
    Thin => "thin"
    Regular => "regular"
    Thick => "thick"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum ImageFit {
  Contain
  Cover
}

///|
pub fn ImageFit::to_wire_string(self : ImageFit) -> String {
  match self {
    Contain => "contain"
    Cover => "cover"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum TextAlign {
  Start
  Center
  End
}

///|
pub fn TextAlign::to_wire_string(self : TextAlign) -> String {
  match self {
    Start => "start"
    Center => "center"
    End => "end"
  }
}

///|
/// Native presentation style for `modal` nodes across Web / Apple / Android hosts.
#derive(Eq, Debug)
pub(all) enum ModalStyle {
  Center
  Sheet
  Fullscreen
  Popover
  Drawer
}

///|
pub fn ModalStyle::to_wire_string(self : ModalStyle) -> String {
  match self {
    Center => "center"
    Sheet => "sheet"
    Fullscreen => "fullscreen"
    Popover => "popover"
    Drawer => "drawer"
  }
}

///|
/// Context menu item attached to any node via `Modifier::ContextMenu`.
#derive(Eq, Debug)
pub(all) struct ContextMenuItem {
  label : String
  action : String
  destructive : Bool
}

///|
pub fn ContextMenuItem::new(
  label : String,
  action : String,
  destructive~ : Bool = false,
) -> ContextMenuItem {
  { label, action, destructive, }
}

///|
pub fn ContextMenuItem::to_json(self : ContextMenuItem) -> @json.Json {
  let obj : Map[String, @json.Json] = Map([])
  obj["label"] = @json.Json::string(self.label)
  obj["action"] = @json.Json::string(self.action)
  if self.destructive {
    obj["destructive"] = @json.Json::boolean(true)
  }
  @json.Json::object(obj)
}

///|
/// Algebraic modifier replacing the flat 25-field `ModifierSpec` struct.
#derive(Eq, Debug)
pub(all) enum Modifier {
  Padding(Double, Double, Double, Double)
  Gap(Double)
  AlignItems(Align)
  JustifyContent(Justify)
  Width(Double)
  Height(Double)
  MinWidth(Double)
  MaxWidth(Double)
  Flex(Double)
  Background(String)
  Foreground(String)
  CornerRadius(Double)
  Opacity(Double)
  FontSize(Double)
  FontWeight(FontWeight)
  MaxLines(Int32)
  TextAlign(TextAlign)
  LineHeight(Double)
  Border(Double, String)
  Spring(SpringProp, Double, SpringConfig)
  A11y(Semantics)
  TestId(String)
  Gradient(Double, Array[String])
  Material(MaterialStyle)
  Shadow(Int32)
  ClipCircle
  ClipBounds
  AspectRatio(Double)
  ImageFit(ImageFit)
  SafeAreaInset(Bool, Bool, Bool, Bool)
  OnTap(String)
  HoverStyle(String?, Double?, Double?, Double?)
  PressStyle(Double?, Double?, Double?)
  Rotate(Double)
  Presentation(ModalStyle, String?)
  MatchedId(String)
  ContextMenu(Array[ContextMenuItem])
  Draggable(String)
  DropTarget(String)
}

///|
pub fn Modifier::to_json(self : Modifier) -> @json.Json {
  match self {
    Padding(top, right, bottom, left) =>
      @json.Json::object({
        "kind": @json.Json::string("padding"),
        "top": @json.Json::number(top),
        "right": @json.Json::number(right),
        "bottom": @json.Json::number(bottom),
        "left": @json.Json::number(left),
      })
    Gap(value) =>
      @json.Json::object({
        "kind": @json.Json::string("gap"),
        "value": @json.Json::number(value),
      })
    AlignItems(align) =>
      @json.Json::object({
        "kind": @json.Json::string("align_items"),
        "value": @json.Json::string(align.to_wire_string()),
      })
    JustifyContent(justify) =>
      @json.Json::object({
        "kind": @json.Json::string("justify_content"),
        "value": @json.Json::string(justify.to_wire_string()),
      })
    Width(value) =>
      @json.Json::object({
        "kind": @json.Json::string("width"),
        "value": @json.Json::number(value),
      })
    Height(value) =>
      @json.Json::object({
        "kind": @json.Json::string("height"),
        "value": @json.Json::number(value),
      })
    Flex(value) =>
      @json.Json::object({
        "kind": @json.Json::string("flex"),
        "value": @json.Json::number(value),
      })
    Background(color) =>
      @json.Json::object({
        "kind": @json.Json::string("background"),
        "color": @json.Json::string(color),
      })
    Foreground(color) =>
      @json.Json::object({
        "kind": @json.Json::string("foreground"),
        "color": @json.Json::string(color),
      })
    CornerRadius(value) =>
      @json.Json::object({
        "kind": @json.Json::string("corner_radius"),
        "value": @json.Json::number(value),
      })
    Opacity(value) =>
      @json.Json::object({
        "kind": @json.Json::string("opacity"),
        "value": @json.Json::number(value),
      })
    FontSize(value) =>
      @json.Json::object({
        "kind": @json.Json::string("font_size"),
        "value": @json.Json::number(value),
      })
    FontWeight(weight) =>
      @json.Json::object({
        "kind": @json.Json::string("font_weight"),
        "value": @json.Json::string(weight.to_wire_string()),
      })
    Border(width, color) =>
      @json.Json::object({
        "kind": @json.Json::string("border"),
        "width": @json.Json::number(width),
        "color": @json.Json::string(color),
      })
    Spring(prop, target, config) =>
      @json.Json::object({
        "kind": @json.Json::string("spring"),
        "prop": @json.Json::string(prop.to_wire_string()),
        "target": @json.Json::number(target),
        "config": config.to_json(),
      })
    A11y(semantics) =>
      @json.Json::object({
        "kind": @json.Json::string("a11y"),
        "semantics": semantics.to_json(),
      })
    TestId(id) =>
      @json.Json::object({
        "kind": @json.Json::string("test_id"),
        "id": @json.Json::string(id),
      })
    Gradient(angle, colors) =>
      @json.Json::object({
        "kind": @json.Json::string("gradient"),
        "angle": @json.Json::number(angle),
        "colors": @json.Json::array(colors.map(fn(c) { @json.Json::string(c) })),
      })
    Material(style) =>
      @json.Json::object({
        "kind": @json.Json::string("material"),
        "value": @json.Json::string(style.to_wire_string()),
      })
    Shadow(elevation) =>
      @json.Json::object({
        "kind": @json.Json::string("shadow"),
        "elevation": @json.Json::number(elevation.to_double()),
      })
    ClipCircle =>
      @json.Json::object({ "kind": @json.Json::string("clip_circle") })
    AspectRatio(value) =>
      @json.Json::object({
        "kind": @json.Json::string("aspect_ratio"),
        "value": @json.Json::number(value),
      })
    ImageFit(fit) =>
      @json.Json::object({
        "kind": @json.Json::string("image_fit"),
        "value": @json.Json::string(fit.to_wire_string()),
      })
    SafeAreaInset(top, right, bottom, left) =>
      @json.Json::object({
        "kind": @json.Json::string("safe_area_inset"),
        "top": @json.Json::boolean(top),
        "right": @json.Json::boolean(right),
        "bottom": @json.Json::boolean(bottom),
        "left": @json.Json::boolean(left),
      })
    OnTap(action) =>
      @json.Json::object({
        "kind": @json.Json::string("on_tap"),
        "action": @json.Json::string(action),
      })
    HoverStyle(background, scale, opacity, rotate) => {
      let obj : Map[String, @json.Json] = Map([])
      obj["kind"] = @json.Json::string("hover_style")
      match background {
        Some(bg) => obj["background"] = @json.Json::string(bg)
        None => ()
      }
      match scale {
        Some(sc) => obj["scale"] = @json.Json::number(sc)
        None => ()
      }
      match opacity {
        Some(op) => obj["opacity"] = @json.Json::number(op)
        None => ()
      }
      match rotate {
        Some(deg) => obj["rotate"] = @json.Json::number(deg)
        None => ()
      }
      @json.Json::object(obj)
    }
    MinWidth(value) =>
      @json.Json::object({
        "kind": @json.Json::string("min_width"),
        "value": @json.Json::number(value),
      })
    MaxWidth(value) =>
      @json.Json::object({
        "kind": @json.Json::string("max_width"),
        "value": @json.Json::number(value),
      })
    MaxLines(value) =>
      @json.Json::object({
        "kind": @json.Json::string("max_lines"),
        "value": @json.Json::number(value.to_double()),
      })
    TextAlign(align) =>
      @json.Json::object({
        "kind": @json.Json::string("text_align"),
        "value": @json.Json::string(align.to_wire_string()),
      })
    LineHeight(value) =>
      @json.Json::object({
        "kind": @json.Json::string("line_height"),
        "value": @json.Json::number(value),
      })
    ClipBounds =>
      @json.Json::object({ "kind": @json.Json::string("clip_bounds") })
    PressStyle(scale, opacity, rotate) => {
      let obj : Map[String, @json.Json] = Map([])
      obj["kind"] = @json.Json::string("press_style")
      match scale {
        Some(sc) => obj["scale"] = @json.Json::number(sc)
        None => ()
      }
      match opacity {
        Some(op) => obj["opacity"] = @json.Json::number(op)
        None => ()
      }
      match rotate {
        Some(deg) => obj["rotate"] = @json.Json::number(deg)
        None => ()
      }
      @json.Json::object(obj)
    }
    Rotate(degrees) =>
      @json.Json::object({
        "kind": @json.Json::string("rotate"),
        "degrees": @json.Json::number(degrees),
      })
    Presentation(style, anchor_id) => {
      let obj : Map[String, @json.Json] = Map([])
      obj["kind"] = @json.Json::string("presentation")
      obj["style"] = @json.Json::string(style.to_wire_string())
      match anchor_id {
        Some(aid) => obj["anchor_id"] = @json.Json::string(aid)
        None => ()
      }
      @json.Json::object(obj)
    }
    MatchedId(id) =>
      @json.Json::object({
        "kind": @json.Json::string("matched_id"),
        "id": @json.Json::string(id),
      })
    ContextMenu(items) =>
      @json.Json::object({
        "kind": @json.Json::string("context_menu"),
        "items": @json.Json::array(items.map(ContextMenuItem::to_json)),
      })
    Draggable(payload) =>
      @json.Json::object({
        "kind": @json.Json::string("draggable"),
        "payload": @json.Json::string(payload),
      })
    DropTarget(action) =>
      @json.Json::object({
        "kind": @json.Json::string("drop_target"),
        "action": @json.Json::string(action),
      })
  }
}

///|
pub fn encode_modifiers(modifiers : Array[Modifier]) -> @json.Json {
  @json.Json::array(modifiers.map(Modifier::to_json))
}
