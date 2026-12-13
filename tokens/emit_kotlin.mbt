///|
/// Emit Jetpack Compose / Material 3 design tokens, immutable color palettes, and Theme composable.
fn format_kotlin_num(v : Double) -> String {
  let as_int = v.to_int()
  if as_int.to_double() == v {
    as_int.to_string()
  } else {
    v.to_string()
  }
}

///|
fn kotlin_font_weight(weight : Int32) -> String {
  match weight {
    100 => "FontWeight.W100"
    200 => "FontWeight.W200"
    300 => "FontWeight.W300"
    400 => "FontWeight.W400"
    500 => "FontWeight.W500"
    600 => "FontWeight.W600"
    700 => "FontWeight.W700"
    800 => "FontWeight.W800"
    900 => "FontWeight.W900"
    _ => "FontWeight(\{weight})"
  }
}

///|
fn has_m3_color_alias(spec : TokenSpec) -> Bool {
  for g in spec.colors {
    for t in g.tokens {
      if t.android is Some(_) {
        return true
      }
    }
  }
  false
}

///|
fn is_m3_color_scheme_param(slot : String) -> Bool {
  match slot {
    "primary"
    | "onPrimary"
    | "primaryContainer"
    | "onPrimaryContainer"
    | "inversePrimary"
    | "secondary"
    | "onSecondary"
    | "secondaryContainer"
    | "onSecondaryContainer"
    | "tertiary"
    | "onTertiary"
    | "tertiaryContainer"
    | "onTertiaryContainer"
    | "background"
    | "onBackground"
    | "surface"
    | "onSurface"
    | "surfaceVariant"
    | "onSurfaceVariant"
    | "surfaceTint"
    | "inverseSurface"
    | "inverseOnSurface"
    | "error"
    | "onError"
    | "errorContainer"
    | "onErrorContainer"
    | "outline"
    | "outlineVariant"
    | "scrim"
    | "surfaceBright"
    | "surfaceDim"
    | "surfaceContainer"
    | "surfaceContainerHigh"
    | "surfaceContainerHighest"
    | "surfaceContainerLow"
    | "surfaceContainerLowest" => true
    _ => false
  }
}

///|
fn find_palette_color_ref(
  spec : TokenSpec,
  group_name : String,
  token_name : String,
) -> String? {
  match spec.find_color(group_name + "." + token_name) {
    Some(_) =>
      Some(
        "palette." +
        @ident.kotlin(to_camel_case(group_name)) +
        "." +
        @ident.kotlin(to_camel_case(token_name)),
      )
    None => None
  }
}

///|
fn m3_color_scheme_mappings(spec : TokenSpec) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  let seen : Map[String, String] = Map([])
  for g in spec.colors {
    let gcamel = @ident.kotlin(to_camel_case(g.group))
    for t in g.tokens {
      match t.android {
        Some(alias_str) if alias_str.has_prefix("m3:") => {
          let slot = alias_str[3:].to_owned()
          if is_m3_color_scheme_param(slot) && !seen.contains(slot) {
            let ref_expr = "palette." +
              gcamel +
              "." +
              @ident.kotlin(to_camel_case(t.name))
            seen[slot] = ref_expr
            out.push((slot, ref_expr))
          }
        }
        _ => ()
      }
    }
  }
  if !seen.contains("primary") {
    let primary_ref = match find_palette_color_ref(spec, "accent", "primary") {
      Some(r) => Some(r)
      None => find_palette_color_ref(spec, "brand", "primary")
    }
    match primary_ref {
      Some(r) => {
        seen["primary"] = r
        out.push(("primary", r))
      }
      None => ()
    }
  }
  if !seen.contains("onPrimary") {
    let on_primary_ref = match
      find_palette_color_ref(spec, "accent", "on_primary") {
      Some(r) => Some(r)
      None => find_palette_color_ref(spec, "brand", "on_primary")
    }
    match on_primary_ref {
      Some(r) => {
        seen["onPrimary"] = r
        out.push(("onPrimary", r))
      }
      None => ()
    }
  }
  if !seen.contains("onBackground") {
    match seen.get("onSurface") {
      Some(r) => {
        seen["onBackground"] = r
        out.push(("onBackground", r))
      }
      None => ()
    }
  }
  out
}

///|
fn emit_m3_color_scheme_call(
  fn_name : String,
  mappings : Array[(String, String)],
  indent : String,
) -> String {
  if mappings.length() == 0 {
    return "\{indent}\{fn_name}()\n"
  }
  let mut out = "\{indent}\{fn_name}(\n"
  for i, pair in mappings {
    let comma = if i + 1 < mappings.length() { "," } else { "" }
    out = out + "\{indent}  \{pair.0} = \{pair.1}\{comma}\n"
  }
  out + "\{indent})\n"
}

///|
fn has_m3_typography_alias(spec : TokenSpec) -> Bool {
  for t in spec.typography {
    if t.android is Some(_) {
      return true
    }
  }
  false
}

///|
fn has_monospaced_typography(spec : TokenSpec) -> Bool {
  for t in spec.typography {
    if t.monospaced {
      return true
    }
  }
  false
}

