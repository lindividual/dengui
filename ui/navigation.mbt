///|
/// Navigation destinations are ordinary buttons in a dedicated section.
/// That keeps event validation, localized labels and non-adaptive hosts on
/// the same path as any other action.
pub struct UiNavigation {
  priv title : UiText
  priv buttons : Array[UiButton]
  priv spec : NavigationSpec
  priv env : @core.Environment
  priv custom : UiSection?
  priv floating : Bool
}

///|
#derive(Eq, FromJson, ToJson)
priv struct NavigationSpec {
  section : String
  selected : String
  rail_width : Int32
  style : String?
  destinations : Array[String]?
}

///|
/// A typed destination. The reducer owns selection and may decline a change.
/// Use `ui_button` directly for an action with a confirmation.
pub fn[Event : ToJson] destination(
  id : String,
  label : UiText,
  event : Event,
  icon? : UiIcon,
  disabled~ : Bool = false,
) -> UiButton {
  ui_button(id, label, ui_event(event), icon~, disabled~)
}

///|
/// Choose between a bottom bar and a leading rail using the safe viewport.
/// The rail grows with the text size. The remaining space belongs to the
/// page, including both panes of a split detail.
pub fn navigation_rail_width(env : @core.Environment) -> Int32 {
  rail_width_for(env.safe_width(), env.font_scale)
}

///|
fn rail_width_for(width : Double, scale : Double) -> Int32 {
  let scale = scale.max(1.0)
  // Leave room for the default 804-unit list/detail pair before moving
  // the bar to the leading edge, so widening a tablet keeps both panes.
  if width >= 1024.0 * scale {
    (208.0 * scale).ceil().min(320.0).to_int()
  } else {
    0
  }
}

///|
/// Define the main destinations once for the built-in renderers. Provide
/// a distinct section ID and a stable button ID per destination. One
/// enabled destination must match `selected`. Keep this ID in your model
/// so a resize or a renderer change never dispatches a navigation event.
///
/// `@ui.navigation("routes", Literal("Library"), destinations, selected~, env~)`
pub fn navigation(
  id : String,
  title : UiText,
  destinations : Array[UiButton],
  selected~ : String,
  env~ : @core.Environment = @core.Environment::default(),
) -> UiNavigation {
  {
    title,
    buttons: destinations.copy(),
    spec: {
      section: id,
      selected,
      rail_width: navigation_rail_width(env),
      style: None,
      destinations: None,
    },
    env,
    custom: None,
    floating: false,
  }
}

///|
pub(all) enum UiNavigationStyle {
  Automatic
  TopBar
  BottomBar
  Sidebar
  Rail
  Tabs
  Menu
}

///|
fn NavigationSpec::width(
  self : NavigationSpec,
  width : Double,
  scale : Double,
) -> Int32 {
  match self.style {
    None => rail_width_for(width, scale)
    Some("sidebar") => (208.0 * scale.max(1.0)).ceil().min(320.0).to_int()
    Some("rail") => (80.0 * scale.max(1.0)).ceil().min(128.0).to_int()
    _ => 0
  }
}

///|
/// Placement is independent of destination identity and the content builder.
pub fn UiNavigation::style(
  self : UiNavigation,
  style : UiNavigationStyle,
) -> UiNavigation {
  let name = match style {
    Automatic => None
    TopBar => Some("top")
    BottomBar => Some("bottom")
    Sidebar => Some("sidebar")
    Rail => Some("rail")
    Tabs => Some("tabs")
    Menu => Some("menu")
  }
  let spec = { ..self.spec, style: name, }
  {
    ..self,
    floating: false,
    spec: {
      ..spec,
      rail_width: spec.width(self.env.safe_width(), self.env.font_scale),
    },
  }
}

///|
pub struct UiDestination {
  id : String
  selected : Bool
  disabled : Bool
  priv button : UiButton
}

///|
/// The original interactive label, including its icon and action.
pub fn UiDestination::label(self : UiDestination) -> UiNode {
  item(Button(self.button))
}

///|
/// Place every destination once. Extra controls keep their ordinary roles.
pub fn UiNavigation::content(
  self : UiNavigation,
  build : (Array[UiDestination]) -> UiNode,
) -> UiNavigation {
  let entries = self.buttons.map(b => UiDestination::{
    id: b.id,
    selected: b.id == self.spec.selected,
    disabled: b.disabled,
    button: b,
  })
  let ids = entries.map(it => it.id)
  let originals : Map[String, (UiButton, Bool)] = Map([])
  for entry in entries {
    originals[entry.id] = (entry.button, entry.selected)
  }
  let section = build(entries).compose_section(
    self.spec.section,
    Some(self.title),
    None,
    Some(originals),
  )
  {
    ..self,
    spec: { ..self.spec, destinations: Some(ids), },
    custom: Some(section),
    floating: false,
  }
}

///|
/// The standard app views supply their current window even when navigation
/// was constructed in a helper with no environment argument.
fn UiLayout::place_navigation(
  self : UiLayout,
  env : @core.Environment,
) -> UiLayout {
  guard self.navigation is Some(nav) else { return self }
  let width = nav.width(env.safe_width(), env.font_scale)
  { ..self, navigation: Some({ ..nav, rail_width: width, }), }
}

///|
fn NavigationSpec::includes(self : NavigationSpec, id : String) -> Bool {
  self.destinations.map(ids => ids.contains(id)).unwrap_or(true)
}

///|
/// The first group remains a normal one-section stack on older hosts.
/// Validate the extension before installing it or replacing live controls.
fn UiLayout::check_navigation(self : UiLayout) -> Result[Unit, String] {
  guard self.navigation is Some(nav) else { return Ok(()) }
  guard self.groups.get(0) is Some({ count: 1, columns: 1, .. }) &&
    self.screen.sections.get(0) is Some(section) &&
    nav.section == section.id &&
    section.header is Some(label) &&
    !text_is_empty(label) &&
    section.footer is None &&
    section.items.length() >= 2 &&
    (match nav.style {
      None =>
        nav.rail_width == 0 || (nav.rail_width >= 208 && nav.rail_width <= 320)
      Some("sidebar") => nav.rail_width >= 208 && nav.rail_width <= 320
      Some("rail") => nav.rail_width >= 80 && nav.rail_width <= 128
      Some("top" | "bottom" | "tabs" | "menu") => nav.rail_width == 0
      _ => false
    }) else {
    return Err("invalid navigation section")
  }
  let custom = nav.destinations is Some(_)
  guard custom == (section.composition is Some(_)) else {
    return Err("missing navigation content")
  }
  let expected : Map[String, Bool] = Map([])
  if nav.destinations is Some(ids) {
    guard ids.length() >= 2 && ids.length() <= 512 else {
      return Err("invalid destination count")
    }
    for id in ids {
      guard !expected.contains(id) else { return Err("repeated destination") }
      expected[id] = true
    }
  }
  let mut found = false
  for item in section.items {
    if custom && !(item is Button(b) && nav.includes(b.id)) {
      continue
    }
    guard item is Button(b) && b.role != Destructive && !text_is_empty(b.label) else {
      return Err("expected a labeled navigation destination")
    }
    if custom {
      guard expected.contains(b.id) else { return Err("repeated destination") }
      expected.remove(b.id)
    }
    if b.id == nav.selected {
      guard !b.disabled && !found else {
        return Err("expected one enabled navigation selection")
      }
      found = true
    }
  }
  if found && expected.is_empty() {
    Ok(())
  } else {
    Err("missing navigation selection")
  }
}
