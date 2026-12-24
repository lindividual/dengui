///|
test "parse_hex_color accepts 6 and 8 digit hex and rejects invalid inputs" {
  let c1 = match @tokens.parse_hex_color("#30714a") {
    Ok(v) => v
    Err(e) => fail(e)
  }
  inspect(c1.to_hex(), content="#30714A")
  inspect(c1.to_argb_hex(), content="FF30714A")
  inspect(c1.to_rgba_u32_hex(), content="30714AFF")

  let c2 = match @tokens.parse_hex_color("#0000002e") {
    Ok(v) => v
    Err(e) => fail(e)
  }
  inspect(c2.a, content="46")
  inspect(c2.to_hex(), content="#0000002E")
  inspect(c2.to_argb_hex(), content="2E000000")
  inspect(c2.to_rgba_u32_hex(), content="0000002E")

  assert_true(@tokens.parse_hex_color("30714A") is Err(_))
  assert_true(@tokens.parse_hex_color("#123") is Err(_))
  assert_true(@tokens.parse_hex_color("#GGGGGG") is Err(_))
  assert_true(@tokens.parse_hex_color("#123456ZZ") is Err(_))
}

///|
test "case conversion helpers handle snake, camel, pascal, and kebab" {
  inspect(@tokens.to_pascal_case("logo_primary"), content="LogoPrimary")
  inspect(@tokens.to_camel_case("logo_primary"), content="logoPrimary")
  inspect(@tokens.to_kebab_case("logo_primary"), content="logo-primary")
  inspect(@tokens.to_snake_case("logoPrimary"), content="logo_primary")
  inspect(@tokens.to_pascal_case("Madolumo"), content="Madolumo")
}

