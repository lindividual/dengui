///|
/// Declarative animation timing curve for `UiModifier::Animate` and
/// `UiModifier::Transition`.
#derive(Eq, Debug)
pub(all) enum UiAnimCurve {
  Linear
  EaseIn
  EaseOut
  EaseInOut
  Spring(stiffness~ : Double, damping~ : Double)
}

///|
/// Semantic accessibility role for `UiModifier::Accessibility`.
#derive(Eq, Debug)
pub(all) enum UiA11yRole {
  Button
  Header
  Link
  Image
  Summary
}

///|
/// Deterministic, outer-to-inner Compose-style modifiers for `UiNode`.
/// All visual, sizing, spacing, transform, micro-interaction, and declarative
/// animation modifiers flow through this single ordered chain across Apple
/// (SwiftUI), Android (Jetpack Compose), and Web (DOM/CSS).
#derive(Eq, Debug)
pub(all) enum UiModifier {
  Padding(top~ : Int32, trailing~ : Int32, bottom~ : Int32, leading~ : Int32)
  Background(UiPaint)
  Gradient(UiGradient)
  Material(UiMaterial)
  Border(paint~ : UiPaint, width~ : Int32, radius~ : Int32)
  ClipRounded(Int32)
  ClipCircle
  Shadow(Int32)
  Size(width~ : Int32?, height~ : Int32?)
  MinSize(width~ : Int32?, height~ : Int32?)
  MaxSize(width~ : Int32?, height~ : Int32?)
  AspectRatio(Double)
  Opacity(Double)
  Offset(x~ : Int32, y~ : Int32)
  Scale(Double)
  Rotation(Double)
  OnTap(id~ : String, action~ : UiAction)
  ContextMenu(Array[UiButton])
  SwipeActions(leading~ : Array[UiButton], trailing~ : Array[UiButton])
  Animate(ms~ : Int32, curve~ : UiAnimCurve)
  Transition(
    fade~ : Bool,
    slide_x~ : Int32,
    slide_y~ : Int32,
    scale~ : Double,
    ms~ : Int32,
    curve~ : UiAnimCurve,
  )
  MatchedId(id~ : String, group~ : String)
  Draggable(id~ : String, drag_type~ : String, payload~ : String)
  DropTarget(id~ : String, accepts~ : Array[String], on_drop~ : UiAction?)
  HostBind(Array[UiHostBinding])
  Effect(
    id~ : String,
    uniforms~ : Array[UiShaderUniform],
    bindings~ : Array[UiHostBinding],
  )
  SafeAreaInset(top~ : Bool, trailing~ : Bool, bottom~ : Bool, leading~ : Bool)
  HoverStyle(background~ : UiPaint?, scale~ : Double?, opacity~ : Double?)
  Accessibility(label~ : UiText?, hint~ : UiText?, role~ : UiA11yRole?)
}

///|
#derive(Eq, Debug, FromJson, ToJson)
priv struct ModifierSpec {
  kind : String
  top : Int32?
  trailing : Int32?
  bottom : Int32?
  leading : Int32?
  paint : UiPaint?
  gradient : GradientSpec?
  material : String?
  width : Int32?
  height : Int32?
  radius : Int32?
  elevation : Int32?
  ratio : Double?
  alpha : Double?
  x : Int32?
  y : Int32?
  factor : Double?
  degrees : Double?
  id : String?
  action : Json?
  actions : Array[Json]?
  leading_actions : Array[Json]?
  trailing_actions : Array[Json]?
  ms : Int32?
  curve : String?
  stiffness : Double?
  damping : Double?
  fade : Bool?
  group : String?
  drag_type : String?
  payload : String?
  accepts : Array[String]?
  bindings : Array[HostBindingSpec]?
  uniforms : Array[ShaderUniformSpec]?
  safe_top : Bool?
  safe_trailing : Bool?
  safe_bottom : Bool?
  safe_leading : Bool?
  label : Json?
  hint : Json?
  role : String?
}

