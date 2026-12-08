///|
/// Typed platform facts available to app/layout policy.
///
/// Hosts own the raw facts and push them into the shell as JSON. The shared
/// core normalizes flat Apple/web-style keys and nested Android-style objects
/// into this single typed value. Missing facts keep conservative defaults;
/// `None` is deliberately not used for numeric geometry because layout code
/// should be able to treat zero as "unknown or absent" without threading
/// optionality through every calculation.

///|
fn env_number(obj : Map[String, Json], key : String) -> Double? {
  match obj.get(key) {
    Some(Number(n, ..)) => Some(n)
    _ => None
  }
}

///|
fn env_string(obj : Map[String, Json], key : String) -> String? {
  match obj.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
fn env_bool(obj : Map[String, Json], key : String) -> Bool? {
  match obj.get(key) {
    Some(True) => Some(true)
    Some(False) => Some(false)
    _ => None
  }
}

///|
fn env_nested_number(
  obj : Map[String, Json],
  object_key : String,
  key : String,
) -> Double? {
  match obj.get(object_key) {
    Some(Object(nested)) => env_number(nested, key)
    _ => None
  }
}

///|
fn env_nested_bool(
  obj : Map[String, Json],
  object_key : String,
  key : String,
) -> Bool? {
  match obj.get(object_key) {
    Some(Object(nested)) => env_bool(nested, key)
    _ => None
  }
}

///|
fn env_first_number(
  obj : Map[String, Json],
  flat_key : String,
  nested_object : String,
  nested_key : String,
) -> Double? {
  match env_number(obj, flat_key) {
    Some(n) => Some(n)
    None => env_nested_number(obj, nested_object, nested_key)
  }
}

///|
/// Parse both host fact dialects:
/// - Apple/macOS/web flat keys such as `viewport_width` and `safe_area_top`
/// - Android nested `screen`, `safe_area`, and `keyboard` objects
/// Unknown or malformed facts are absent rather than fatal.
pub fn parse_environment(json : String) -> Environment {
  let parsed = @json.parse(json) catch { _ => return Environment::default() }
  guard parsed is Object(obj) else { return Environment::default() }
  let base = Environment::default()
  {
    viewport_width: env_first_number(obj, "viewport_width", "screen", "width").unwrap_or(
      base.viewport_width,
    ),
    viewport_height: env_first_number(obj, "viewport_height", "screen", "height").unwrap_or(
      base.viewport_height,
    ),
    scale: env_first_number(obj, "scale", "screen", "scale").unwrap_or(base.scale),
    safe_area_top: env_first_number(obj, "safe_area_top", "safe_area", "top").unwrap_or(0.0),
    safe_area_leading: env_first_number(obj, "safe_area_leading", "safe_area", "left").unwrap_or(
      0.0,
    ),
    safe_area_bottom: env_first_number(obj, "safe_area_bottom", "safe_area", "bottom").unwrap_or(
      0.0,
    ),
    safe_area_trailing: env_first_number(obj, "safe_area_trailing", "safe_area", "right").unwrap_or(
      0.0,
    ),
    keyboard_visible: match env_bool(obj, "keyboard_visible") {
      Some(v) => v
      None => env_nested_bool(obj, "keyboard", "visible").unwrap_or(false)
    },
    keyboard_bottom_inset: env_first_number(
      obj,
      "keyboard_bottom_inset",
      "keyboard",
      "bottom_inset",
    ).unwrap_or(0.0),
    font_scale: env_number(obj, "font_scale").unwrap_or(base.font_scale),
    content_size_category: env_string(obj, "content_size_category").unwrap_or(""),
    reduce_motion: env_bool(obj, "reduce_motion").unwrap_or(false),
    horizontal_size_class: env_string(obj, "horizontal_size_class").unwrap_or(""),
    vertical_size_class: env_string(obj, "vertical_size_class").unwrap_or(""),
    lifecycle: match env_string(obj, "lifecycle") {
      Some(s) => s
      None => env_string(obj, "scene_phase").unwrap_or("")
    },
    os: env_string(obj, "os").unwrap_or(""),
    backend: env_string(obj, "backend").unwrap_or(""),
    host: env_string(obj, "host").unwrap_or(""),
  }
}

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
