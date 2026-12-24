///|
#derive(Eq, Debug)
pub(all) enum ParamType {
  PString
  PInt
}

///|
#derive(Eq, Debug)
pub(all) struct StringParam {
  name : String
  ty : ParamType
}

///|
#derive(Eq, Debug)
pub(all) struct StringEntry {
  key : String
  values : Map[String, String]
  params : Array[StringParam]
  description : String?
}

///|
#derive(Eq, Debug)
pub(all) struct StringSpec {
  name : String
  default_locale : String
  locales : Array[String]
  entries : Array[StringEntry]
}

///|
fn is_ascii_alpha(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')
}

///|
fn is_ascii_alnum(ch : Char) -> Bool {
  is_ascii_alpha(ch) || (ch >= '0' && ch <= '9')
}

///|
fn is_valid_token_ident(s : String) -> Bool {
  if s == "" {
    return false
  }
  let mut first = true
  for ch in s {
    if first {
      if !is_ascii_alpha(ch) {
        return false
      }
      first = false
    } else if !is_ascii_alnum(ch) && ch != '_' && ch != '-' {
      return false
    }
  }
  true
}

///|
pub fn is_valid_param_name(s : String) -> Bool {
  if s == "" {
    return false
  }
  let mut first = true
  for ch in s {
    if first {
      if !is_ascii_alpha(ch) && ch != '_' {
        return false
      }
      first = false
    } else if !is_ascii_alnum(ch) && ch != '_' {
      return false
    }
  }
  true
}

///|
pub fn is_valid_key(key : String) -> Bool {
  if key == "" {
    return false
  }
  let mut cur = ""
  for ch in key {
    if ch == '.' {
      if !is_valid_token_ident(cur) {
        return false
      }
      cur = ""
    } else {
      cur = cur + ch.to_string()
    }
  }
  is_valid_token_ident(cur)
}

///|
pub fn key_segments(key : String) -> Array[String] {
  let out : Array[String] = []
  let mut cur = ""
  for ch in key {
    if ch == '.' {
      out.push(cur)
      cur = ""
    } else {
      cur = cur + ch.to_string()
    }
  }
  out.push(cur)
  out
}

///|
pub fn is_valid_locale_tag(tag : String) -> Bool {
  if tag == "" {
    return false
  }
  let parts : Array[String] = []
  let mut cur = ""
  for ch in tag {
    if ch == '-' {
      if cur == "" {
        return false
      }
      parts.push(cur)
      cur = ""
    } else {
      if !is_ascii_alnum(ch) {
        return false
      }
      cur = cur + ch.to_string()
    }
  }
  if cur == "" {
    return false
  }
  parts.push(cur)
  let lang = parts[0]
  if lang.length() < 2 || lang.length() > 3 {
    return false
  }
  for ch in lang {
    if !is_ascii_alpha(ch) {
      return false
    }
  }
  true
}

///|
fn split_words(s : String) -> Array[String] {
  let words : Array[String] = []
  let mut cur = ""
  for ch in s {
    if ch == '_' || ch == '-' || ch == ' ' || ch == '.' {
      if cur != "" {
        words.push(cur)
        cur = ""
      }
    } else {
      let c = ch.to_string()
      let lower = c.to_lower()
      if c != lower && cur != "" {
        words.push(cur)
        cur = lower
      } else {
        cur = cur + lower
      }
    }
  }
  if cur != "" {
    words.push(cur)
  }
  words
}

///|
fn capitalize_word(w : String) -> String {
  if w == "" {
    return ""
  }
  let mut out = ""
  let mut first = true
  for ch in w {
    if first {
      out = out + ch.to_string().to_upper()
      first = false
    } else {
      out = out + ch.to_string()
    }
  }
  out
}

///|
pub fn to_pascal_case(s : String) -> String {
  let words = split_words(s)
  let mut out = ""
  for w in words {
    out = out + capitalize_word(w)
  }
  out
}

///|
pub fn to_camel_case(s : String) -> String {
  let words = split_words(s)
  let mut out = ""
  for i, w in words {
    if i == 0 {
      out = out + w.to_lower()
    } else {
      out = out + capitalize_word(w)
    }
  }
  out
}

///|
pub fn to_snake_case(s : String) -> String {
  split_words(s).join("_")
}

///|
pub fn android_res_id(key : String) -> String {
  let parts : Array[String] = []
  for seg in key_segments(key) {
    let s = to_snake_case(seg)
    if s != "" {
      parts.push(s)
    }
  }
  parts.join("_")
}