///|
test "parse_tokens parses valid spec and emits all 5 targets cleanly" {
  let raw =
    #|{
    #|  "name": "Madolumo",
    #|  "css_prefix": "md",
    #|  "colors": [
    #|    {
    #|      "group": "accent",
    #|      "tokens": [
    #|        { "name": "primary", "light": "#30714A", "dark": "#78E5A4", "doc": "Global tint" },
    #|        { "name": "on_primary", "light": "#FFFFFF", "dark": "#17171A" }
    #|      ]
    #|    },
    #|    {
    #|      "group": "ink",
    #|      "tokens": [
    #|        { "name": "primary", "light": "#000000", "dark": "#FFFFFF", "ios": "system:label", "android": "m3:onSurface" }
    #|      ]
    #|    },
    #|    {
    #|      "group": "night",
    #|      "tokens": [
    #|        { "name": "panel", "fixed": "#17171A" }
    #|      ]
    #|    }
    #|  ],
    #|  "dimensions": [
    #|    {
    #|      "group": "space",
    #|      "unit": "pt",
    #|      "tokens": [
    #|        { "name": "half", "value": 4, "doc": "Optical nudge" },
    #|        { "name": "hairline", "value": 0.5 }
    #|      ]
    #|    },
    #|    {
    #|      "group": "layout",
    #|      "unit": "rem",
    #|      "tokens": [
    #|        { "name": "card_width", "value": 25 }
    #|      ]
    #|    }
    #|  ],
    #|  "typography": [
    #|    { "name": "body", "size": 17, "weight": 400, "line_height": 22, "ios": "body", "android": "bodyLarge" },
    #|    { "name": "mono", "size": 12, "weight": 600, "line_height": 16, "monospaced": true, "ios": "caption", "android": "labelSmall" },
    #|    { "name": "code", "size": 28, "weight": 700, "line_height": 34, "monospaced_digit": true }
    #|  ],
    #|  "contrast_checks": [
    #|    { "fg": "accent.on_primary", "bg": "accent.primary", "mode": "both", "min_ratio": 4.5 },
    #|    { "fg": "accent.primary", "bg": "night.panel", "mode": "dark", "min_ratio": 4.5 }
    #|  ]
    #|}
  let spec = match @tokens.parse_tokens(raw) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_true(spec.find_color("accent.primary") is Some(_))
  assert_true(spec.find_color("missing") is None)
  assert_true(spec.find_color("accent.missing") is None)

  let audit = match @tokens.audit_tokens(spec) {
    Ok(r) => r
    Err(errs) => fail(errs.join("; "))
  }
  inspect(audit.length(), content="3")
  for res in audit {
    assert_true(res.passed)
  }

  let css = @tokens.emit_css(spec)
  assert_true(
    css.contains("--md-accent-primary: light-dark(#30714A, #78E5A4);"),
  )
  assert_true(css.contains("--md-night-panel: #17171A;"))
  assert_true(css.contains("--md-space-half: 4px;"))
  assert_true(css.contains("--md-layout-card-width: 25rem;"))
  assert_true(css.contains("--md-type-mono-family:"))

  let swift = @tokens.emit_swift(spec)
  assert_true(swift.contains("enum MadolumoTokens"))
  assert_true(swift.contains("Color(uiColor: .label)"))
  assert_true(swift.contains("#elseif canImport(AppKit)"))
  assert_true(swift.contains("static let half: CGFloat = 4"))
  assert_true(swift.contains("Font.body"))
  assert_true(swift.contains("Font.caption.weight(.semibold).monospaced()"))
  assert_true(
    swift.contains("Font.system(size: 28, weight: .bold).monospacedDigit()"),
  )

  let kotlin = @tokens.emit_kotlin(
    spec,
    package_name="ai.dengui.madolumo.register.generated",
  )
  assert_true(kotlin.contains("package ai.dengui.madolumo.register.generated"))
  assert_true(kotlin.contains("Color(0xFF30714AL)"))
  assert_true(kotlin.contains("val half: Dp = 4.dp"))
  assert_true(kotlin.contains("fontFamily = FontFamily.Monospace"))
  assert_true(kotlin.contains("fontFeatureSettings = \"tnum\""))
  assert_true(kotlin.contains("fun MadolumoTheme("))
  assert_true(kotlin.contains("primary = scheme.onSurface"))
  assert_true(kotlin.contains("fun colorScheme("))
  assert_true(kotlin.contains("val LightColorScheme: ColorScheme"))
  assert_true(kotlin.contains("val DarkColorScheme: ColorScheme"))
  assert_true(kotlin.contains("lightColorScheme("))
  assert_true(kotlin.contains("darkColorScheme("))
  assert_true(kotlin.contains("onSurface = palette.ink.primary"))
  assert_true(kotlin.contains("primary = palette.accent.primary"))
  assert_true(kotlin.contains("onPrimary = palette.accent.onPrimary"))
  assert_true(kotlin.contains("onBackground = palette.ink.primary"))
  assert_true(kotlin.contains("MaterialTheme(colorScheme = colorScheme) {"))

  let ts = @tokens.emit_ts(spec)
  assert_true(ts.contains("export type MadolumoColorToken ="))
  assert_true(ts.contains("primary: \"var(--md-accent-primary)\""))
  assert_true(ts.contains("half: 4"))
  assert_true(ts.contains("export type MadolumoTypographyToken ="))

  let mbt = @tokens.emit_moonbit(spec)
  assert_true(mbt.contains("pub(all) enum MadolumoThemeMode"))
  assert_true(mbt.contains("pub(all) enum MadolumoColorRole"))
  assert_true(mbt.contains("AccentPrimary => \"accent.primary\""))
  assert_false(mbt.contains("#30714A"))
}

