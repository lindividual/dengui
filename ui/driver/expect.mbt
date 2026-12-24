///|
fn mismatch(expected : Json, actual : Json) -> String? {
  match (expected, actual) {
    (Object(subset), Object(fields)) => {
      let keys = subset.keys().to_array()
      keys.sort()
      for key in keys {
        let difference = match fields.get(key) {
          None => Some("")
          Some(value) => mismatch(subset[key], value)
        }
        if difference is Some(tail) {
          let part = key
            .replace_all(old="~", new="~0")
            .replace_all(old="/", new="~1")
          return Some("/" + part + tail)
        }
      }
      None
    }
    (Array(items), Array(values)) => {
      guard items.length() == values.length() else { return Some("") }
      for i, item in items {
        if mismatch(item, values[i]) is Some(tail) {
          return Some("/" + i.to_string() + tail)
        }
      }
      None
    }
    _ => if expected == actual { None } else { Some("") }
  }
}