///|
fn kotlin_palette_init(
  spec : TokenSpec,
  base_name : String,
  is_dark : Bool,
) -> String {
  let mut out = "\{base_name}ColorPalette(\n"
  for gi, g in spec.colors {
    let gcamel = @ident.kotlin(to_camel_case(g.group))
    let gclass = base_name + to_pascal_case(g.group) + "Colors"
    out = out + "    \{gcamel} = \{gclass}(\n"
    for ti, t in g.tokens {
      let tcamel = @ident.kotlin(to_camel_case(t.name))
      let rgba = match t.value {
        Fixed(c) => c
        Adaptive(light~, dark~) => if is_dark { dark } else { light }
      }
      let comma = if ti + 1 < g.tokens.length() { "," } else { "" }
      out = out + "      \{tcamel} = Color(0x\{rgba.to_argb_hex()}L)\{comma}\n"
    }
    let gcomma = if gi + 1 < spec.colors.length() { "," } else { "" }
    out = out + "    )\{gcomma}\n"
  }
  out + "  )"
}

///|
pub fn emit_kotlin(
  spec : TokenSpec,
  package_name~ : String = "ai.dengui.generated",
) -> String {
  let base_name = to_pascal_case(spec.name)
  let has_colors = spec.colors.length() > 0
  let has_dims = spec.dimensions.length() > 0
  let has_typo = spec.typography.length() > 0
  let uses_mono = has_monospaced_typography(spec)
  let m3_mappings = if has_colors { m3_color_scheme_mappings(spec) } else { [] }

  let mut out = "// Generated by dengui tokens from \{spec.name}. Do not edit manually.\n"
  out = out + "package \{package_name}\n\n"

  if has_colors {
    out = out + "import androidx.compose.foundation.isSystemInDarkTheme\n"
    out = out + "import androidx.compose.material3.ColorScheme\n"
    out = out + "import androidx.compose.material3.MaterialTheme\n"
    out = out + "import androidx.compose.material3.darkColorScheme\n"
    out = out + "import androidx.compose.material3.lightColorScheme\n"
  } else if has_m3_typography_alias(spec) {
    out = out + "import androidx.compose.material3.MaterialTheme\n"
  }
  if has_colors || has_m3_typography_alias(spec) {
    out = out + "import androidx.compose.runtime.Composable\n"
    out = out + "import androidx.compose.runtime.ReadOnlyComposable\n"
  }
  if has_colors {
    out = out + "import androidx.compose.runtime.CompositionLocalProvider\n"
    out = out + "import androidx.compose.runtime.Immutable\n"
    out = out + "import androidx.compose.runtime.staticCompositionLocalOf\n"
    out = out + "import androidx.compose.ui.graphics.Color\n"
  }
  if has_typo {
    out = out + "import androidx.compose.ui.text.TextStyle\n"
    if uses_mono {
      out = out + "import androidx.compose.ui.text.font.FontFamily\n"
    }
    out = out + "import androidx.compose.ui.text.font.FontWeight\n"
  }
  if has_dims {
    out = out + "import androidx.compose.ui.unit.Dp\n"
    out = out + "import androidx.compose.ui.unit.dp\n"
  }
  if has_typo {
    out = out + "import androidx.compose.ui.unit.sp\n"
  }
  out = out + "\n"

  if has_colors {
    for g in spec.colors {
      let gclass = base_name + to_pascal_case(g.group) + "Colors"
      out = out + "@Immutable\ndata class \{gclass}(\n"
      for i, t in g.tokens {
        let comma = if i + 1 < g.tokens.length() { "," } else { "" }
        out = out +
          "  val \{@ident.kotlin(to_camel_case(t.name))}: Color\{comma}\n"
      }
      out = out + ")\n\n"
    }
    out = out + "@Immutable\ndata class \{base_name}ColorPalette(\n"
    for i, g in spec.colors {
      let gcamel = @ident.kotlin(to_camel_case(g.group))
      let gclass = base_name + to_pascal_case(g.group) + "Colors"
      let comma = if i + 1 < spec.colors.length() { "," } else { "" }
      out = out + "  val \{gcamel}: \{gclass}\{comma}\n"
    }
    out = out + ")\n\n"
  }

  out = out + "object \{base_name}Tokens {\n"
  if has_colors {
    out = out +
      "  val Light: \{base_name}ColorPalette = " +
      kotlin_palette_init(spec, base_name, false) +
      "\n\n"
    out = out +
      "  val Dark: \{base_name}ColorPalette = " +
      kotlin_palette_init(spec, base_name, true) +
      "\n\n"
    out = out + "  val colors: \{base_name}ColorPalette\n"
    out = out + "    @Composable\n"
    out = out + "    @ReadOnlyComposable\n"
    out = out + "    get() = Local\{base_name}Colors.current\n\n"
    out = out + "  fun colorScheme(\n"
    out = out + "    palette: \{base_name}ColorPalette,\n"
    out = out + "    darkTheme: Boolean = false,\n"
    out = out + "  ): ColorScheme =\n"
    out = out + "    if (darkTheme) {\n"
    out = out +
      emit_m3_color_scheme_call("darkColorScheme", m3_mappings, "      ")
    out = out + "    } else {\n"
    out = out +
      emit_m3_color_scheme_call("lightColorScheme", m3_mappings, "      ")
    out = out + "    }\n\n"
    out = out +
      "  val LightColorScheme: ColorScheme = colorScheme(Light, darkTheme = false)\n\n"
    out = out +
      "  val DarkColorScheme: ColorScheme = colorScheme(Dark, darkTheme = true)\n"
  }

  for g in spec.dimensions {
    let gobj = to_pascal_case(g.group)
    out = out + "\n  object \{gobj} {\n"
    for t in g.tokens {
      match t.doc {
        Some(d) => out = out + "    // \{d}\n"
        None => ()
      }
      out = out +
        "    val \{@ident.kotlin(to_camel_case(t.name))}: Dp = \{format_kotlin_num(t.value)}.dp\n"
    }
    out = out + "  }\n"
  }

  if has_typo {
    out = out + "\n  object Typography {\n"
    for t in spec.typography {
      match t.doc {
        Some(d) => out = out + "    // \{d}\n"
        None => ()
      }
      let cname = @ident.kotlin(to_camel_case(t.name))
      let parts : Array[String] = [
        "fontSize = \{format_kotlin_num(t.size)}.sp",
        "fontWeight = \{kotlin_font_weight(t.weight)}",
        "lineHeight = \{format_kotlin_num(t.line_height)}.sp",
      ]
      if t.monospaced {
        parts.push("fontFamily = FontFamily.Monospace")
      }
      if t.monospaced_digit {
        parts.push("fontFeatureSettings = \"tnum\"")
      }
      out = out +
        "    val \{cname}: TextStyle = TextStyle(" +
        parts.join(", ") +
        ")\n"
      match t.android {
        Some(m3_style) => {
          out = out + "    val \{to_camel_case(t.name)}Semantic: TextStyle\n"
          out = out + "      @Composable\n"
          out = out + "      @ReadOnlyComposable\n"
          out = out + "      get() = MaterialTheme.typography.\{m3_style}\n"
        }
        None => ()
      }
    }
    out = out + "  }\n"
  }
  out = out + "}\n"

  if has_colors {
    out = out +
      "\nval Local\{base_name}Colors = staticCompositionLocalOf { \{base_name}Tokens.Light }\n\n"
    out = out + "@Composable\n"
    out = out + "fun \{base_name}Theme(\n"
    out = out + "  darkTheme: Boolean = isSystemInDarkTheme(),\n"
    out = out + "  useMaterial3Semantics: Boolean = true,\n"
    out = out +
      "  colorScheme: ColorScheme = if (darkTheme) \{base_name}Tokens.DarkColorScheme else \{base_name}Tokens.LightColorScheme,\n"
    out = out + "  content: @Composable () -> Unit,\n"
    out = out + ") {\n"
    out = out +
      "  val base = if (darkTheme) \{base_name}Tokens.Dark else \{base_name}Tokens.Light\n"
    out = out + "  MaterialTheme(colorScheme = colorScheme) {\n"
    if has_m3_color_alias(spec) {
      out = out + "    val resolved = if (useMaterial3Semantics) {\n"
      out = out + "      val scheme = MaterialTheme.colorScheme\n"
      out = out + "      base.copy(\n"
      let groups_with_m3 : Array[ColorGroup] = []
      for g in spec.colors {
        let mut group_has_m3 = false
        for t in g.tokens {
          if t.android is Some(_) {
            group_has_m3 = true
            break
          }
        }
        if group_has_m3 {
          groups_with_m3.push(g)
        }
      }
      for gi, g in groups_with_m3 {
        let gcamel = @ident.kotlin(to_camel_case(g.group))
        out = out + "        \{gcamel} = base.\{gcamel}.copy(\n"
        let m3_tokens : Array[(String, String)] = []
        for t in g.tokens {
          match t.android {
            Some(alias_str) =>
              m3_tokens.push(
                (@ident.kotlin(to_camel_case(t.name)), alias_str[3:].to_owned()),
              )
            None => ()
          }
        }
        for ti, pair in m3_tokens {
          let comma = if ti + 1 < m3_tokens.length() { "," } else { "" }
          out = out + "          \{pair.0} = scheme.\{pair.1}\{comma}\n"
        }
        let gcomma = if gi + 1 < groups_with_m3.length() { "," } else { "" }
        out = out + "        )\{gcomma}\n"
      }
      out = out + "      )\n"
      out = out + "    } else {\n"
      out = out + "      base\n"
      out = out + "    }\n"
    } else {
      out = out +
        "    val resolved = if (useMaterial3Semantics) base else base\n"
    }
    out = out +
      "    CompositionLocalProvider(Local\{base_name}Colors provides resolved, content = content)\n"
    out = out + "  }\n"
    out = out + "}\n"
  }
  out
}
