///|
/// Platform selectors for reusable component styles.
pub(all) enum UiPlatform {
  Apple
  IOS
  MacOS
  Android
  Web
}

///|
/// Reusable platform variants for page styles, presets and other style values.
/// Unknown and headless hosts use the base value.
#derive(Eq, Debug)
pub struct UiPlatformStyle[T] {
  priv variants : Map[String, T]
}

///|
/// ```mbt check
/// test {
///   let cards = @ui.platform_style(@ui.UiStyle::default())
///     .on(Apple, s => { ..s, radius: 24, })
///     .on(MacOS, s => { ..s, gap: 12, })
///   let env = { ..@core.Environment::default(), os: "macos", }
///   assert_eq(cards.resolve(env).radius, 24)
///   assert_eq(cards.resolve(env).gap, 12)
/// }
/// ```
pub fn[T] platform_style(base : T) -> UiPlatformStyle[T] {
  { variants: { "base": base }, }
}

///|
fn[T] UiPlatformStyle::lookup(self : UiPlatformStyle[T], target : String) -> T {
  self.variants.get(target).unwrap_or(self.variants["base"])
}

///|
/// Apply a change to the current value for each matching target, in call order.
pub fn[T] UiPlatformStyle::on(
  self : UiPlatformStyle[T],
  platform : UiPlatform,
  change : (T) -> T,
) -> UiPlatformStyle[T] {
  let targets = match platform {
    Apple => ["ios", "macos"]
    IOS => ["ios"]
    MacOS => ["macos"]
    Android => ["android"]
    Web => ["web"]
  }
  let variants = self.variants.copy()
  for target in targets {
    variants[target] = change(self.lookup(target))
  }
  { variants, }
}

///|
pub fn[T] UiPlatformStyle::resolve(
  self : UiPlatformStyle[T],
  env : @core.Environment,
) -> T {
  self.lookup(env.os)
}

///|
/// Glass uses the system's interactive material on supported Apple systems.
/// The preset remains the fallback on other hosts and with reduced transparency.
pub(all) enum UiButtonMaterial {
  Solid
  Glass
}

///|
#derive(Eq, Debug, ToJson, FromJson)
priv struct ButtonLook {
  preset : String?
  material : String?
  radius : Int32?
  min_height : Int32?
  foreground : UiPaint?
  background : UiPaint?
}

///|
fn button_look(
  preset : UiControlStyle?,
  material : UiButtonMaterial?,
  radius : Int32?,
  min_height : Int32?,
  foreground : UiPaint?,
  background : UiPaint?,
) -> ButtonLook {
  {
    foreground, background,
    preset: preset.map(p => p.wire()),
    material: material.map(m => if m is Glass { "glass" } else { "solid" }),
    radius: radius.map(r => r.clamp(min=0, max=512)),
    min_height: min_height.map(h => h.clamp(min=0, max=512)),
  }
}

///|
fn ButtonLook::over(self : ButtonLook, base : ButtonLook) -> ButtonLook {
  {
    foreground: if self.foreground is Some(_) { self.foreground } else { base.foreground },
    background: if self.background is Some(_) { self.background } else { base.background },
    preset: if self.preset is Some(_) {
      self.preset
    } else {
      base.preset
    },
    material: if self.material is Some(_) {
      self.material
    } else {
      base.material
    },
    radius: if self.radius is Some(_) {
      self.radius
    } else {
      base.radius
    },
    min_height: if self.min_height is Some(_) {
      self.min_height
    } else {
      base.min_height
    },
  }
}

///|
/// Each target entry is already resolved. Hosts select a single record and
/// do not have to reproduce the cascade or know which parent supplied a field.
#derive(Eq, Debug)
pub struct UiButtonStyle {
  priv looks : UiPlatformStyle[ButtonLook]
}

///|
/// A sparse, reusable set of button properties, in logical units.
/// Optional Web foreground and background paints override the preset's colors
/// independently. Use .on(Web, ...) for explicit platform scoping.
pub fn button_style(
  preset? : UiControlStyle,
  material? : UiButtonMaterial,
  radius? : Int32,
  min_height? : Int32,
  foreground? : UiPaint,
  background? : UiPaint,
) -> UiButtonStyle {
  { looks: platform_style(button_look(preset, material, radius, min_height, foreground, background)), }
}

///|
/// Override only the specified properties. Later calls win for overlapping
/// targets. Apply Apple before IOS or MacOS for a more specific exception.
pub fn UiButtonStyle::on(
  self : UiButtonStyle,
  platform : UiPlatform,
  preset? : UiControlStyle,
  material? : UiButtonMaterial,
  radius? : Int32,
  min_height? : Int32,
  foreground? : UiPaint,
  background? : UiPaint,
) -> UiButtonStyle {
  let patch = button_look(preset, material, radius, min_height, foreground, background)
  { looks: self.looks.on(platform, prior => patch.over(prior)), }
}

