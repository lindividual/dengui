///|
/// Normalization of host platform facts into the typed environment exposed
/// to application view/layout policy. The raw JSON is still kept for the
/// debug bridge; this parser is the production consumer-facing projection.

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
/// - Apple/macOS flat keys such as `viewport_width` and `safe_area_top`
/// - Android nested `screen`, `safe_area`, and `keyboard` objects
/// Unknown or malformed facts are absent rather than fatal.
pub fn parse_environment(json : String) -> @core.Environment {
  let parsed = @json.parse(json) catch { _ => return @core.Environment::default() }
  guard parsed is Object(obj) else { return @core.Environment::default() }
  let base = @core.Environment::default()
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

///|
let typed_environment : Ref[@core.Environment] = {
  val: @core.Environment::default(),
}

///|
/// Current typed platform facts. Application `view` functions may read this
/// at render time; platform-info updates invalidate the tree explicitly.
pub fn environment() -> @core.Environment {
  typed_environment.val
}

///|
fn update_platform_info(json : String) -> Unit {
  if json != platform_info.val {
    platform_info.val = json
    typed_environment.val = parse_environment(json)
    invalidate()
  }
}
