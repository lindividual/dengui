///|
fn is_matcher_key(key : String) -> Bool {
  key
  is ("$exists"
  | "$non_empty"
  | "$contains"
  | "$prefix"
  | "$suffix"
  | "$gte"
  | "$lte"
  | "$gt"
  | "$lt"
  | "$len"
  | "$min_len"
  | "$max_len"
  | "$one_of")
}

///|
fn is_matcher_object(obj : Map[String, Json]) -> Bool {
  if obj.is_empty() {
    return false
  }
  for key in obj.keys() {
    if !is_matcher_key(key) {
      return false
    }
  }
  true
}

///|
fn escape_pointer(key : String) -> String {
  key.replace_all(old="~", new="~0").replace_all(old="/", new="~1")
}

///|
fn check_matcher_predicate(key : String, cond : Json, actual : Json) -> Bool {
  match (key, cond) {
    ("$exists", True) => true
    ("$exists", False) => false
    ("$non_empty", True) =>
      match actual {
        String(s) => !s.is_empty()
        Array(items) => !items.is_empty()
        _ => false
      }
    ("$non_empty", False) =>
      match actual {
        String(s) => s.is_empty()
        Array(items) => items.is_empty()
        _ => false
      }
    ("$contains", String(sub)) =>
      match actual {
        String(s) => s.contains(sub)
        Array(items) => items.contains(Json::string(sub))
        _ => false
      }
    ("$contains", needle) =>
      match actual {
        Array(items) => items.contains(needle)
        _ => false
      }
    ("$prefix", String(pre)) =>
      match actual {
        String(s) => s.has_prefix(pre)
        _ => false
      }
    ("$suffix", String(suf)) =>
      match actual {
        String(s) => s.has_suffix(suf)
        _ => false
      }
    ("$gte", Number(bound, ..)) =>
      match actual {
        Number(n, ..) => n.is_finite() && bound.is_finite() && n >= bound
        _ => false
      }
    ("$lte", Number(bound, ..)) =>
      match actual {
        Number(n, ..) => n.is_finite() && bound.is_finite() && n <= bound
        _ => false
      }
    ("$gt", Number(bound, ..)) =>
      match actual {
        Number(n, ..) => n.is_finite() && bound.is_finite() && n > bound
        _ => false
      }
    ("$lt", Number(bound, ..)) =>
      match actual {
        Number(n, ..) => n.is_finite() && bound.is_finite() && n < bound
        _ => false
      }
    ("$len", Number(n, ..)) if n.is_finite() && n.to_int().to_double() == n =>
      match actual {
        String(s) => s.length() == n.to_int()
        Array(items) => items.length() == n.to_int()
        _ => false
      }
    ("$min_len", Number(n, ..)) if n.is_finite() && n.to_int().to_double() == n =>
      match actual {
        String(s) => s.length() >= n.to_int()
        Array(items) => items.length() >= n.to_int()
        _ => false
      }
    ("$max_len", Number(n, ..)) if n.is_finite() && n.to_int().to_double() == n =>
      match actual {
        String(s) => s.length() <= n.to_int()
        Array(items) => items.length() <= n.to_int()
        _ => false
      }
    ("$one_of", Array(choices)) => choices.contains(actual)
    _ => false
  }
}

///|
fn eval_matcher_object(obj : Map[String, Json], actual : Json) -> Bool {
  for key, cond in obj {
    if !check_matcher_predicate(key, cond, actual) {
      return false
    }
  }
  true
}

///|
fn mismatch(expected : Json, actual : Json) -> (String, String)? {
  match (expected, actual) {
    (Object(subset), _) if is_matcher_object(subset) =>
      if eval_matcher_object(subset, actual) {
        None
      } else {
        Some(("", "predicate_failed"))
      }
    (Object(subset), Object(fields)) => {
      let keys = subset.keys().to_array()
      keys.sort()
      for key in keys {
        let target = subset[key]
        let difference = match fields.get(key) {
          None =>
            match target {
              Object(m) if is_matcher_object(m) &&
                m.length() == 1 &&
                m.get("$exists") == Some(Json::boolean(false)) => None
              _ => Some(("", "missing_key"))
            }
          Some(value) => mismatch(target, value)
        }
        if difference is Some((tail, reason)) {
          return Some(("/" + escape_pointer(key) + tail, reason))
        }
      }
      None
    }
    (Array(items), Array(values)) => {
      guard items.length() == values.length() else {
        return Some(("", "length_mismatch"))
      }
      for i, item in items {
        if mismatch(item, values[i]) is Some((tail, reason)) {
          return Some(("/" + i.to_string() + tail, reason))
        }
      }
      None
    }
    _ => if expected == actual { None } else { Some(("", "value_mismatch")) }
  }
}
