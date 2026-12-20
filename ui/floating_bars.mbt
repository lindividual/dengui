///|
/// Opt in to the host's floating bottom bar. A custom composition keeps
/// its original layout. Calling style or content later replaces this choice.
pub fn UiNavigation::floating(self : UiNavigation) -> UiNavigation {
  if self.custom is Some(_) {
    self
  } else {
    { ..self.style(BottomBar), floating: true, }
  }
}

///|
/// Contextual commands for the bottom safe area of a page.
pub struct UiFloatingToolbar {
  priv section : UiSection
}

///|
/// Pass the result as toolbar=... to ui_page. Omit it when selection ends.
/// The toolbar temporarily replaces floating navigation. Each command is
/// a normal button, so a confirmation, disabled state or sheet still works.
pub fn floating_toolbar(
  id : String,
  title : UiText,
  buttons : Array[UiButton],
) -> UiFloatingToolbar {
  { section: ui_section(id, buttons.map(b => Button(b)), header=Some(title)), }
}

///|
/// References only. Older renderers can still read the bottom destinations
/// and the labeled group of commands without understanding this extension.
#derive(Eq, FromJson, ToJson)
priv struct FloatingBars {
  navigation : String?
  toolbar : String?
}

///|
fn floating_bars(
  nav : UiNavigation?,
  toolbar : UiFloatingToolbar?,
) -> FloatingBars? {
  let navigation = match nav {
    Some(n) if n.floating => Some(n.spec.section)
    _ => None
  }
  if navigation is None && toolbar is None {
    None
  } else {
    Some({ navigation, toolbar: toolbar.map(t => t.section.id), })
  }
}

///|
fn UiLayout::toolbar_index(self : UiLayout) -> Int32 {
  if self.navigation is Some(_) {
    1
  } else {
    0
  }
}

///|
fn UiLayout::has_floating_toolbar(self : UiLayout) -> Bool {
  self.floating_bars is Some({ toolbar: Some(_), .. })
}

///|
fn UiLayout::check_floating_bars(self : UiLayout) -> Result[Unit, String] {
  guard self.floating_bars is Some(bars) else { return Ok(()) }
  match (bars.navigation, self.navigation) {
    (Some(id), Some(nav)) if id == nav.section &&
      nav.style == Some("bottom") &&
      nav.destinations is None => ()
    (None, None) if bars.toolbar is Some(_) => ()
    _ => return Err("invalid floating navigation")
  }
  guard bars.toolbar is Some(id) else { return Ok(()) }
  let index = self.toolbar_index()
  guard self.groups.get(index) is Some({ count: 1, columns: 1, .. }) &&
    self.screen.sections.get(index) is Some(section) &&
    id == section.id &&
    !id.is_empty() &&
    bars.navigation != Some(id) &&
    section.header is Some(title) &&
    !text_is_empty(title) &&
    section.footer is None &&
    section.composition is None &&
    !section.reorderable &&
    !section.items.is_empty() else {
    return Err("invalid floating toolbar")
  }
  for item in section.items {
    guard item is Button(b) && !text_is_empty(b.label) else {
      return Err("expected a labeled toolbar button")
    }
  }
  Ok(())
}
