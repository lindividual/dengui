///|
#derive(Eq, Debug)
pub(all) struct Rgba {
  r : Int32
  g : Int32
  b : Int32
  a : Int32
}

///|
#derive(Eq, Debug)
pub(all) enum ColorValue {
  Fixed(Rgba)
  Adaptive(light~ : Rgba, dark~ : Rgba)
}

///|
#derive(Eq, Debug)
pub(all) struct ColorToken {
  name : String
  value : ColorValue
  ios : String?
  android : String?
  platform_contrast_acknowledged : Bool
  doc : String?
}

///|
#derive(Eq, Debug)
pub(all) struct ColorGroup {
  group : String
  tokens : Array[ColorToken]
}

///|
#derive(Eq, Debug)
pub(all) struct DimensionToken {
  name : String
  value : Double
  doc : String?
}

///|
#derive(Eq, Debug)
pub(all) struct DimensionGroup {
  group : String
  unit : String
  tokens : Array[DimensionToken]
}

///|
#derive(Eq, Debug)
pub(all) struct TypographyToken {
  name : String
  size : Double
  weight : Int32
  line_height : Double
  monospaced : Bool
  monospaced_digit : Bool
  ios : String?
  android : String?
  doc : String?
}

///|
#derive(Eq, Debug)
pub(all) enum ContrastMode {
  Light
  Dark
  Both
}

///|
#derive(Eq, Debug)
pub(all) struct ContrastCheck {
  fg : String
  bg : String
  mode : ContrastMode
  min_ratio : Double
}

///|
#derive(Eq, Debug)
pub(all) struct TokenSpec {
  name : String
  css_prefix : String
  colors : Array[ColorGroup]
  dimensions : Array[DimensionGroup]
  typography : Array[TypographyToken]
  contrast_checks : Array[ContrastCheck]
}

///|
fn is_ident_start(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')
}

///|
fn is_ident_char(ch : Char) -> Bool {
  is_ident_start(ch) || (ch >= '0' && ch <= '9') || ch == '_' || ch == '-'
}

///|
fn is_valid_token_ident(s : String) -> Bool {
  if s == "" {
    return false
  }
  let mut first = true
  for ch in s {
    if first {
      if !is_ident_start(ch) {
        return false
      }
      first = false
    } else if !is_ident_char(ch) {
      return false
    }
  }
  true
}

