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
fn is_ident(
  s : String,
  allow_dash~ : Bool,
  allow_leading_underscore~ : Bool,
) -> Bool {
  if s == "" {
    return false
  }
  let mut first = true
  for ch in s {
    if first {
      if !is_ascii_alpha(ch) && !(allow_leading_underscore && ch == '_') {
        return false
      }
      first = false
    } else if !is_ascii_alnum(ch) && ch != '_' && !(allow_dash && ch == '-') {
      return false
    }
  }
  true
}

///|
fn is_valid_token_ident(s : String) -> Bool {
  is_ident(s, allow_dash=true, allow_leading_underscore=false)
}

///|
pub fn is_valid_param_name(s : String) -> Bool {
  is_ident(s, allow_dash=false, allow_leading_underscore=true)
}

///|
pub fn key_segments(key : String) -> Array[String] {
  key.split(".").map(s => s.to_owned()).collect()
}

///|
pub fn is_valid_key(key : String) -> Bool {
  key != "" && key_segments(key).all(is_valid_token_ident)
}

///|
pub fn is_valid_locale_tag(tag : String) -> Bool {
  let parts = tag.split("-").map(s => s.to_owned()).collect()
  guard parts.length() >= 1 && parts.all(p => p != "") else { return false }
  let lang = parts[0]
  lang.length() >= 2 &&
  lang.length() <= 3 &&
  parts.all(p => p.iter().all(is_ascii_alnum)) &&
  lang.iter().all(is_ascii_alpha)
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
    ""
  } else {
    w[:1].to_owned().to_upper() + w[1:].to_owned()
  }
}

///|
pub fn to_pascal_case(s : String) -> String {
  split_words(s).map(capitalize_word).join("")
}

///|
pub fn to_camel_case(s : String) -> String {
  split_words(s)
  .mapi((i, w) => if i == 0 { w.to_lower() } else { capitalize_word(w) })
  .join("")
}

///|
pub fn to_snake_case(s : String) -> String {
  split_words(s).join("_")
}

///|
pub fn android_res_id(key : String) -> String {
  key_segments(key).map(to_snake_case).filter(s => s != "").join("_")
}

///|
pub fn member_path(key : String) -> String {
  let segs = key_segments(key)
  segs
  .mapi((i, seg) => {
    if i + 1 < segs.length() {
      to_pascal_case(seg)
    } else {
      to_camel_case(seg)
    }
  })
  .join(".")
}

///|
priv suberror I18nErr {
  I18nErr(String)
}

///|
fn run_i18n(
  body : () -> StringSpec raise I18nErr,
) -> Result[StringSpec, String] {
  Ok(body()) catch {
    I18nErr(msg) => Err(msg)
  }
}

///|
fn parse_params(
  obj : Map[String, Json],
  context : String,
) -> Array[StringParam] raise I18nErr {
  let out : Array[StringParam] = []
  let arr = match obj.get("params") {
    None => return out
    Some(Array(a)) => a
    _ => raise I18nErr("\{context}.params must be an array")
  }
  let seen : Map[String, Bool] = Map([])
  for i, item in arr {
    guard item is Object(pobj) else {
      raise I18nErr("\{context}.params[\{i}] must be an object")
    }
    let name = match pobj.get("name") {
      Some(String(s)) if is_valid_param_name(s) => s
      Some(String(s)) =>
        raise I18nErr("\{context}.params[\{i}] has invalid name '\{s}'")
      _ => raise I18nErr("\{context}.params[\{i}] missing 'name'")
    }
    if seen.contains(name) {
      raise I18nErr("\{context}.params has duplicate parameter '\{name}'")
    }
    seen[name] = true
    let ty = match pobj.get("type") {
      None | Some(String("string")) => PString
      Some(String("int")) => PInt
      Some(String(other)) =>
        raise I18nErr(
          "\{context}.params[\{i}].type '\{other}' must be 'string' or 'int'",
        )
      _ => raise I18nErr("\{context}.params[\{i}].type must be a string")
    }
    out.push({ name, ty, })
  }
  out
}

///|
fn parse_entry(item : Json, index : Int32) -> StringEntry raise I18nErr {
  guard item is Object(obj) else {
    raise I18nErr("entries[\{index}] must be an object")
  }
  let key = match obj.get("key") {
    Some(String(s)) => s
    _ => raise I18nErr("entries[\{index}] missing string 'key'")
  }
  let ctx = if key == "" { "entries[\{index}]" } else { "entry '\{key}'" }
  guard obj.get("values") is Some(Object(vobj)) else {
    raise I18nErr("\{ctx} missing 'values' object")
  }
  let values : Map[String, String] = Map([])
  for loc, v in vobj {
    guard v is String(s) else {
      raise I18nErr("\{ctx}.values['\{loc}'] must be a string")
    }
    values[loc] = s
  }
  let description = match obj.get("description") {
    None => None
    Some(String(s)) => Some(s)
    _ => raise I18nErr("\{ctx}.description must be a string")
  }
  { key, values, params: parse_params(obj, ctx), description, }
}

///|
pub fn parse_strings(raw : String) -> Result[StringSpec, String] {
  run_i18n(() => {
    let parsed = @json.parse(raw) catch {
      err => raise I18nErr("invalid strings JSON: \{err}")
    }
    guard parsed is Object(root) else {
      raise I18nErr("strings root must be a JSON object")
    }
    let name = match root.get("name") {
      Some(String(s)) if is_valid_token_ident(s) => s
      Some(String(s)) => raise I18nErr("invalid strings name '\{s}'")
      _ => raise I18nErr("strings spec missing 'name'")
    }
    let default_locale = match root.get("default_locale") {
      Some(String(s)) if s != "" => s
      Some(String(_)) =>
        raise I18nErr("strings spec 'default_locale' cannot be empty")
      _ => raise I18nErr("strings spec missing 'default_locale'")
    }
    guard root.get("locales") is Some(Array(locales_arr)) else {
      raise I18nErr("strings spec missing 'locales' array")
    }
    let locales : Array[String] = []
    for i, item in locales_arr {
      guard item is String(s) else {
        raise I18nErr("locales[\{i}] must be a string")
      }
      locales.push(s)
    }
    guard root.get("entries") is Some(Array(entries_arr)) else {
      raise I18nErr("strings spec missing 'entries' array")
    }
    let entries : Array[StringEntry] = []
    for i, item in entries_arr {
      entries.push(parse_entry(item, i))
    }
    { name, default_locale, locales, entries, }
  })
}

///|
pub fn StringSpec::find_entry(self : StringSpec, key : String) -> StringEntry? {
  self.entries.search_by(e => e.key == key).map(i => self.entries[i])
}