///|
fn UiButtonStyle::over(
  self : UiButtonStyle,
  base : UiButtonStyle?,
) -> UiButtonStyle {
  guard base is Some(parent) else { return self }
  let variants = Map([])
  for key in ["base", "ios", "macos", "android", "web"] {
    if self.looks.variants.contains(key) || parent.looks.variants.contains(key) {
      variants[key] = self.looks.lookup(key).over(parent.looks.lookup(key))
    }
  }
  { looks: { variants, }, }
}

///|
fn read_button_style(raw : Json) -> UiButtonStyle? {
  let looks : Map[String, ButtonLook] = @json.from_json(raw) catch {
    _ => return None
  }
  guard looks.contains("base") else { return None }
  for key, v in looks {
    if v.foreground is Some(p) && !p.valid() { return None }
    if v.background is Some(p) && !p.valid() { return None }
    guard key is ("base" | "ios" | "macos" | "android" | "web") &&
      v.preset is (None | Some("automatic" | "plain" | "outlined" | "filled")) &&
      v.material is (None | Some("solid" | "glass")) &&
      v.radius.unwrap_or(0) is (0..<=512) &&
      v.min_height.unwrap_or(0) is (0..<=512) else {
      return None
    }
  }
  Some({ looks: { variants: looks, }, })
}

///|
/// Theme rules are defaults for semantic button items. Navigation choices,
/// menu entries and row accessories retain their own presentation.
#derive(Eq, Debug)
pub struct UiTheme {
  priv buttons : Map[String, UiButtonStyle]
}

///|
pub fn theme() -> UiTheme {
  { buttons: {}, }
}

///|
/// Set defaults for one button role without mutating the original theme.
pub fn UiTheme::button(
  self : UiTheme,
  role : UiButtonRole,
  style : UiButtonStyle,
) -> UiTheme {
  let buttons = self.buttons.copy()
  buttons[role.to_wire()] = style.over(buttons.get(role.to_wire()))
  { buttons, }
}

///|
/// Scope a reusable style to the button or the buttons under a container.
pub fn UiNode::button_style(self : UiNode, style : UiButtonStyle) -> UiNode {
  { ..self, buttons: Some(style.over(self.buttons)), }
}

///|
fn UiSection::inherit_buttons(self : UiSection, theme : UiTheme) -> UiSection {
  let mut styles = None
  for item in self.items {
    if item is Button(b) && theme.buttons.get(b.role.to_wire()) is Some(rule) {
      let next = match styles {
        None => self.button_styles.copy()
        Some(m) => m
      }
      next[b.id] = match self.button_styles.get(b.id) {
        Some(child) => child.over(Some(rule))
        None => rule
      }
      styles = Some(next)
    }
  }
  guard styles is Some(button_styles) else { return self }
  // Older .style(...) scopes are stored only on the flattened control.
  // Preserve the preset when a role theme supplies other properties.
  fn apply_preset(node : NodeSpec) -> Unit {
    if node.control is Some(control) &&
      control.style != "automatic" &&
      node.slot >= 0 &&
      node.slot < self.items.length() &&
      self.items[node.slot] is Button(b) &&
      !self.button_styles.contains(b.id) &&
      button_styles.get(b.id) is Some(rule) {
      let variants = rule.looks.variants.map((_, v) => {
        ..v,
        preset: Some(control.style),
      })
      button_styles[b.id] = { looks: { variants, }, }
    }
    for child in node.children {
      apply_preset(child)
    }
  }
  if self.composition is Some(root) {
    apply_preset(root)
  }
  { ..self, button_styles, }
}

///|
/// Supply defaults below page and composition overrides. Apply after
/// constructing the page, including any presented detail or sheet.
pub fn UiLayout::with_theme(self : UiLayout, theme : UiTheme) -> UiLayout {
  let screen = self.screen
  let sections = screen.sections.map(s => {
    if (self.navigation is Some(nav) && nav.section == s.id) ||
      (self.floating_bars is Some({ toolbar: Some(id), .. }) && id == s.id) {
      s
    } else {
      s.inherit_buttons(theme)
    }
  })
  let sheets = screen.sheets.map(sheet => {
    ..sheet,
    sections: sheet.sections.map(s => s.inherit_buttons(theme)),
  })
  { ..self, screen: { ..screen, sections, sheets, }, }
}
