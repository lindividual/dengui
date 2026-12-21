///|
/// Typed platform facts available to application `view_model` policy.
///
/// Hosts push environment facts as JSON. `parse_environment` normalizes
/// both flat Apple/Web-style keys and nested Android-style objects into
/// one pure MoonBit struct. Missing facts keep conservative defaults.
#derive(Eq, Debug)
pub(all) struct Environment {
  values : EnvironmentValues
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
  color_scheme : String
  reduce_motion : Bool
  horizontal_size_class : String
  vertical_size_class : String
  lifecycle : String
  os : String
  host : String
  locale : String
  now_ms : Int64
}

///|
pub fn Environment::default() -> Environment {
  {
    values: EnvironmentValues::empty(),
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
    color_scheme: "",
    reduce_motion: false,
    horizontal_size_class: "",
    vertical_size_class: "",
    lifecycle: "",
    os: "",
    host: "",
    locale: "",
    now_ms: 0L,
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
  let height = self.viewport_height - self.safe_area_top - self.safe_area_bottom
  if height > 0.0 {
    height
  } else {
    0.0
  }
}

///|
/// True when the host requests compact layout or a measured viewport
/// has less than 600 logical units between its safe edges.
pub fn Environment::is_compact(self : Environment) -> Bool {
  self.horizontal_size_class == "compact" ||
  (self.viewport_width > 0.0 && self.safe_width() < 600.0)
}

///|
fn env_number(obj : Map[String, Json], key : String) -> Double? {
  match obj.get(key) {
    Some(Number(n, ..)) if n.is_finite() => Some(n)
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
  fallback? : String,
) -> Double? {
  if env_number(obj, flat_key) is Some(n) && n >= 0 {
    return Some(n)
  }
  if env_nested_number(obj, nested_object, nested_key) is Some(n) && n >= 0 {
    return Some(n)
  }
  if fallback is Some(key) &&
    env_nested_number(obj, nested_object, key) is Some(n) &&
    n >= 0 {
    return Some(n)
  }
  None
}

///|
/// Parse flat or nested platform environment JSON into a typed `Environment`.
/// Unknown or malformed facts fall back to conservative defaults.
pub fn parse_environment(json : String) -> Environment {
  let parsed = @json.parse(json) catch { _ => return Environment::default() }
  environment_from_json(parsed)
}

///|
fn environment_from_json(parsed : Json) -> Environment {
  guard parsed is Object(obj) else { return Environment::default() }
  let base = Environment::default()
  {
    values: base.values,
    viewport_width: env_first_number(obj, "viewport_width", "screen", "width").unwrap_or(
      base.viewport_width,
    ),
    viewport_height: env_first_number(
      obj, "viewport_height", "screen", "height",
    ).unwrap_or(base.viewport_height),
    scale: match env_first_number(obj, "scale", "screen", "scale") {
      Some(n) if n > 0 => n
      _ => base.scale
    },
    safe_area_top: env_first_number(obj, "safe_area_top", "safe_area", "top").unwrap_or(
      0.0,
    ),
    safe_area_leading: env_first_number(
      obj,
      "safe_area_leading",
      "safe_area",
      "leading",
      fallback="left",
    ).unwrap_or(0.0),
    safe_area_bottom: env_first_number(
      obj, "safe_area_bottom", "safe_area", "bottom",
    ).unwrap_or(0.0),
    safe_area_trailing: env_first_number(
      obj,
      "safe_area_trailing",
      "safe_area",
      "trailing",
      fallback="right",
    ).unwrap_or(0.0),
    keyboard_visible: match env_bool(obj, "keyboard_visible") {
      Some(v) => v
      None => env_nested_bool(obj, "keyboard", "visible").unwrap_or(false)
    },
    keyboard_bottom_inset: env_first_number(
      obj, "keyboard_bottom_inset", "keyboard", "bottom_inset",
    ).unwrap_or(0.0),
    font_scale: match env_number(obj, "font_scale") {
      Some(n) if n > 0 => n
      _ => base.font_scale
    },
    color_scheme: env_string(obj, "color_scheme").unwrap_or(""),
    reduce_motion: env_bool(obj, "reduce_motion").unwrap_or(false),
    horizontal_size_class: env_string(obj, "horizontal_size_class").unwrap_or(
      "",
    ),
    vertical_size_class: env_string(obj, "vertical_size_class").unwrap_or(""),
    lifecycle: match env_string(obj, "lifecycle") {
      Some(s) => s
      None => env_string(obj, "scene_phase").unwrap_or("")
    },
    os: env_string(obj, "os").unwrap_or(""),
    host: env_string(obj, "host").unwrap_or(""),
    locale: env_string(obj, "locale").unwrap_or(""),
    now_ms: match env_number(obj, "now_ms") {
      Some(n) => n.to_int64()
      None => 0L
    },
  }
}

///|
pub fn Environment::to_json_value(self : Environment) -> Json {
  Json::object({
    "viewport_width": Json::number(self.viewport_width),
    "viewport_height": Json::number(self.viewport_height),
    "scale": Json::number(self.scale),
    "safe_area_top": Json::number(self.safe_area_top),
    "safe_area_leading": Json::number(self.safe_area_leading),
    "safe_area_bottom": Json::number(self.safe_area_bottom),
    "safe_area_trailing": Json::number(self.safe_area_trailing),
    "keyboard_visible": Json::boolean(self.keyboard_visible),
    "keyboard_bottom_inset": Json::number(self.keyboard_bottom_inset),
    "font_scale": Json::number(self.font_scale),
    "color_scheme": Json::string(self.color_scheme),
    "reduce_motion": Json::boolean(self.reduce_motion),
    "horizontal_size_class": Json::string(self.horizontal_size_class),
    "vertical_size_class": Json::string(self.vertical_size_class),
    "lifecycle": Json::string(self.lifecycle),
    "os": Json::string(self.os),
    "host": Json::string(self.host),
    "locale": Json::string(self.locale),
    "now_ms": Json::number(self.now_ms.to_double()),
    "compact": Json::boolean(self.is_compact()),
  })
}

///|
pub extend Environment with Eq::{equal, not_equal}