///|
fn empty_modifier_spec(kind : String) -> ModifierSpec {
  {
    kind,
    top: None,
    trailing: None,
    bottom: None,
    leading: None,
    paint: None,
    gradient: None,
    material: None,
    width: None,
    height: None,
    radius: None,
    elevation: None,
    ratio: None,
    alpha: None,
    x: None,
    y: None,
    factor: None,
    degrees: None,
    id: None,
    action: None,
    actions: None,
    leading_actions: None,
    trailing_actions: None,
    ms: None,
    curve: None,
    stiffness: None,
    damping: None,
    fade: None,
    group: None,
    drag_type: None,
    payload: None,
    accepts: None,
    bindings: None,
    uniforms: None,
    safe_top: None,
    safe_trailing: None,
    safe_bottom: None,
    safe_leading: None,
    label: None,
    hint: None,
    role: None,
  }
}

///|
fn anim_curve_wire(curve : UiAnimCurve) -> (String, Double?, Double?) {
  match curve {
    Linear => ("linear", None, None)
    EaseIn => ("ease_in", None, None)
    EaseOut => ("ease_out", None, None)
    EaseInOut => ("ease_in_out", None, None)
    Spring(stiffness~, damping~) =>
      (
        "spring",
        Some(stiffness.clamp(min=10.0, max=2000.0)),
        Some(damping.clamp(min=1.0, max=100.0)),
      )
  }
}

///|
fn valid_anim_curve(
  curve : String?,
  ms : Int32?,
  stiffness : Double?,
  damping : Double?,
) -> Bool {
  match curve {
    Some("linear" | "ease_in" | "ease_out" | "ease_in_out") =>
      ms.map(v => v >= 0 && v <= 5000).unwrap_or(false)
    Some("spring") =>
      ms.map(v => v >= 0 && v <= 5000).unwrap_or(true) &&
      stiffness
        .map(v => !v.is_nan() && !v.is_inf() && v >= 10.0 && v <= 2000.0)
        .unwrap_or(false) &&
      damping
        .map(v => !v.is_nan() && !v.is_inf() && v >= 1.0 && v <= 100.0)
        .unwrap_or(false)
    _ => false
  }
}

///|
fn valid_modifier_buttons(
  raw : Array[Json],
  max_count : Int,
  seen : Map[String, Bool],
) -> Bool {
  if raw.length() > max_count {
    return false
  }
  for item in raw {
    match UiButton::from_json_value(item) {
      Ok(btn) => {
        if !valid_slot_ident(btn.id) || seen.contains(btn.id) {
          return false
        }
        seen[btn.id] = true
      }
      Err(_) => return false
    }
  }
  true
}