///|
test "parse_tokens rejects malformed and inconsistent specs" {
  let cases : Array[String] = [
    "{", "[]", "{}", "{\"name\": \"123bad\"}", "{\"name\": \"App\", \"css_prefix\": \"9bad\"}",
    "{\"name\": \"App\", \"colors\": \"bad\"}", "{\"name\": \"App\", \"colors\": [{}]}",
    "{\"name\": \"App\", \"colors\": [{\"group\": \"a\", \"tokens\": []}, {\"group\": \"a\", \"tokens\": []}]}",
    "{\"name\": \"App\", \"colors\": [{\"group\": \"a\", \"tokens\": [{\"name\": \"x\", \"fixed\": \"#000000\"}, {\"name\": \"x\", \"fixed\": \"#111111\"}]}]}",
    "{\"name\": \"App\", \"colors\": [{\"group\": \"a\", \"tokens\": [{\"name\": \"x\", \"fixed\": \"#000000\", \"light\": \"#000000\", \"dark\": \"#111111\"}]}]}",
    "{\"name\": \"App\", \"colors\": [{\"group\": \"a\", \"tokens\": [{\"name\": \"x\", \"light\": \"#000000\"}]}]}",
    "{\"name\": \"App\", \"colors\": [{\"group\": \"a\", \"tokens\": [{\"name\": \"x\", \"fixed\": \"#000000\", \"ios\": \"label\"}]}]}",
    "{\"name\": \"App\", \"colors\": [{\"group\": \"a\", \"tokens\": [{\"name\": \"x\", \"fixed\": \"#000000\", \"ios\": \"system:1bad\"}]}]}",
    "{\"name\": \"App\", \"colors\": [{\"group\": \"a\", \"tokens\": [{\"name\": \"x\", \"fixed\": \"#000000\", \"android\": \"onSurface\"}]}]}",
    "{\"name\": \"App\", \"colors\": [{\"group\": \"a\", \"tokens\": [{\"name\": \"x\", \"fixed\": \"#000000\", \"doc\": 123}]}]}",
    "{\"name\": \"App\", \"dimensions\": [{\"group\": \"s\", \"unit\": \"em\", \"tokens\": []}]}",
    "{\"name\": \"App\", \"dimensions\": [{\"group\": \"s\", \"unit\": \"pt\", \"tokens\": [{\"name\": \"x\", \"value\": -1}]}]}",
    "{\"name\": \"App\", \"dimensions\": [{\"group\": \"s\", \"tokens\": [{\"name\": \"x\", \"value\": 4}, {\"name\": \"x\", \"value\": 8}]}]}",
    "{\"name\": \"App\", \"typography\": [{\"name\": \"t\", \"size\": 0, \"weight\": 400, \"line_height\": 16}]}",
    "{\"name\": \"App\", \"typography\": [{\"name\": \"t\", \"size\": 12, \"weight\": 950, \"line_height\": 16}]}",
    "{\"name\": \"App\", \"typography\": [{\"name\": \"t\", \"size\": 12, \"weight\": 400, \"line_height\": 0}]}",
    "{\"name\": \"App\", \"typography\": [{\"name\": \"t\", \"size\": 12, \"weight\": 400, \"line_height\": 16, \"ios\": \"invalidStyle\"}]}",
    "{\"name\": \"App\", \"typography\": [{\"name\": \"t\", \"size\": 12, \"weight\": 400, \"line_height\": 16, \"android\": \"badM3\"}]}",
    "{\"name\": \"App\", \"contrast_checks\": [{\"fg\": \"a.b\", \"bg\": \"a.c\", \"mode\": \"sepia\"}]}",
    "{\"name\": \"App\", \"contrast_checks\": [{\"fg\": \"a.b\", \"bg\": \"a.c\", \"min_ratio\": 25}]}",
  ]
  for raw in cases {
    assert_true(@tokens.parse_tokens(raw) is Err(_))
  }
}

