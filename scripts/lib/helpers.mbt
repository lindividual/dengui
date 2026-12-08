///|
pub fn require(cond : Bool, message : String) -> Unit raise {
  if !cond {
    fail(message)
  }
}

///|
pub fn field(json : Json, key : String) -> Json {
  match json {
    Object(obj) => obj.get(key).unwrap_or(Json::null())
    _ => Json::null()
  }
}

///|
pub fn bool_field(json : Json, key : String) -> Bool {
  match field(json, key) {
    True => true
    _ => false
  }
}

///|
pub fn num_field(json : Json, key : String) -> Double {
  match field(json, key) {
    Number(n, ..) => n
    _ => 0.0
  }
}

///|
pub fn string_field(json : Json, key : String) -> String {
  match field(json, key) {
    String(s) => s
    _ => ""
  }
}

///|
pub fn array_field(json : Json, key : String) -> Array[Json] {
  match field(json, key) {
    Array(items) => items
    _ => []
  }
}

///|
pub fn walk_nodes(node : Json, out : Array[Json]) -> Unit {
  out.push(node)
  for child in array_field(node, "children") {
    walk_nodes(child, out)
  }
}

///|
pub fn parse_wm_size(text : String) -> (Int32, Int32) raise {
  let mut dimensions = ""
  for part in text.split(":") {
    dimensions = part.trim().to_owned()
  }
  let parts = []
  for part in dimensions.split("x") {
    parts.push(part.trim().to_owned())
  }
  if parts.length() != 2 {
    return (540, 1800)
  }
  (@string.parse_int(parts[0]), @string.parse_int(parts[1]))
}

///|
pub fn fixed(value : Double, digits : Int32) -> String {
  let mut scale = 1
  for _ in 0..<digits {
    scale = scale * 10
  }
  let scaled = (value * scale.to_double() + 0.5).to_int64()
  let scale64 = scale.to_int64()
  let whole = scaled / scale64
  let frac = scaled % scale64
  let mut frac_text = frac.to_string()
  while frac_text.length() < digits {
    frac_text = "0" + frac_text
  }
  whole.to_string() + "." + frac_text
}