///|
fn ModifierSpec::from_ui(m : UiModifier) -> ModifierSpec {
  match m {
    Padding(top~, trailing~, bottom~, leading~) =>
      {
        ..empty_modifier_spec("padding"),
        top: Some(top.clamp(min=0, max=512)),
        trailing: Some(trailing.clamp(min=0, max=512)),
        bottom: Some(bottom.clamp(min=0, max=512)),
        leading: Some(leading.clamp(min=0, max=512)),
      }
    Background(p) => { ..empty_modifier_spec("background"), paint: Some(p) }
    Gradient(g) =>
      {
        ..empty_modifier_spec("gradient"),
        gradient: Some(GradientSpec::from_ui(g)),
      }
    Material(mat) => {
      let wire = match mat {
        Thin => "thin"
        Regular => "regular"
        Thick => "thick"
      }
      { ..empty_modifier_spec("material"), material: Some(wire) }
    }
    Border(paint~, width~, radius~) =>
      {
        ..empty_modifier_spec("border"),
        paint: Some(paint),
        width: Some(width.clamp(min=1, max=16)),
        radius: Some(radius.clamp(min=0, max=512)),
      }
    ClipRounded(r) =>
      {
        ..empty_modifier_spec("clip_rounded"),
        radius: Some(r.clamp(min=0, max=512)),
      }
    ClipCircle => empty_modifier_spec("clip_circle")
    Shadow(level) =>
      {
        ..empty_modifier_spec("shadow"),
        elevation: Some(level.clamp(min=0, max=3)),
      }
    Size(width~, height~) =>
      {
        ..empty_modifier_spec("size"),
        width: width.map(v => v.clamp(min=0, max=8192)),
        height: height.map(v => v.clamp(min=0, max=8192)),
      }
    MinSize(width~, height~) =>
      {
        ..empty_modifier_spec("min_size"),
        width: width.map(v => v.clamp(min=0, max=8192)),
        height: height.map(v => v.clamp(min=0, max=8192)),
      }
    MaxSize(width~, height~) =>
      {
        ..empty_modifier_spec("max_size"),
        width: width.map(v => v.clamp(min=0, max=8192)),
        height: height.map(v => v.clamp(min=0, max=8192)),
      }
    AspectRatio(r) =>
      {
        ..empty_modifier_spec("aspect_ratio"),
        ratio: Some(r.clamp(min=0.05, max=20.0)),
      }
    Opacity(a) =>
      { ..empty_modifier_spec("opacity"), alpha: Some(a.clamp(min=0.0, max=1.0)) }
    Offset(x~, y~) =>
      {
        ..empty_modifier_spec("offset"),
        x: Some(x.clamp(min=-2048, max=2048)),
        y: Some(y.clamp(min=-2048, max=2048)),
      }
    Scale(f) =>
      {
        ..empty_modifier_spec("scale"),
        factor: Some(f.clamp(min=0.01, max=10.0)),
      }
    Rotation(deg) =>
      {
        ..empty_modifier_spec("rotation"),
        degrees: Some(deg.clamp(min=-3600.0, max=3600.0)),
      }
    OnTap(id~, action~) =>
      {
        ..empty_modifier_spec("on_tap"),
        id: Some(id),
        action: Some(action.to_json_value()),
      }
    ContextMenu(btns) =>
      {
        ..empty_modifier_spec("context_menu"),
        actions: Some(btns.map(UiButton::to_json_value)),
      }
    SwipeActions(leading~, trailing~) =>
      {
        ..empty_modifier_spec("swipe_actions"),
        leading_actions: if leading.is_empty() {
          None
        } else {
          Some(leading.map(UiButton::to_json_value))
        },
        trailing_actions: if trailing.is_empty() {
          None
        } else {
          Some(trailing.map(UiButton::to_json_value))
        },
      }
    Animate(ms~, curve~) => {
      let (wire_curve, stiffness, damping) = anim_curve_wire(curve)
      {
        ..empty_modifier_spec("animate"),
        ms: Some(ms.clamp(min=0, max=5000)),
        curve: Some(wire_curve),
        stiffness,
        damping,
      }
    }
    Transition(fade~, slide_x~, slide_y~, scale~, ms~, curve~) => {
      let (wire_curve, stiffness, damping) = anim_curve_wire(curve)
      {
        ..empty_modifier_spec("transition"),
        fade: Some(fade),
        x: Some(slide_x.clamp(min=-512, max=512)),
        y: Some(slide_y.clamp(min=-512, max=512)),
        factor: Some(scale.clamp(min=0.1, max=2.0)),
        ms: Some(ms.clamp(min=0, max=5000)),
        curve: Some(wire_curve),
        stiffness,
        damping,
      }
    }
    MatchedId(id~, group~) =>
      { ..empty_modifier_spec("matched_id"), id: Some(id), group: Some(group) }
    Draggable(id~, drag_type~, payload~) =>
      {
        ..empty_modifier_spec("draggable"),
        id: Some(id),
        drag_type: Some(drag_type),
        payload: Some(payload),
      }
    DropTarget(id~, accepts~, on_drop~) =>
      {
        ..empty_modifier_spec("drop_target"),
        id: Some(id),
        accepts: Some(accepts.copy()),
        action: on_drop.map(UiAction::to_json_value),
      }
    HostBind(bindings) =>
      {
        ..empty_modifier_spec("host_bind"),
        bindings: Some(bindings.map(HostBindingSpec::from_ui)),
      }
    Effect(id~, uniforms~, bindings~) =>
      {
        ..empty_modifier_spec("effect"),
        id: Some(id),
        uniforms: if uniforms.is_empty() {
          None
        } else {
          Some(uniforms.map(ShaderUniformSpec::from_ui))
        },
        bindings: if bindings.is_empty() {
          None
        } else {
          Some(bindings.map(HostBindingSpec::from_ui))
        },
      }
    SafeAreaInset(top~, trailing~, bottom~, leading~) =>
      {
        ..empty_modifier_spec("safe_area_inset"),
        safe_top: if top { Some(true) } else { None },
        safe_trailing: if trailing { Some(true) } else { None },
        safe_bottom: if bottom { Some(true) } else { None },
        safe_leading: if leading { Some(true) } else { None },
      }
    HoverStyle(background~, scale~, opacity~) =>
      {
        ..empty_modifier_spec("hover_style"),
        paint: background,
        factor: scale.map(v => v.clamp(min=0.01, max=10.0)),
        alpha: opacity.map(v => v.clamp(min=0.0, max=1.0)),
      }
    Accessibility(label~, hint~, role~) =>
      {
        ..empty_modifier_spec("accessibility"),
        label: label.map(UiText::to_json_value),
        hint: hint.map(UiText::to_json_value),
        role: role.map(fn(r) {
          match r {
            Button => "button"
            Header => "header"
            Link => "link"
            Image => "image"
            Summary => "summary"
          }
        }),
      }
  }
}