///|
pub fn member_path(key : String) -> String {
  let segs = key_segments(key)
  let out : Array[String] = []
  for i, seg in segs {
    if i + 1 < segs.length() {
      out.push(to_pascal_case(seg))
    } else {
      out.push(to_camel_case(seg))
    }
  }
  out.join(".")
}

///|
fn parse_params(
  obj : Map[String, Json],
  context : String,
) -> Result[Array[StringParam], String] {
  let out : Array[StringParam] = []
  let arr = match obj.get("params") {
    None => return Ok(out)
    Some(Array(a)) => a
    _ => return Err("\{context}.params must be an array")
  }
  let seen : Map[String, Bool] = Map([])
  for i, item in arr {
    guard item is Object(pobj) else {
      return Err("\{context}.params[\{i}] must be an object")
    }
    let name = match pobj.get("name") {
      Some(String(s)) if is_valid_param_name(s) => s
      Some(String(s)) =>
        return Err("\{context}.params[\{i}] has invalid name '\{s}'")
      _ => return Err("\{context}.params[\{i}] missing 'name'")
    }
    if seen.contains(name) {
      return Err("\{context}.params has duplicate parameter '\{name}'")
    }
    seen[name] = true
    let ty = match pobj.get("type") {
      None => PString
      Some(String("string")) => PString
      Some(String("int")) => PInt
      Some(String(other)) =>
        return Err(
          "\{context}.params[\{i}].type '\{other}' must be 'string' or 'int'",
        )
      _ => return Err("\{context}.params[\{i}].type must be a string")
    }
    out.push({ name, ty, })
  }
  Ok(out)
}

///|
fn parse_entry(item : Json, index : Int32) -> Result[StringEntry, String] {
  guard item is Object(obj) else {
    return Err("entries[\{index}] must be an object")
  }
  let key = match obj.get("key") {
    Some(String(s)) => s
    _ => return Err("entries[\{index}] missing string 'key'")
  }
  let ctx = if key == "" { "entries[\{index}]" } else { "entry '\{key}'" }
  guard obj.get("values") is Some(Object(vobj)) else {
    return Err("\{ctx} missing 'values' object")
  }
  let values : Map[String, String] = Map([])
  vobj.each(fn(loc, v) {
    match v {
      String(s) => values[loc] = s
      _ => ()
    }
  })
  let mut bad_val_err : String? = None
  vobj.each(fn(loc, v) {
    if bad_val_err is None && !(v is String(_)) {
      bad_val_err = Some("\{ctx}.values['\{loc}'] must be a string")
    }
  })
  match bad_val_err {
    Some(e) => return Err(e)
    None => ()
  }
  let params = match parse_params(obj, ctx) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let description = match obj.get("description") {
    None => None
    Some(String(s)) => Some(s)
    _ => return Err("\{ctx}.description must be a string")
  }
  Ok({ key, values, params, description, })
}

///|
pub fn parse_strings(raw : String) -> Result[StringSpec, String] {
  let parsed = @json.parse(raw) catch {
    err => return Err("invalid strings JSON: \{err}")
  }
  guard parsed is Object(root) else {
    return Err("strings root must be a JSON object")
  }
  let name = match root.get("name") {
    Some(String(s)) if is_valid_token_ident(s) => s
    Some(String(s)) => return Err("invalid strings name '\{s}'")
    _ => return Err("strings spec missing 'name'")
  }
  let default_locale = match root.get("default_locale") {
    Some(String(s)) if s != "" => s
    Some(String(_)) =>
      return Err("strings spec 'default_locale' cannot be empty")
    _ => return Err("strings spec missing 'default_locale'")
  }
  let locales_arr = match root.get("locales") {
    Some(Array(a)) => a
    _ => return Err("strings spec missing 'locales' array")
  }
  let locales : Array[String] = []
  for i, item in locales_arr {
    match item {
      String(s) => locales.push(s)
      _ => return Err("locales[\{i}] must be a string")
    }
  }
  let entries_arr = match root.get("entries") {
    Some(Array(a)) => a
    _ => return Err("strings spec missing 'entries' array")
  }
  let entries : Array[StringEntry] = []
  for i, item in entries_arr {
    match parse_entry(item, i) {
      Ok(e) => entries.push(e)
      Err(err) => return Err(err)
    }
  }
  Ok({ name, default_locale, locales, entries, })
}

///|
pub fn StringSpec::find_entry(self : StringSpec, key : String) -> StringEntry? {
  for e in self.entries {
    if e.key == key {
      return Some(e)
    }
  }
  None
}