///|
test "WCAG contrast ratio, alpha compositing, and audit failure detection" {
  let black : @tokens.Rgba = { r: 0, g: 0, b: 0, a: 255, }
  let white : @tokens.Rgba = { r: 255, g: 255, b: 255, a: 255, }
  let bw = @tokens.contrast_ratio(black, white)
  assert_true(bw > 20.99 && bw < 21.01)
  let self_r = @tokens.contrast_ratio(white, white)
  assert_true(self_r > 0.999 && self_r < 1.001)

  let bad_spec_raw =
    #|{
    #|  "name": "Madolumo",
    #|  "colors": [
    #|    {
    #|      "group": "accent",
    #|      "tokens": [
    #|        { "name": "primary", "light": "#30714A", "dark": "#78E5A4" },
    #|        { "name": "on_primary", "fixed": "#FFFFFF" }
    #|      ]
    #|    }
    #|  ],
    #|  "contrast_checks": [
    #|    { "fg": "accent.on_primary", "bg": "accent.primary", "mode": "both", "min_ratio": 4.5 }
    #|  ]
    #|}
  let bad_spec = match @tokens.parse_tokens(bad_spec_raw) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  match @tokens.audit_tokens(bad_spec) {
    Ok(_) => fail("expected contrast check failure on dark mode")
    Err(errs) => {
      inspect(errs.length(), content="1")
      assert_true(errs[0].contains("[dark]"))
      assert_true(errs[0].contains("accent.on_primary"))
    }
  }

  let semi_black : @tokens.Rgba = { r: 0, g: 0, b: 0, a: 128, }
  let comp = @tokens.composite_over(semi_black, white)
  inspect(comp.a, content="255")
  assert_true(comp.r >= 126 && comp.r <= 129)

  let broken_raw =
    #|{
    #|  "name": "Broken",
    #|  "colors": [
    #|    {
    #|      "group": "bg",
    #|      "tokens": [
    #|        { "name": "glass", "fixed": "#FFFFFF80" }
    #|      ]
    #|    }
    #|  ],
    #|  "contrast_checks": [
    #|    { "fg": "bg.missing", "bg": "bg.glass", "mode": "light", "min_ratio": 4.5 },
    #|    { "fg": "bg.glass", "bg": "bg.glass", "mode": "light", "min_ratio": 4.5 }
    #|  ]
    #|}
  let broken_spec = match @tokens.parse_tokens(broken_raw) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  match @tokens.audit_tokens(broken_spec) {
    Ok(_) => fail("expected audit error")
    Err(errs) => inspect(errs.length(), content="2")
  }
}

///|
test "emit_kotlin prioritizes explicit m3:primary over accent.primary fallback and deduplicates slots" {
  let raw =
    #|{
    #|  "name": "Custom",
    #|  "colors": [
    #|    {
    #|      "group": "accent",
    #|      "tokens": [
    #|        { "name": "primary", "light": "#112233", "dark": "#445566" },
    #|        { "name": "on_primary", "light": "#FFFFFF", "dark": "#000000" }
    #|      ]
    #|    },
    #|    {
    #|      "group": "brand",
    #|      "tokens": [
    #|        { "name": "cta", "light": "#0A7E3C", "dark": "#78E5A4", "android": "m3:primary" },
    #|        { "name": "cta_dup", "light": "#000000", "dark": "#FFFFFF", "android": "m3:primary" }
    #|      ]
    #|    }
    #|  ]
    #|}
  let spec = match @tokens.parse_tokens(raw) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  let kt = @tokens.emit_kotlin(spec)
  assert_true(kt.contains("primary = palette.brand.cta"))
  assert_false(kt.contains("primary = palette.accent.primary"))
  assert_false(kt.contains("primary = palette.brand.ctaDup"))
  assert_true(kt.contains("onPrimary = palette.accent.onPrimary"))
}