///|
fn ModifierSpec::valid(
  self : ModifierSpec,
  passive : Bool,
  allow_interactive_slot~ : Bool = false,
) -> Bool {
  match self.kind {
    "padding" =>
      self.top.map(v => v >= 0 && v <= 512).unwrap_or(true) &&
      self.trailing.map(v => v >= 0 && v <= 512).unwrap_or(true) &&
      self.bottom.map(v => v >= 0 && v <= 512).unwrap_or(true) &&
      self.leading.map(v => v >= 0 && v <= 512).unwrap_or(true)
    "background" => self.paint.map(p => p.valid()).unwrap_or(false)
    "gradient" => self.gradient.map(GradientSpec::valid).unwrap_or(false)
    "material" =>
      self.material
        .map(m => m is ("thin" | "regular" | "thick"))
        .unwrap_or(false)
    "border" =>
      self.paint.map(p => p.valid()).unwrap_or(false) &&
      self.width.map(v => v >= 1 && v <= 16).unwrap_or(true) &&
      self.radius.map(v => v >= 0 && v <= 512).unwrap_or(true)
    "clip_rounded" => self.radius.map(v => v >= 0 && v <= 512).unwrap_or(false)
    "clip_circle" => true
    "shadow" => self.elevation.map(v => v >= 0 && v <= 3).unwrap_or(false)
    "size" | "min_size" | "max_size" =>
      (self.width is Some(_) || self.height is Some(_)) &&
      self.width.map(v => v >= 0 && v <= 8192).unwrap_or(true) &&
      self.height.map(v => v >= 0 && v <= 8192).unwrap_or(true)
    "aspect_ratio" =>
      self.ratio
        .map(v => !v.is_nan() && !v.is_inf() && v >= 0.05 && v <= 20.0)
        .unwrap_or(false)
    "opacity" =>
      self.alpha
        .map(v => !v.is_nan() && !v.is_inf() && v >= 0.0 && v <= 1.0)
        .unwrap_or(false)
    "offset" =>
      self.x.map(v => v >= -2048 && v <= 2048).unwrap_or(true) &&
      self.y.map(v => v >= -2048 && v <= 2048).unwrap_or(true)
    "scale" =>
      self.factor
        .map(v => !v.is_nan() && !v.is_inf() && v >= 0.01 && v <= 10.0)
        .unwrap_or(false)
    "rotation" =>
      self.degrees
        .map(v => !v.is_nan() && !v.is_inf() && v >= -3600.0 && v <= 3600.0)
        .unwrap_or(false)
    "on_tap" =>
      if passive && !allow_interactive_slot {
        false
      } else {
        match (self.id, self.action) {
          (Some(id), Some(raw_act)) =>
            valid_slot_ident(id) && UiAction::from_json_value(raw_act) is Ok(_)
          _ => false
        }
      }
    "context_menu" =>
      if passive && !allow_interactive_slot {
        false
      } else {
        match self.actions {
          Some(arr) =>
            !arr.is_empty() && valid_modifier_buttons(arr, 16, Map([]))
          None => false
        }
      }
    "swipe_actions" =>
      if passive {
        false
      } else {
        let leading = self.leading_actions.unwrap_or([])
        let trailing = self.trailing_actions.unwrap_or([])
        if leading.is_empty() && trailing.is_empty() {
          false
        } else {
          let seen : Map[String, Bool] = Map([])
          valid_modifier_buttons(leading, 4, seen) &&
          valid_modifier_buttons(trailing, 4, seen)
        }
      }
    "animate" =>
      valid_anim_curve(self.curve, self.ms, self.stiffness, self.damping)
    "transition" =>
      valid_anim_curve(self.curve, self.ms, self.stiffness, self.damping) &&
      self.x.map(v => v >= -512 && v <= 512).unwrap_or(true) &&
      self.y.map(v => v >= -512 && v <= 512).unwrap_or(true) &&
      self.factor
        .map(v => !v.is_nan() && !v.is_inf() && v >= 0.1 && v <= 2.0)
        .unwrap_or(true)
    "matched_id" =>
      match (self.id, self.group) {
        (Some(id), Some(group)) =>
          valid_slot_ident(id) && valid_slot_ident(group)
        (Some(id), None) => valid_slot_ident(id)
        _ => false
      }
    "draggable" =>
      if passive {
        false
      } else {
        match (self.id, self.drag_type, self.payload) {
          (Some(id), Some(dt), Some(payload)) =>
            valid_slot_ident(id) &&
            !dt.trim().is_empty() &&
            dt.length() <= 64 &&
            single_line(dt) &&
            payload.length() <= 4096
          _ => false
        }
      }
    "drop_target" =>
      if passive {
        false
      } else {
        match (self.id, self.accepts) {
          (Some(id), Some(arr)) =>
            if !valid_slot_ident(id) || arr.is_empty() || arr.length() > 16 {
              false
            } else {
              let mut ok = true
              for dt in arr {
                if dt.trim().is_empty() || dt.length() > 64 || !single_line(dt) {
                  ok = false
                  break
                }
              }
              let act_ok = match self.action {
                None => true
                Some(raw_act) => UiAction::from_json_value(raw_act) is Ok(_)
              }
              ok && act_ok
            }
          _ => false
        }
      }
    "host_bind" =>
      match self.bindings {
        Some(arr) if !arr.is_empty() && arr.length() <= 16 => {
          let mut ok = true
          for b in arr {
            if !b.valid() {
              ok = false
              break
            }
          }
          ok
        }
        _ => false
      }
    "effect" =>
      match self.id {
        Some(id) if valid_slot_ident(id) => {
          let mut ok = true
          if self.uniforms is Some(us) {
            if us.length() > 16 {
              ok = false
            } else {
              let seen : Map[String, Bool] = Map([])
              for u in us {
                if !u.valid() || seen.contains(u.name) {
                  ok = false
                  break
                }
                seen[u.name] = true
              }
            }
          }
          if ok && self.bindings is Some(bs) {
            if bs.length() > 8 {
              ok = false
            } else {
              for b in bs {
                if !b.valid() {
                  ok = false
                  break
                }
              }
            }
          }
          ok
        }
        _ => false
      }
    "safe_area_inset" =>
      self.safe_top == Some(true) ||
      self.safe_trailing == Some(true) ||
      self.safe_bottom == Some(true) ||
      self.safe_leading == Some(true)
    "hover_style" =>
      (self.paint is Some(_) || self.factor is Some(_) || self.alpha is Some(_)) &&
      self.paint.map(p => p.valid()).unwrap_or(true) &&
      self.factor
        .map(v => !v.is_nan() && !v.is_inf() && v >= 0.01 && v <= 10.0)
        .unwrap_or(true) &&
      self.alpha
        .map(v => !v.is_nan() && !v.is_inf() && v >= 0.0 && v <= 1.0)
        .unwrap_or(true)
    "accessibility" =>
      (self.label is Some(_) || self.hint is Some(_) || self.role is Some(_)) &&
      self.label
        .map(raw => UiText::from_json_value(raw) is Ok(_))
        .unwrap_or(true) &&
      self.hint
        .map(raw => UiText::from_json_value(raw) is Ok(_))
        .unwrap_or(true) &&
      self.role
        .map(r => r is ("button" | "header" | "link" | "image" | "summary"))
        .unwrap_or(true)
    _ => false
  }
}

