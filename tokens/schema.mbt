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
      if !is_ident_start(ch) && !(allow_leading_underscore && ch == '_') {
        return false
      }
      first = false
    } else if !is_ident_char(ch) || (!allow_dash && ch == '-') {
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
fn is_valid_code_ident(s : String) -> Bool {
  is_ident(s, allow_dash=false, allow_leading_underscore=true)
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
priv suberror TokErr {
  TokErr(String)
}

///|
fn[T] run_tok(f : () -> T raise TokErr) -> Result[T, String] {
  Ok(f()) catch {
    TokErr(msg) => Err(msg)
  }
}

///|
fn[T] lift_tok(res : Result[T, String], ctx : String) -> T raise TokErr {
  match res {
    Ok(v) => v
    Err(e) => raise TokErr("\{ctx}: \{e}")
  }
}

///|
fn t_opt_doc(obj : Map[String, Json], ctx : String) -> String? raise TokErr {
  match obj.get("doc") {
    None => None
    Some(String(s)) => Some(s)
    _ => raise TokErr("\{ctx}.doc must be a string")
  }
}

///|
fn t_opt_bool(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Bool raise TokErr {
  match obj.get(key) {
    None => false
    Some(True) => true
    Some(False) => false
    _ => raise TokErr("\{ctx}.\{key} must be a boolean")
  }
}

///|
fn t_opt_alias(
  obj : Map[String, Json],
  key : String,
  prefix : String,
  label : String,
  ctx : String,
) -> String? raise TokErr {
  match obj.get(key) {
    None => None
    Some(String(s)) =>
      if !s.has_prefix(prefix) {
        raise TokErr("\{ctx}.\{key} must start with '\{prefix}' (got '\{s}')")
      } else {
        let sym = s[prefix.length():].to_owned()
        if !is_valid_code_ident(sym) {
          raise TokErr("\{ctx}.\{key} has invalid \{label} identifier '\{sym}'")
        }
        Some(s)
      }
    _ => raise TokErr("\{ctx}.\{key} must be a string")
  }
}

///|
fn is_valid_swift_text_style(style : String) -> Bool {
  style
  is ("largeTitle"
  | "title"
  | "title2"
  | "title3"
  | "headline"
  | "subheadline"
  | "body"
  | "callout"
  | "footnote"
  | "caption"
  | "caption2")
}

///|
fn is_valid_m3_typography(style : String) -> Bool {
  style
  is ("displayLarge"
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
  | "labelSmall")
}

///|
fn parse_colors_r(root : Map[String, Json]) -> Array[ColorGroup] raise TokErr {
  let groups : Array[ColorGroup] = []
  let seen_groups : Map[String, Bool] = Map([])
  let arr = match root.get("colors") {
    None => return groups
    Some(Array(a)) => a
    _ => raise TokErr("colors must be an array")
  }
  for item in arr {
    guard item is Object(gobj) else {
      raise TokErr("color group must be an object")
    }
    let group = match gobj.get("group") {
      Some(String(s)) if is_valid_token_ident(s) => s
      Some(String(s)) => raise TokErr("invalid color group name '\{s}'")
      _ => raise TokErr("color group missing 'group' name")
    }
    if seen_groups.contains(group) {
      raise TokErr("duplicate color group '\{group}'")
    }
    seen_groups[group] = true
    guard gobj.get("tokens") is Some(Array(tarr)) else {
      raise TokErr("color group '\{group}' missing 'tokens' array")
    }
    let tokens : Array[ColorToken] = []
    let seen_tokens : Map[String, Bool] = Map([])
    for titem in tarr {
      guard titem is Object(tobj) else {
        raise TokErr("color token in '\{group}' must be an object")
      }
      let name = match tobj.get("name") {
        Some(String(s)) if is_valid_token_ident(s) => s
        Some(String(s)) =>
          raise TokErr("invalid color token name '\{s}' in group '\{group}'")
        _ => raise TokErr("color token in '\{group}' missing 'name'")
      }
      if seen_tokens.contains(name) {
        raise TokErr("duplicate color token '\{group}.\{name}'")
      }
      seen_tokens[name] = true
      let ctx = "color '\{group}.\{name}'"
      let value = if tobj.contains("fixed") {
        if tobj.contains("light") || tobj.contains("dark") {
          raise TokErr("\{ctx} cannot define both 'fixed' and 'light'/'dark'")
        }
        guard tobj.get("fixed") is Some(String(fs)) else {
          raise TokErr("\{ctx}.fixed must be a hex string")
        }
        Fixed(lift_tok(parse_hex_color(fs), ctx))
      } else {
        guard tobj.get("light") is Some(String(ls)) else {
          raise TokErr(
            "\{ctx} must define either 'fixed' or both 'light' and 'dark'",
          )
        }
        guard tobj.get("dark") is Some(String(ds)) else {
          raise TokErr(
            "\{ctx} must define either 'fixed' or both 'light' and 'dark'",
          )
        }
        Adaptive(
          light=lift_tok(parse_hex_color(ls), "\{ctx}.light"),
          dark=lift_tok(parse_hex_color(ds), "\{ctx}.dark"),
        )
      }
      tokens.push({
        name,
        value,
        ios: t_opt_alias(tobj, "ios", "system:", "Swift", ctx),
        android: t_opt_alias(tobj, "android", "m3:", "Kotlin", ctx),
        platform_contrast_acknowledged: t_opt_bool(
          tobj, "platform_contrast_acknowledged", ctx,
        ),
        doc: t_opt_doc(tobj, ctx),
      })
    }
    groups.push({ group, tokens, })
  }
  groups
}

///|
fn parse_dimensions_r(
  root : Map[String, Json],
) -> Array[DimensionGroup] raise TokErr {
  let groups : Array[DimensionGroup] = []
  let seen_groups : Map[String, Bool] = Map([])
  let arr = match root.get("dimensions") {
    None => return groups
    Some(Array(a)) => a
    _ => raise TokErr("dimensions must be an array")
  }
  for item in arr {
    guard item is Object(gobj) else {
      raise TokErr("dimension group must be an object")
    }
    let group = match gobj.get("group") {
      Some(String(s)) if is_valid_token_ident(s) => s
      Some(String(s)) => raise TokErr("invalid dimension group name '\{s}'")
      _ => raise TokErr("dimension group missing 'group' name")
    }
    if seen_groups.contains(group) {
      raise TokErr("duplicate dimension group '\{group}'")
    }
    seen_groups[group] = true
    let unit = match gobj.get("unit") {
      None => "pt"
      Some(String(u)) if u is ("pt" | "px" | "rem") => u
      Some(String(u)) =>
        raise TokErr(
          "unsupported unit '\{u}' in dimension group '\{group}' (use pt|px|rem)",
        )
      _ => raise TokErr("dimension group '\{group}' unit must be a string")
    }
    guard gobj.get("tokens") is Some(Array(tarr)) else {
      raise TokErr("dimension group '\{group}' missing 'tokens' array")
    }
    let tokens : Array[DimensionToken] = []
    let seen_tokens : Map[String, Bool] = Map([])
    for titem in tarr {
      guard titem is Object(tobj) else {
        raise TokErr("dimension token in '\{group}' must be an object")
      }
      let name = match tobj.get("name") {
        Some(String(s)) if is_valid_token_ident(s) => s
        Some(String(s)) =>
          raise TokErr(
            "invalid dimension token name '\{s}' in group '\{group}'",
          )
        _ => raise TokErr("dimension token in '\{group}' missing 'name'")
      }
      if seen_tokens.contains(name) {
        raise TokErr("duplicate dimension token '\{group}.\{name}'")
      }
      seen_tokens[name] = true
      let ctx = "dimension '\{group}.\{name}'"
      let value = match tobj.get("value") {
        Some(Number(n, ..)) if n >= 0.0 => n
        Some(Number(_, ..)) => raise TokErr("\{ctx} value must be non-negative")
        _ => raise TokErr("\{ctx} missing numeric 'value'")
      }
      tokens.push({ name, value, doc: t_opt_doc(tobj, ctx), })
    }
    groups.push({ group, unit, tokens, })
  }
  groups
}

///|
fn parse_typography_r(
  root : Map[String, Json],
) -> Array[TypographyToken] raise TokErr {
  let out : Array[TypographyToken] = []
  let seen : Map[String, Bool] = Map([])
  let arr = match root.get("typography") {
    None => return out
    Some(Array(a)) => a
    _ => raise TokErr("typography must be an array")
  }
  for item in arr {
    guard item is Object(tobj) else {
      raise TokErr("typography token must be an object")
    }
    let name = match tobj.get("name") {
      Some(String(s)) if is_valid_token_ident(s) => s
      Some(String(s)) => raise TokErr("invalid typography token name '\{s}'")
      _ => raise TokErr("typography token missing 'name'")
    }
    if seen.contains(name) {
      raise TokErr("duplicate typography token '\{name}'")
    }
    seen[name] = true
    let ctx = "typography '\{name}'"
    let size = match tobj.get("size") {
      Some(Number(n, ..)) if n > 0.0 => n
      Some(Number(_, ..)) => raise TokErr("\{ctx}.size must be > 0")
      _ => raise TokErr("\{ctx} missing numeric 'size'")
    }
    let weight = match tobj.get("weight") {
      Some(Number(n, ..)) => {
        let w = n.to_int()
        if w.to_double() != n || w < 100 || w > 900 {
          raise TokErr("\{ctx}.weight must be an integer in 100..900")
        }
        w
      }
      _ => raise TokErr("\{ctx} missing integer 'weight'")
    }
    let line_height = match tobj.get("line_height") {
      Some(Number(n, ..)) if n > 0.0 => n
      Some(Number(_, ..)) => raise TokErr("\{ctx}.line_height must be > 0")
      _ => raise TokErr("\{ctx} missing numeric 'line_height'")
    }
    let ios = match tobj.get("ios") {
      None => None
      Some(String(s)) if is_valid_swift_text_style(s) => Some(s)
      Some(String(s)) =>
        raise TokErr("\{ctx}.ios '\{s}' is not a valid SwiftUI Font.TextStyle")
      _ => raise TokErr("\{ctx}.ios must be a string")
    }
    let android = match tobj.get("android") {
      None => None
      Some(String(s)) if is_valid_m3_typography(s) => Some(s)
      Some(String(s)) =>
        raise TokErr(
          "\{ctx}.android '\{s}' is not a valid Material 3 Typography style",
        )
      _ => raise TokErr("\{ctx}.android must be a string")
    }
    out.push({
      name,
      size,
      weight,
      line_height,
      monospaced: t_opt_bool(tobj, "monospaced", ctx),
      monospaced_digit: t_opt_bool(tobj, "monospaced_digit", ctx),
      ios,
      android,
      doc: t_opt_doc(tobj, ctx),
    })
  }
  out
}

///|
fn parse_contrast_checks_r(
  root : Map[String, Json],
) -> Array[ContrastCheck] raise TokErr {
  let out : Array[ContrastCheck] = []
  let arr = match root.get("contrast_checks") {
    None => return out
    Some(Array(a)) => a
    _ => raise TokErr("contrast_checks must be an array")
  }
  for i, item in arr {
    guard item is Object(obj) else {
      raise TokErr("contrast_checks[\{i}] must be an object")
    }
    let fg = match obj.get("fg") {
      Some(String(s)) if s != "" => s
      _ => raise TokErr("contrast_checks[\{i}] missing 'fg'")
    }
    let bg = match obj.get("bg") {
      Some(String(s)) if s != "" => s
      _ => raise TokErr("contrast_checks[\{i}] missing 'bg'")
    }
    let mode = match obj.get("mode") {
      None | Some(String("both")) => Both
      Some(String("light")) => Light
      Some(String("dark")) => Dark
      Some(String(m)) =>
        raise TokErr(
          "contrast_checks[\{i}].mode '\{m}' must be 'light', 'dark', or 'both'",
        )
      _ => raise TokErr("contrast_checks[\{i}].mode must be a string")
    }
    let min_ratio = match obj.get("min_ratio") {
      None => 4.5
      Some(Number(n, ..)) if n >= 1.0 && n <= 21.0 => n
      Some(Number(n, ..)) =>
        raise TokErr(
          "contrast_checks[\{i}].min_ratio \{n} must be between 1.0 and 21.0",
        )
      _ => raise TokErr("contrast_checks[\{i}].min_ratio must be a number")
    }
    out.push({ fg, bg, mode, min_ratio, })
  }
  out
}

///|
pub fn parse_tokens(raw : String) -> Result[TokenSpec, String] {
  run_tok(() => {
    let parsed = @json.parse(raw) catch {
      err => raise TokErr("invalid tokens JSON: \{err}")
    }
    guard parsed is Object(root) else {
      raise TokErr("tokens root must be a JSON object")
    }
    let name = match root.get("name") {
      Some(String(s)) if is_valid_token_ident(s) => s
      Some(String(s)) => raise TokErr("invalid tokens name '\{s}'")
      _ => raise TokErr("tokens spec missing 'name'")
    }
    let css_prefix = match root.get("css_prefix") {
      None | Some(String("")) => ""
      Some(String(s)) if is_valid_token_ident(s) => s
      Some(String(s)) => raise TokErr("invalid css_prefix '\{s}'")
      _ => raise TokErr("css_prefix must be a string")
    }
    {
      name,
      css_prefix,
      colors: parse_colors_r(root),
      dimensions: parse_dimensions_r(root),
      typography: parse_typography_r(root),
      contrast_checks: parse_contrast_checks_r(root),
    }
  })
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
