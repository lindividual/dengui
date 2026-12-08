///|
/// Typed platform facts available to app/layout policy.
///
/// Hosts own the raw facts and push them into the shell as JSON. The shell
/// normalizes both flat Apple-style keys and nested Android-style objects
/// into this single typed value. Missing facts keep conservative defaults;
/// `None` is deliberately not used for numeric geometry because layout code
/// should be able to treat zero as "unknown or absent" without threading
/// optionality through every calculation.
pub(all) struct Environment {
  viewport_width : Double
  viewport_height : Double
  scale : Double
  safe_area_top : Double
  safe_area_leading : Double
  safe_area_bottom : Double
  safe_area_trailing : Double
  keyboard_visible : Bool
  keyboard_bottom_inset : Double
  font_scale : Double
  content_size_category : String
  reduce_motion : Bool
  horizontal_size_class : String
  vertical_size_class : String
  lifecycle : String
  os : String
  backend : String
  host : String
}

///|
pub fn Environment::default() -> Environment {
  {
    viewport_width: 0.0,
    viewport_height: 0.0,
    scale: 1.0,
    safe_area_top: 0.0,
    safe_area_leading: 0.0,
    safe_area_bottom: 0.0,
    safe_area_trailing: 0.0,
    keyboard_visible: false,
    keyboard_bottom_inset: 0.0,
    font_scale: 1.0,
    content_size_category: "",
    reduce_motion: false,
    horizontal_size_class: "",
    vertical_size_class: "",
    lifecycle: "",
    os: "",
    backend: "",
    host: "",
  }
}

///|
pub fn Environment::safe_width(self : Environment) -> Double {
  let width = self.viewport_width -
    self.safe_area_leading -
    self.safe_area_trailing
  if width > 0.0 {
    width
  } else {
    0.0
  }
}

///|
pub fn Environment::safe_height(self : Environment) -> Double {
  let height = self.viewport_height -
    self.safe_area_top -
    self.safe_area_bottom
  if height > 0.0 {
    height
  } else {
    0.0
  }
}

///|
/// Height remaining for content that must avoid both the safe area and the
/// keyboard. Keyboard inset is separate from safe-area inset because hosts
/// may overlap or animate them differently; callers choose this explicitly.
pub fn Environment::safe_height_avoiding_keyboard(self : Environment) -> Double {
  let height = self.safe_height() - self.keyboard_bottom_inset
  if height > 0.0 {
    height
  } else {
    0.0
  }
}