///|
/// Append one or more ordered `UiModifier` entries (applied outer-to-inner).
pub fn UiNode::modify(self : UiNode, mods : Array[UiModifier]) -> UiNode {
  if mods.is_empty() {
    return self
  }
  let next : Array[ModifierSpec] = match self.spec.modifiers {
    Some(existing) => existing.copy()
    None => []
  }
  for m in mods {
    next.push(ModifierSpec::from_ui(m))
  }
  { ..self, spec: { ..self.spec, modifiers: Some(next) } }
}

///|
/// Append symmetric horizontal/vertical padding in modifier chain order.
pub fn UiNode::padding(self : UiNode, x~ : Int32 = 0, y~ : Int32 = 0) -> UiNode {
  self.modify([Padding(top=y, trailing=x, bottom=y, leading=x)])
}

///|
/// Append logical edge padding (leading/trailing flip automatically in RTL).
pub fn UiNode::padding_edges(
  self : UiNode,
  top~ : Int32 = 0,
  trailing~ : Int32 = 0,
  bottom~ : Int32 = 0,
  leading~ : Int32 = 0,
) -> UiNode {
  self.modify([Padding(top~, trailing~, bottom~, leading~)])
}

///|
/// Append a solid background paint modifier.
pub fn UiNode::background(self : UiNode, paint : UiPaint) -> UiNode {
  self.modify([Background(paint)])
}

