///|
fn sanitize_alpha_ident(raw : String, fallback : String) -> String {
  let buf = StringBuilder()
  for ch in raw {
    if (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') {
      buf.write_char(ch)
    }
  }
  let out = buf.to_string()
  if out == "" {
    fallback
  } else {
    out
  }
}

///|
fn clamp_u8(v : Int32) -> Int32 {
  let m = v % 256
  if m < 0 {
    m + 256
  } else {
    m
  }
}

///|
fn prop_emitters_deterministic_and_well_formed(seed : (String, Int32)) -> Bool {
  let tag = sanitize_alpha_ident(seed.0, "Theme")
  let name = "Gen" + tag
  let space_val = (if seed.1 < 0 { -seed.1 } else { seed.1 }) % 64 + 4
  let raw = Json::object({
    "name": Json::string(name),
    "colors": Json::array([
      Json::object({
        "group": Json::string("brand"),
        "tokens": Json::array([
          Json::object({
            "name": Json::string("primary"),
            "light": Json::string("#30714A"),
            "dark": Json::string("#78E5A4"),
          }),
        ]),
      }),
    ]),
    "dimensions": Json::array([
      Json::object({
        "group": Json::string("space"),
        "unit": Json::string("pt"),
        "tokens": Json::array([
          Json::object({
            "name": Json::string("unit"),
            "value": Json::number(space_val.to_double()),
          }),
        ]),
      }),
    ]),
    "typography": Json::array([
      Json::object({
        "name": Json::string("body"),
        "size": Json::number(16.0),
        "weight": Json::number(400.0),
        "line_height": Json::number(24.0),
      }),
    ]),
  }).stringify()
  guard @tokens.parse_tokens(raw) is Ok(spec) else { return false }
  let css1 = @tokens.emit_css(spec)
  let css2 = @tokens.emit_css(spec)
  let sw1 = @tokens.emit_swift(spec)
  let sw2 = @tokens.emit_swift(spec)
  let kt1 = @tokens.emit_kotlin(spec)
  let kt2 = @tokens.emit_kotlin(spec)
  let ts1 = @tokens.emit_ts(spec)
  let ts2 = @tokens.emit_ts(spec)
  let mb1 = @tokens.emit_moonbit(spec)
  let mb2 = @tokens.emit_moonbit(spec)
  let pascal = @tokens.to_pascal_case(name)
  css1 == css2 &&
  sw1 == sw2 &&
  kt1 == kt2 &&
  ts1 == ts2 &&
  mb1 == mb2 &&
  css1.contains("--brand-primary") &&
  sw1.contains("enum " + pascal + "Tokens") &&
  kt1.contains("object " + pascal + "Tokens") &&
  ts1.contains(pascal + "CssVars") &&
  mb1.contains("enum " + pascal + "ThemeMode")
}

///|
test "quickcheck token emitters are deterministic and well-typed" {
  @qc.quick_check_fn(
    prop_emitters_deterministic_and_well_formed,
    max_success=100,
    max_size=20,
  )
}

///|
fn prop_parse_tokens_never_panics(garbage : String) -> Bool {
  if garbage.contains("\"name\"") {
    return true
  }
  @tokens.parse_tokens(garbage) is Err(_)
}

///|
test "quickcheck parse_tokens rejects arbitrary malformed input cleanly" {
  @qc.quick_check_fn(
    prop_parse_tokens_never_panics,
    max_success=100,
    max_size=30,
  )
}

///|
fn prop_contrast_ratio_laws(
  pair : ((Int32, Int32, Int32), (Int32, Int32, Int32)),
) -> Bool {
  let rgb1 = pair.0
  let rgb2 = pair.1
  let c1 : @tokens.Rgba = {
    r: clamp_u8(rgb1.0),
    g: clamp_u8(rgb1.1),
    b: clamp_u8(rgb1.2),
    a: 255,
  }
  let c2 : @tokens.Rgba = {
    r: clamp_u8(rgb2.0),
    g: clamp_u8(rgb2.1),
    b: clamp_u8(rgb2.2),
    a: 255,
  }
  let r12 = @tokens.contrast_ratio(c1, c2)
  let r21 = @tokens.contrast_ratio(c2, c1)
  let r11 = @tokens.contrast_ratio(c1, c1)
  let diff_sym = if r12 > r21 { r12 - r21 } else { r21 - r12 }
  let diff_ref = if r11 > 1.0 { r11 - 1.0 } else { 1.0 - r11 }
  diff_sym < 0.000000001 &&
  diff_ref < 0.000000001 &&
  r12 >= 1.0 &&
  r12 <= 21.0001
}

///|
test "quickcheck WCAG contrast_ratio satisfies symmetry, reflexivity, and bounds" {
  @qc.quick_check_fn(prop_contrast_ratio_laws, max_success=200, max_size=30)
}
