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
pub fn fixed(value : Double, digits : Int32) -> String {
  let sign = if value < 0.0 { "-" } else { "" }
  let abs_val = if value < 0.0 { -value } else { value }
  let mut scale = 1
  for _ in 0..<digits {
    scale = scale * 10
  }
  let scaled = (abs_val * scale.to_double() + 0.5).to_int64()
  let scale64 = scale.to_int64()
  let whole = scaled / scale64
  let frac = scaled % scale64
  let mut frac_text = frac.to_string()
  while frac_text.length() < digits {
    frac_text = "0" + frac_text
  }
  sign + whole.to_string() + "." + frac_text
}