///|
/// Append a linear or radial gradient background modifier.
pub fn UiNode::background_gradient(
  self : UiNode,
  gradient : UiGradient,
) -> UiNode {
  self.modify([Gradient(gradient)])
}

///|
/// Append a semantic backdrop material modifier (`Thin`, `Regular`, `Thick`).
pub fn UiNode::material(self : UiNode, material : UiMaterial) -> UiNode {
  self.modify([Material(material)])
}

///|
/// Append a border modifier with width (`1..16`) and corner radius (`0..512`).
pub fn UiNode::border(
  self : UiNode,
  paint : UiPaint,
  width~ : Int32 = 1,
  radius~ : Int32 = 0,
) -> UiNode {
  self.modify([Border(paint~, width~, radius~)])
}

///|
/// Clip the node to a rounded rectangle (`0..512`).
pub fn UiNode::clip_rounded(self : UiNode, radius : Int32) -> UiNode {
  self.modify([ClipRounded(radius)])
}

///|
/// Alias for `clip_rounded(radius)`.
pub fn UiNode::radius(self : UiNode, radius : Int32) -> UiNode {
  self.clip_rounded(radius)
}

///|
/// Clip the node to a circle/capsule.
pub fn UiNode::clip_circle(self : UiNode) -> UiNode {
  self.modify([ClipCircle])
}

///|
/// Apply a semantic elevation shadow (`0..3`) in modifier chain order.
pub fn UiNode::shadow(self : UiNode, level : Int32) -> UiNode {
  self.modify([Shadow(level)])
}

///|
/// Alias for `shadow(level)`.
pub fn UiNode::elevation(self : UiNode, level : Int32) -> UiNode {
  self.shadow(level)
}

///|
/// Apply explicit width and/or height (`0..8192`) in modifier chain order.
pub fn UiNode::size(
  self : UiNode,
  width? : Int32,
  height? : Int32,
) -> UiNode {
  self.modify([Size(width~, height~)])
}