///|
fn is_valid_code_ident(s : String) -> Bool {
  if s == "" {
    return false
  }
  let mut first = true
  for ch in s {
    if first {
      if !is_ident_start(ch) && ch != '_' {
        return false
      }
      first = false
    } else if !is_ident_start(ch) && !(ch >= '0' && ch <= '9') && ch != '_' {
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
    if ch == '_' || ch == '-' || ch == ' ' {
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
pub fn to_kebab_case(s : String) -> String {
  split_words(s).join("-")
}

///|
pub fn to_snake_case(s : String) -> String {
  split_words(s).join("_")
}

///|
fn hex_nibble(ch : Char) -> Int32? {
  if ch >= '0' && ch <= '9' {
    Some(ch.to_int() - '0'.to_int())
  } else if ch >= 'a' && ch <= 'f' {
    Some(10 + ch.to_int() - 'a'.to_int())
  } else if ch >= 'A' && ch <= 'F' {
    Some(10 + ch.to_int() - 'A'.to_int())
  } else {
    None
  }
}

///|
fn parse_hex_byte(hi : Char, lo : Char) -> Int32? {
  match (hex_nibble(hi), hex_nibble(lo)) {
    (Some(h), Some(l)) => Some(h * 16 + l)
    _ => None
  }
}

///|
fn byte_to_hex(v : Int32) -> String {
  let digits = "0123456789ABCDEF"
  let clamped = if v < 0 { 0 } else if v > 255 { 255 } else { v }
  let hi = clamped / 16
  let lo = clamped % 16
  digits[hi:hi + 1].to_owned() + digits[lo:lo + 1].to_owned()
}

///|
pub fn parse_hex_color(s : String) -> Result[Rgba, String] {
  let trimmed = s.trim().to_owned()
  if !trimmed.has_prefix("#") {
    return Err("hex color '\{s}' must start with '#'")
  }
  let chars : Array[Char] = []
  for ch in trimmed {
    chars.push(ch)
  }
  if chars.length() != 7 && chars.length() != 9 {
    return Err("hex color '\{s}' must have format #RRGGBB or #RRGGBBAA")
  }
  guard parse_hex_byte(chars[1], chars[2]) is Some(r) &&
    parse_hex_byte(chars[3], chars[4]) is Some(g) &&
    parse_hex_byte(chars[5], chars[6]) is Some(b) else {
    return Err("hex color '\{s}' contains non-hex characters")
  }
  let a = if chars.length() == 9 {
    match parse_hex_byte(chars[7], chars[8]) {
      Some(v) => v
      None => return Err("hex color '\{s}' contains non-hex alpha characters")
    }
  } else {
    255
  }
  Ok({ r, g, b, a, })
}

///|
pub fn Rgba::to_hex(self : Rgba) -> String {
  let rgb = "#" +
    byte_to_hex(self.r) +
    byte_to_hex(self.g) +
    byte_to_hex(self.b)
  if self.a == 255 {
    rgb
  } else {
    rgb + byte_to_hex(self.a)
  }
}

///|
pub fn Rgba::to_argb_hex(self : Rgba) -> String {
  byte_to_hex(self.a) +
  byte_to_hex(self.r) +
  byte_to_hex(self.g) +
  byte_to_hex(self.b)
}

///|
pub fn Rgba::to_rgba_u32_hex(self : Rgba) -> String {
  byte_to_hex(self.r) +
  byte_to_hex(self.g) +
  byte_to_hex(self.b) +
  byte_to_hex(self.a)
}

///|
fn parse_optional_doc(
  obj : Map[String, Json],
  context : String,
) -> Result[String?, String] {
  match obj.get("doc") {
    None => Ok(None)
    Some(String(s)) => Ok(Some(s))
    _ => Err("\{context}.doc must be a string")
  }
}

///|
fn parse_color_ios_alias(
  obj : Map[String, Json],
  context : String,
) -> Result[String?, String] {
  match obj.get("ios") {
    None => Ok(None)
    Some(String(s)) =>
      if !s.has_prefix("system:") {
        Err("\{context}.ios must start with 'system:' (got '\{s}')")
      } else {
        let sym = s[7:].to_owned()
        if !is_valid_code_ident(sym) {
          Err("\{context}.ios has invalid Swift identifier '\{sym}'")
        } else {
          Ok(Some(s))
        }
      }
    _ => Err("\{context}.ios must be a string")
  }
}

///|
fn parse_color_android_alias(
  obj : Map[String, Json],
  context : String,
) -> Result[String?, String] {
  match obj.get("android") {
    None => Ok(None)
    Some(String(s)) =>
      if !s.has_prefix("m3:") {
        Err("\{context}.android must start with 'm3:' (got '\{s}')")
      } else {
        let sym = s[3:].to_owned()
        if !is_valid_code_ident(sym) {
          Err("\{context}.android has invalid Kotlin identifier '\{sym}'")
        } else {
          Ok(Some(s))
        }
      }
    _ => Err("\{context}.android must be a string")
  }
}

///|
fn is_valid_swift_text_style(style : String) -> Bool {
  match style {
    "largeTitle"
    | "title"
    | "title2"
    | "title3"
    | "headline"
    | "subheadline"
    | "body"
    | "callout"
    | "footnote"
    | "caption"
    | "caption2" => true
    _ => false
  }
}

///|
fn is_valid_m3_typography(style : String) -> Bool {
  match style {
    "displayLarge"
    | "displayMedium"
    | "displaySmall"
    | "headlineLarge"
    | "headlineMedium"
    | "headlineSmall"
    | "titleLarge"
    | "titleMedium"
    | "titleSmall"
    | "bodyLarge"
    | "bodyMedium"
    | "bodySmall"
    | "labelLarge"
    | "labelMedium"
    | "labelSmall" => true
    _ => false
  }
}

///|
fn parse_colors(root : Map[String, Json]) -> Result[Array[ColorGroup], String] {
  let groups : Array[ColorGroup] = []
  let seen_groups : Map[String, Bool] = Map([])
  let arr = match root.get("colors") {
    None => return Ok(groups)
    Some(Array(a)) => a
    _ => return Err("colors must be an array")
  }
  for item in arr {
    guard item is Object(gobj) else {
      return Err("color group must be an object")
    }
    let group = match gobj.get("group") {
      Some(String(s)) if is_valid_token_ident(s) => s
      Some(String(s)) => return Err("invalid color group name '\{s}'")
      _ => return Err("color group missing 'group' name")
    }
    if seen_groups.contains(group) {
      return Err("duplicate color group '\{group}'")
    }
    seen_groups[group] = true
    guard gobj.get("tokens") is Some(Array(tarr)) else {
      return Err("color group '\{group}' missing 'tokens' array")
    }
    let tokens : Array[ColorToken] = []
    let seen_tokens : Map[String, Bool] = Map([])
    for titem in tarr {
      guard titem is Object(tobj) else {
        return Err("color token in '\{group}' must be an object")
      }
      let name = match tobj.get("name") {
        Some(String(s)) if is_valid_token_ident(s) => s
        Some(String(s)) =>
          return Err("invalid color token name '\{s}' in group '\{group}'")
        _ => return Err("color token in '\{group}' missing 'name'")
      }
      if seen_tokens.contains(name) {
        return Err("duplicate color token '\{group}.\{name}'")
      }
      seen_tokens[name] = true
      let ctx = "color '\{group}.\{name}'"
      let has_fixed = tobj.contains("fixed")
      let has_light = tobj.contains("light")
      let has_dark = tobj.contains("dark")
      let value = if has_fixed {
        if has_light || has_dark {
          return Err("\{ctx} cannot define both 'fixed' and 'light'/'dark'")
        }
        guard tobj.get("fixed") is Some(String(fs)) else {
          return Err("\{ctx}.fixed must be a hex string")
        }
        match parse_hex_color(fs) {
          Ok(c) => Fixed(c)
          Err(e) => return Err("\{ctx}: \{e}")
        }
      } else {
        if !has_light || !has_dark {
          return Err(
            "\{ctx} must define either 'fixed' or both 'light' and 'dark'",
          )
        }
        guard tobj.get("light") is Some(String(ls)) else {
          return Err("\{ctx}.light must be a hex string")
        }
        guard tobj.get("dark") is Some(String(ds)) else {
          return Err("\{ctx}.dark must be a hex string")
        }
        let light = match parse_hex_color(ls) {
          Ok(c) => c
          Err(e) => return Err("\{ctx}.light: \{e}")
        }
        let dark = match parse_hex_color(ds) {
          Ok(c) => c
          Err(e) => return Err("\{ctx}.dark: \{e}")
        }
        Adaptive(light~, dark~)
      }
      let ios = match parse_color_ios_alias(tobj, ctx) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let android = match parse_color_android_alias(tobj, ctx) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let doc = match parse_optional_doc(tobj, ctx) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let platform_contrast_acknowledged = match
        tobj.get("platform_contrast_acknowledged") {
        None => false
        Some(True) => true
        Some(False) => false
        _ =>
          return Err("\{ctx}.platform_contrast_acknowledged must be a boolean")
      }
      tokens.push({
        name,
        value,
        ios,
        android,
        platform_contrast_acknowledged,
        doc,
      })
    }
    groups.push({ group, tokens, })
  }
  Ok(groups)
}

///|
fn parse_dimensions(
  root : Map[String, Json],
) -> Result[Array[DimensionGroup], String] {
  let groups : Array[DimensionGroup] = []
  let seen_groups : Map[String, Bool] = Map([])
  let arr = match root.get("dimensions") {
    None => return Ok(groups)
    Some(Array(a)) => a
    _ => return Err("dimensions must be an array")
  }
  for item in arr {
    guard item is Object(gobj) else {
      return Err("dimension group must be an object")
    }
    let group = match gobj.get("group") {
      Some(String(s)) if is_valid_token_ident(s) => s
      Some(String(s)) => return Err("invalid dimension group name '\{s}'")
      _ => return Err("dimension group missing 'group' name")
    }
    if seen_groups.contains(group) {
      return Err("duplicate dimension group '\{group}'")
    }
    seen_groups[group] = true
    let unit = match gobj.get("unit") {
      None => "pt"
      Some(String(u)) if u == "pt" || u == "px" || u == "rem" => u
      Some(String(u)) =>
        return Err(
          "unsupported unit '\{u}' in dimension group '\{group}' (use pt|px|rem)",
        )
      _ => return Err("dimension group '\{group}' unit must be a string")
    }
    guard gobj.get("tokens") is Some(Array(tarr)) else {
      return Err("dimension group '\{group}' missing 'tokens' array")
    }
    let tokens : Array[DimensionToken] = []
    let seen_tokens : Map[String, Bool] = Map([])
    for titem in tarr {
      guard titem is Object(tobj) else {
        return Err("dimension token in '\{group}' must be an object")
      }
      let name = match tobj.get("name") {
        Some(String(s)) if is_valid_token_ident(s) => s
        Some(String(s)) =>
          return Err("invalid dimension token name '\{s}' in group '\{group}'")
        _ => return Err("dimension token in '\{group}' missing 'name'")
      }
      if seen_tokens.contains(name) {
        return Err("duplicate dimension token '\{group}.\{name}'")
      }
      seen_tokens[name] = true
      let ctx = "dimension '\{group}.\{name}'"
      let value = match tobj.get("value") {
        Some(Number(n, ..)) =>
          if n < 0.0 {
            return Err("\{ctx} value must be non-negative")
          } else {
            n
          }
        _ => return Err("\{ctx} missing numeric 'value'")
      }
      let doc = match parse_optional_doc(tobj, ctx) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      tokens.push({ name, value, doc, })
    }
    groups.push({ group, unit, tokens, })
  }
  Ok(groups)
}

///|
fn parse_typography(
  root : Map[String, Json],
) -> Result[Array[TypographyToken], String] {
  let out : Array[TypographyToken] = []
  let seen : Map[String, Bool] = Map([])
  let arr = match root.get("typography") {
    None => return Ok(out)
    Some(Array(a)) => a
    _ => return Err("typography must be an array")
  }
  for item in arr {
    guard item is Object(tobj) else {
      return Err("typography token must be an object")
    }
    let name = match tobj.get("name") {
      Some(String(s)) if is_valid_token_ident(s) => s
      Some(String(s)) => return Err("invalid typography token name '\{s}'")
      _ => return Err("typography token missing 'name'")
    }
    if seen.contains(name) {
      return Err("duplicate typography token '\{name}'")
    }
    seen[name] = true
    let ctx = "typography '\{name}'"
    let size = match tobj.get("size") {
      Some(Number(n, ..)) if n > 0.0 => n
      Some(Number(_, ..)) => return Err("\{ctx}.size must be > 0")
      _ => return Err("\{ctx} missing numeric 'size'")
    }
    let weight = match tobj.get("weight") {
      Some(Number(n, ..)) => {
        let w = n.to_int()
        if w.to_double() != n || w < 100 || w > 900 {
          return Err("\{ctx}.weight must be an integer in 100..900")
        }
        w
      }
      _ => return Err("\{ctx} missing integer 'weight'")
    }
    let line_height = match tobj.get("line_height") {
      Some(Number(n, ..)) if n > 0.0 => n
      Some(Number(_, ..)) => return Err("\{ctx}.line_height must be > 0")
      _ => return Err("\{ctx} missing numeric 'line_height'")
    }
    let monospaced = match tobj.get("monospaced") {
      None => false
      Some(True) => true
      Some(False) => false
      _ => return Err("\{ctx}.monospaced must be a boolean")
    }
    let monospaced_digit = match tobj.get("monospaced_digit") {
      None => false
      Some(True) => true
      Some(False) => false
      _ => return Err("\{ctx}.monospaced_digit must be a boolean")
    }
    let ios = match tobj.get("ios") {
      None => None
      Some(String(s)) =>
        if !is_valid_swift_text_style(s) {
          return Err("\{ctx}.ios '\{s}' is not a valid SwiftUI Font.TextStyle")
        } else {
          Some(s)
        }
      _ => return Err("\{ctx}.ios must be a string")
    }
    let android = match tobj.get("android") {
      None => None
      Some(String(s)) =>
        if !is_valid_m3_typography(s) {
          return Err(
            "\{ctx}.android '\{s}' is not a valid Material 3 Typography style",
          )
        } else {
          Some(s)
        }
      _ => return Err("\{ctx}.android must be a string")
    }
    let doc = match parse_optional_doc(tobj, ctx) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    out.push({
      name,
      size,
      weight,
      line_height,
      monospaced,
      monospaced_digit,
      ios,
      android,
      doc,
    })
  }
  Ok(out)
}

///|
fn parse_contrast_checks(
  root : Map[String, Json],
) -> Result[Array[ContrastCheck], String] {
  let out : Array[ContrastCheck] = []
  let arr = match root.get("contrast_checks") {
    None => return Ok(out)
    Some(Array(a)) => a
    _ => return Err("contrast_checks must be an array")
  }
  for i, item in arr {
    guard item is Object(obj) else {
      return Err("contrast_checks[\{i}] must be an object")
    }
    let fg = match obj.get("fg") {
      Some(String(s)) if s != "" => s
      _ => return Err("contrast_checks[\{i}] missing 'fg'")
    }
    let bg = match obj.get("bg") {
      Some(String(s)) if s != "" => s
      _ => return Err("contrast_checks[\{i}] missing 'bg'")
    }
    let mode = match obj.get("mode") {
      None => Both
      Some(String("light")) => Light
      Some(String("dark")) => Dark
      Some(String("both")) => Both
      Some(String(m)) =>
        return Err(
          "contrast_checks[\{i}].mode '\{m}' must be 'light', 'dark', or 'both'",
        )
      _ => return Err("contrast_checks[\{i}].mode must be a string")
    }
    let min_ratio = match obj.get("min_ratio") {
      None => 4.5
      Some(Number(n, ..)) if n >= 1.0 && n <= 21.0 => n
      Some(Number(n, ..)) =>
        return Err(
          "contrast_checks[\{i}].min_ratio \{n} must be between 1.0 and 21.0",
        )
      _ => return Err("contrast_checks[\{i}].min_ratio must be a number")
    }
    out.push({ fg, bg, mode, min_ratio, })
  }
  Ok(out)
}

///|
pub fn parse_tokens(raw : String) -> Result[TokenSpec, String] {
  let parsed = @json.parse(raw) catch {
    err => return Err("invalid tokens JSON: \{err}")
  }
  guard parsed is Object(root) else {
    return Err("tokens root must be a JSON object")
  }
  let name = match root.get("name") {
    Some(String(s)) if is_valid_token_ident(s) => s
    Some(String(s)) => return Err("invalid tokens name '\{s}'")
    _ => return Err("tokens spec missing 'name'")
  }
  let css_prefix = match root.get("css_prefix") {
    None => ""
    Some(String("")) => ""
    Some(String(s)) if is_valid_token_ident(s) => s
    Some(String(s)) => return Err("invalid css_prefix '\{s}'")
    _ => return Err("css_prefix must be a string")
  }
  let colors = match parse_colors(root) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let dimensions = match parse_dimensions(root) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let typography = match parse_typography(root) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let contrast_checks = match parse_contrast_checks(root) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({ name, css_prefix, colors, dimensions, typography, contrast_checks, })
}

///|
pub fn TokenSpec::find_color(
  self : TokenSpec,
  qualified_name : String,
) -> ColorToken? {
  match qualified_name.find(".") {
    None => None
    Some(dot_idx) => {
      let group_name = qualified_name[:dot_idx].to_owned()
      let token_name = qualified_name[dot_idx + 1:].to_owned()
      for g in self.colors {
        if g.group == group_name {
          for t in g.tokens {
            if t.name == token_name {
              return Some(t)
            }
          }
        }
      }
      None
    }
  }
}
