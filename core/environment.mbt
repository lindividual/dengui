///|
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
  capabilities : Array[String]
}

///|
fn normalize_capabilities(raw : Array[String]) -> Array[String] {
  let seen : Map[String, Bool] = Map([])
  let out : Array[String] = []
  for item in raw {
    let trimmed = item.trim().to_owned()
    if trimmed != "" && !seen.contains(trimmed) {
      seen[trimmed] = true
      out.push(trimmed)
    }
  }
  out.sort_by(fn(a, b) { a.lexical_compare(b) })
  out
}

///|
pub fn Environment::supports(self : Environment, kind : String) -> Bool {
  let target = kind.trim().to_owned()
  target != "" && self.capabilities.contains(target)
}

///|
pub fn Environment::with_capabilities(
  self : Environment,
  capabilities : Array[String],
) -> Environment {
  { ..self, capabilities: normalize_capabilities(capabilities), }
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
    capabilities: [],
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
pub fn Environment::is_compact(self : Environment) -> Bool {
  self.horizontal_size_class == "compact" ||
  (self.viewport_width > 0.0 && self.safe_width() < 600.0)
}

///|
fn env_number(obj : Map[String, Json], key : String) -> Double? {
  match obj.get(key) {
    Some(Number(n, ..)) if n.is_finite() && n >= 0.0 => Some(n)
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
    viewport_width: env_number(obj, "viewport_width").unwrap_or(
      base.viewport_width,
    ),
    viewport_height: env_number(obj, "viewport_height").unwrap_or(
      base.viewport_height,
    ),
    scale: match env_number(obj, "scale") {
      Some(n) if n > 0.0 => n
      _ => base.scale
    },
    safe_area_top: env_number(obj, "safe_area_top").unwrap_or(0.0),
    safe_area_leading: env_number(obj, "safe_area_leading").unwrap_or(0.0),
    safe_area_bottom: env_number(obj, "safe_area_bottom").unwrap_or(0.0),
    safe_area_trailing: env_number(obj, "safe_area_trailing").unwrap_or(0.0),
    keyboard_visible: env_bool(obj, "keyboard_visible").unwrap_or(false),
    keyboard_bottom_inset: env_number(obj, "keyboard_bottom_inset").unwrap_or(
      0.0,
    ),
    font_scale: match env_number(obj, "font_scale") {
      Some(n) if n > 0.0 => n
      _ => base.font_scale
    },
    color_scheme: env_string(obj, "color_scheme").unwrap_or(""),
    reduce_motion: env_bool(obj, "reduce_motion").unwrap_or(false),
    horizontal_size_class: env_string(obj, "horizontal_size_class").unwrap_or(
      "",
    ),
    vertical_size_class: env_string(obj, "vertical_size_class").unwrap_or(""),
    lifecycle: env_string(obj, "lifecycle").unwrap_or(""),
    os: env_string(obj, "os").unwrap_or(""),
    host: env_string(obj, "host").unwrap_or(""),
    locale: env_string(obj, "locale").unwrap_or(""),
    now_ms: match env_number(obj, "now_ms") {
      Some(n) => n.to_int64()
      None => 0L
    },
    capabilities: match obj.get("capabilities") {
      Some(Array(items)) => {
        let caps : Array[String] = []
        for item in items {
          if item is String(s) {
            caps.push(s)
          }
        }
        normalize_capabilities(caps)
      }
      _ => []
    },
  }
}

///|
pub fn Environment::to_json_value(self : Environment) -> Json {
  let fields : Map[String, Json] = {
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
  }
  if !self.capabilities.is_empty() {
    fields["capabilities"] = Json::array(self.capabilities.map(Json::string))
  }
  Json::object(fields)
}

///|
pub extend Environment with Eq::{equal, not_equal}