///|
/// Apply explicit width (`0..8192`).
pub fn UiNode::width(self : UiNode, width : Int32) -> UiNode {
  self.modify([Size(width=Some(width), height=None)])
}

///|
/// Apply explicit height (`0..8192`).
pub fn UiNode::height(self : UiNode, height : Int32) -> UiNode {
  self.modify([Size(width=None, height=Some(height))])
}

///|
/// Apply minimum width/height constraints (`0..8192`).
pub fn UiNode::min_size(
  self : UiNode,
  width? : Int32,
  height? : Int32,
) -> UiNode {
  self.modify([MinSize(width~, height~)])
}

///|
/// Apply maximum width/height constraints (`0..8192`).
pub fn UiNode::max_size(
  self : UiNode,
  width? : Int32,
  height? : Int32,
) -> UiNode {
  self.modify([MaxSize(width~, height~)])
}

///|
/// Constrain node aspect ratio (`width / height`, `0.05..20.0`).
pub fn UiNode::aspect_ratio(self : UiNode, ratio : Double) -> UiNode {
  self.modify([AspectRatio(ratio)])
}

///|
/// Set node opacity (`0.0..1.0`).
pub fn UiNode::opacity(self : UiNode, alpha : Double) -> UiNode {
  self.modify([Opacity(alpha)])
}

///|
/// Offset the node visually in logical units (`-2048..2048`).
pub fn UiNode::offset(self : UiNode, x~ : Int32 = 0, y~ : Int32 = 0) -> UiNode {
  self.modify([Offset(x~, y~)])
}

///|
/// Scale the node uniformly (`0.01..10.0`).
pub fn UiNode::scale(self : UiNode, factor : Double) -> UiNode {
  self.modify([Scale(factor)])
}

///|
/// Rotate the node in degrees (`-3600.0..3600.0`).
pub fn UiNode::rotation(self : UiNode, degrees : Double) -> UiNode {
  self.modify([Rotation(degrees)])
}

///|
/// Make any `UiNode` subtree tappable with a semantic `id` discoverable by
/// `UiSession` / `dengui inspect`.
pub fn UiNode::on_tap(self : UiNode, id : String, action : UiAction) -> UiNode {
  self.modify([OnTap(id~, action~)])
}

///|
/// Attach a native context menu (long-press on mobile, right-click on desktop/web)
/// whose actions are also discoverable and activatable via `UiSession`.
pub fn UiNode::context_menu(self : UiNode, actions : Array[UiButton]) -> UiNode {
  if actions.is_empty() {
    return self
  }
  self.modify([ContextMenu(actions)])
}

///|
/// Attach native leading/trailing swipe action buttons to a `UiNode`.
/// All swipe action buttons are discoverable and activatable via `UiSession`.
pub fn UiNode::swipe_actions(
  self : UiNode,
  leading~ : Array[UiButton] = [],
  trailing~ : Array[UiButton] = [],
) -> UiNode {
  if leading.is_empty() && trailing.is_empty() {
    return self
  }
  self.modify([SwipeActions(leading~, trailing~)])
}

///|
/// Declaratively animate visual/layout property changes on this `UiNode`
/// natively on the host (SwiftUI `.animation`, Compose animation specs, Web CSS
/// `transition`).
pub fn UiNode::animate(
  self : UiNode,
  ms~ : Int32 = 220,
  curve~ : UiAnimCurve = EaseOut,
) -> UiNode {
  self.modify([Animate(ms~, curve~)])
}

///|
/// Declaratively animate property changes using a spring curve (`stiffness`, `damping`).
pub fn UiNode::animate_spring(
  self : UiNode,
  stiffness~ : Double = 300.0,
  damping~ : Double = 24.0,
) -> UiNode {
  self.modify([Animate(ms=0, curve=Spring(stiffness~, damping~))])
}

///|
/// Declaratively animate insertion/removal of this `UiNode` with fade, slide,
/// and/or scale transitions.
pub fn UiNode::transition(
  self : UiNode,
  fade~ : Bool = true,
  slide_x~ : Int32 = 0,
  slide_y~ : Int32 = 0,
  scale~ : Double = 1.0,
  ms~ : Int32 = 220,
  curve~ : UiAnimCurve = EaseOut,
) -> UiNode {
  self.modify([Transition(fade~, slide_x~, slide_y~, scale~, ms~, curve~)])
}