///|
test "audit_token_warnings flags unchecked ink tokens, partial modes, and platform overrides" {
  let clean_raw =
    #|{
    #|  "name": "Clean",
    #|  "colors": [
    #|    {
    #|      "group": "ink",
    #|      "tokens": [
    #|        { "name": "primary", "light": "#000000", "dark": "#FFFFFF" },
    #|        { "name": "danger", "light": "#C9241B", "dark": "#FF6961" }
    #|      ]
    #|    },
    #|    {
    #|      "group": "surface",
    #|      "tokens": [
    #|        { "name": "page", "light": "#F2F2F7", "dark": "#1C1C1E" }
    #|      ]
    #|    },
    #|    {
    #|      "group": "line",
    #|      "tokens": [
    #|        { "name": "separator", "light": "#3C3C4333", "dark": "#54545899", "ios": "system:separator", "android": "m3:outlineVariant" }
    #|      ]
    #|    }
    #|  ],
    #|  "contrast_checks": [
    #|    { "fg": "ink.primary", "bg": "surface.page", "mode": "both", "min_ratio": 7.0 },
    #|    { "fg": "ink.danger", "bg": "surface.page", "mode": "light", "min_ratio": 4.5 },
    #|    { "fg": "ink.danger", "bg": "surface.page", "mode": "dark", "min_ratio": 4.5 }
    #|  ]
    #|}
  let clean_spec = match @tokens.parse_tokens(clean_raw) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_true(@tokens.audit_tokens(clean_spec) is Ok(_))
  inspect(@tokens.audit_token_warnings(clean_spec).length(), content="0")

  let warn_raw =
    #|{
    #|  "name": "Warn",
    #|  "colors": [
    #|    {
    #|      "group": "ink",
    #|      "tokens": [
    #|        { "name": "primary", "light": "#000000", "dark": "#FFFFFF" },
    #|        { "name": "secondary", "light": "#444444", "dark": "#CCCCCC" },
    #|        { "name": "tertiary", "light": "#555555", "dark": "#AAAAAA" },
    #|        { "name": "danger", "light": "#C9241B", "dark": "#FF6961", "ios": "system:systemRed", "android": "m3:error" }
    #|      ]
    #|    },
    #|    {
    #|      "group": "surface",
    #|      "tokens": [
    #|        { "name": "field", "light": "#FFFFFF", "dark": "#1C1C1E", "ios": "system:secondarySystemBackground" }
    #|      ]
    #|    }
    #|  ],
    #|  "contrast_checks": [
    #|    { "fg": "ink.primary", "bg": "surface.field", "mode": "light", "min_ratio": 7.0 },
    #|    { "fg": "ink.secondary", "bg": "surface.field", "mode": "dark", "min_ratio": 4.5 },
    #|    { "fg": "ink.danger", "bg": "surface.field", "mode": "both", "min_ratio": 4.5 }
    #|  ]
    #|}
  let warn_spec = match @tokens.parse_tokens(warn_raw) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_true(@tokens.audit_tokens(warn_spec) is Ok(_))
  let warnings = @tokens.audit_token_warnings(warn_spec)
  inspect(warnings.length(), content="5")
  assert_true(
    warnings[0].contains("'ink.primary'") &&
    warnings[0].contains("missing dark mode"),
  )
  assert_true(
    warnings[1].contains("'ink.secondary'") &&
    warnings[1].contains("missing light mode"),
  )
  assert_true(
    warnings[2].contains("'ink.tertiary'") &&
    warnings[2].contains("no contrast_checks entry"),
  )
  assert_true(
    warnings[3].contains("'ink.danger'") &&
    warnings[3].contains("ios='system:systemRed'") &&
    warnings[3].contains("android='m3:error'"),
  )
  assert_true(
    warnings[4].contains("'surface.field'") &&
    warnings[4].contains("ios='system:secondarySystemBackground'"),
  )
}

///|
test "platform_contrast_acknowledged suppresses expected system/m3 override warnings" {
  let raw =
    #|{
    #|  "name": "AckDemo",
    #|  "css_prefix": "ack",
    #|  "colors": [
    #|    {
    #|      "group": "ink",
    #|      "tokens": [
    #|        { "name": "primary", "light": "#000000", "dark": "#FFFFFF", "ios": "system:label", "android": "m3:onSurface", "platform_contrast_acknowledged": true },
    #|        { "name": "danger", "light": "#C9241B", "dark": "#FF6961", "android": "m3:error" }
    #|      ]
    #|    },
    #|    {
    #|      "group": "surface",
    #|      "tokens": [
    #|        { "name": "page", "light": "#F2F2F7", "dark": "#000000", "ios": "system:systemGroupedBackground", "platform_contrast_acknowledged": true }
    #|      ]
    #|    }
    #|  ],
    #|  "contrast_checks": [
    #|    { "fg": "ink.primary", "bg": "surface.page", "mode": "both", "min_ratio": 4.5 },
    #|    { "fg": "ink.danger", "bg": "surface.page", "mode": "both", "min_ratio": 4.5 }
    #|  ]
    #|}
  guard @tokens.parse_tokens(raw) is Ok(spec) else {
    fail("expected acknowledged tokens spec to parse")
  }
  assert_true(@tokens.audit_tokens(spec) is Ok(_))
  let warnings = @tokens.audit_token_warnings(spec)
  assert_eq(warnings.length(), 1)
  assert_true(warnings[0].contains("'ink.danger'"))
}