///|
/// Tag a `UiNode` with a shared-element transition identity (`matchedGeometryEffect`
/// on Apple, shared-element key on Android, `view-transition-name` on Web).
pub fn UiNode::matched_id(
  self : UiNode,
  id : String,
  group~ : String = "default",
) -> UiNode {
  self.modify([MatchedId(id~, group~)])
}

///|
/// Make this `UiNode` a native drag source with semantic `id`, `payload`, and
/// `drag_type` (default `"item"`). Discoverable by `UiSession` for headless drop.
pub fn UiNode::draggable(
  self : UiNode,
  id : String,
  payload : String,
  drag_type~ : String = "item",
) -> UiNode {
  self.modify([Draggable(id~, drag_type~, payload~)])
}

///|
/// Make this `UiNode` a native drop target accepting one or more `drag_type`s.
/// When `on_drop` is omitted, hosts emit `$dengui_input` (`kind: "drop"`)
/// decoded as `UiInput::Drop(payload~, drag_type~, source_id~)`.
pub fn UiNode::drop_target(
  self : UiNode,
  id : String,
  accepts~ : Array[String] = ["item"],
  on_drop? : UiAction,
) -> UiNode {
  self.modify([DropTarget(id~, accepts~, on_drop~)])
}

///|
/// Attach one or more host-local reactive variable bindings evaluated at 120 Hz
/// on the host UI thread without synchronous FFI round-trips.
pub fn UiNode::bind_host_vars(
  self : UiNode,
  bindings : Array[UiHostBinding],
) -> UiNode {
  if bindings.is_empty() {
    return self
  }
  self.modify([HostBind(bindings.copy())])
}

///|
/// Convenience helper to attach a single `UiHostBinding`.
pub fn UiNode::bind_host_var(
  self : UiNode,
  binding : UiHostBinding,
) -> UiNode {
  self.modify([HostBind([binding])])
}

///|
/// Wrap this `UiNode` subtree in a declarative native shader/filter effect
/// (Apple Metal `ShaderLibrary`, Android AGSL `RuntimeShader`, Web CSS/SVG/WebGL
/// effect hook) with optional static `uniforms` and reactive `bindings`.
pub fn UiNode::effect(
  self : UiNode,
  id : String,
  uniforms~ : Array[UiShaderUniform] = [],
  bindings~ : Array[UiHostBinding] = [],
) -> UiNode {
  self.modify([Effect(id~, uniforms=uniforms.copy(), bindings=bindings.copy())])
}

///|
/// Add native system safe-area inset padding on the specified edges
/// (defaults to all four edges).
pub fn UiNode::safe_area_inset(
  self : UiNode,
  top~ : Bool = true,
  trailing~ : Bool = true,
  bottom~ : Bool = true,
  leading~ : Bool = true,
) -> UiNode {
  if !top && !trailing && !bottom && !leading {
    return self
  }
  self.modify([SafeAreaInset(top~, trailing~, bottom~, leading~)])
}

///|
/// Apply declarative hover visual feedback (pointer/mouse devices) without
/// round-tripping to the core.
pub fn UiNode::hover_style(
  self : UiNode,
  background? : UiPaint,
  scale? : Double,
  opacity? : Double,
) -> UiNode {
  if background is None && scale is None && opacity is None {
    return self
  }
  self.modify([HoverStyle(background~, scale~, opacity~)])
}

///|
/// Attach semantic accessibility metadata (`label`, `hint`, `role`) mapped
/// to SwiftUI accessibility modifiers, Compose `semantics`, and Web ARIA.
pub fn UiNode::accessibility(
  self : UiNode,
  label? : UiText,
  hint? : UiText,
  role? : UiA11yRole,
) -> UiNode {
  if label is None && hint is None && role is None {
    return self
  }
  self.modify([Accessibility(label~, hint~, role~)])
}
