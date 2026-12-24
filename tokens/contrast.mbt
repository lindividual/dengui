///|
#derive(Eq, Debug)
pub(all) struct ContrastResult {
  fg : String
  bg : String
  mode : String
  fg_hex : String
  bg_hex : String
  ratio : Double
  min_ratio : Double
  passed : Bool
}

///|
fn clamp_byte(v : Int32) -> Int32 {
  if v < 0 {
    0
  } else if v > 255 {
    255
  } else {
    v
  }
}

///|
fn blend_channel(fg : Int32, bg : Int32, alpha : Double) -> Int32 {
  let out = @math.round(fg.to_double() * alpha + bg.to_double() * (1.0 - alpha))
  clamp_byte(out.to_int())
}

///|
pub fn composite_over(fg : Rgba, bg : Rgba) -> Rgba {
  if fg.a >= 255 {
    return {
      r: clamp_byte(fg.r),
      g: clamp_byte(fg.g),
      b: clamp_byte(fg.b),
      a: 255,
    }
  }
  let alpha = clamp_byte(fg.a).to_double() / 255.0
  {
    r: blend_channel(fg.r, bg.r, alpha),
    g: blend_channel(fg.g, bg.g, alpha),
    b: blend_channel(fg.b, bg.b, alpha),
    a: 255,
  }
}

///|
fn srgb_channel_to_linear(byte : Int32) -> Double {
  let c = clamp_byte(byte).to_double() / 255.0
  if c <= 0.04045 {
    c / 12.92
  } else {
    @math.pow((c + 0.055) / 1.055, 2.4)
  }
}

///|
pub fn relative_luminance(color : Rgba) -> Double {
  let r = srgb_channel_to_linear(color.r)
  let g = srgb_channel_to_linear(color.g)
  let b = srgb_channel_to_linear(color.b)
  0.2126 * r + 0.7152 * g + 0.0722 * b
}

///|
pub fn contrast_ratio(fg : Rgba, bg : Rgba) -> Double {
  let eff_fg = composite_over(fg, bg)
  let l_fg = relative_luminance(eff_fg)
  let l_bg = relative_luminance(bg)
  let lighter = if l_fg >= l_bg { l_fg } else { l_bg }
  let darker = if l_fg <= l_bg { l_fg } else { l_bg }
  (lighter + 0.05) / (darker + 0.05)
}

///|
fn resolve_color_for_mode(value : ColorValue, mode : String) -> Rgba {
  match value {
    Fixed(c) => c
    Adaptive(light~, dark~) => if mode == "dark" { dark } else { light }
  }
}

///|
fn format_ratio_2dp(v : Double) -> String {
  let scaled = @math.round(v * 100.0).to_int()
  let whole = scaled / 100
  let frac = scaled % 100
  let frac_str = if frac < 10 {
    "0" + frac.to_string()
  } else {
    frac.to_string()
  }
  whole.to_string() + "." + frac_str
}

///|
pub fn audit_tokens(
  spec : TokenSpec,
) -> Result[Array[ContrastResult], Array[String]] {
  let results : Array[ContrastResult] = []
  let errors : Array[String] = []
  for check in spec.contrast_checks {
    let fg_tok = match spec.find_color(check.fg) {
      Some(t) => t
      None => {
        errors.push("contrast check references missing fg color '\{check.fg}'")
        continue
      }
    }
    let bg_tok = match spec.find_color(check.bg) {
      Some(t) => t
      None => {
        errors.push("contrast check references missing bg color '\{check.bg}'")
        continue
      }
    }
    let modes : Array[String] = match check.mode {
      Light => ["light"]
      Dark => ["dark"]
      Both => ["light", "dark"]
    }
    for mode in modes {
      let fg_rgba = resolve_color_for_mode(fg_tok.value, mode)
      let bg_rgba = resolve_color_for_mode(bg_tok.value, mode)
      if bg_rgba.a < 255 {
        errors.push(
          "[\{mode}] background color '\{check.bg}' (\{bg_rgba.to_hex()}) must be opaque for contrast check",
        )
        continue
      }
      let ratio = contrast_ratio(fg_rgba, bg_rgba)
      let passed = ratio + 0.0001 >= check.min_ratio
      let fg_hex = fg_rgba.to_hex()
      let bg_hex = bg_rgba.to_hex()
      if !passed {
        let actual_s = format_ratio_2dp(ratio)
        let req_s = format_ratio_2dp(check.min_ratio)
        errors.push(
          "[\{mode}] contrast check failed: '\{check.fg}' (\{fg_hex}) on '\{check.bg}' (\{bg_hex}) has ratio \{actual_s}:1, requires >= \{req_s}:1",
        )
      }
      results.push({
        fg: check.fg,
        bg: check.bg,
        mode,
        fg_hex,
        bg_hex,
        ratio,
        min_ratio: check.min_ratio,
        passed,
      })
    }
  }
  if errors.length() > 0 {
    Err(errors)
  } else {
    Ok(results)
  }
}

///|
fn collect_checked_color_names(spec : TokenSpec) -> Map[String, Bool] {
  let checked : Map[String, Bool] = Map([])
  for check in spec.contrast_checks {
    checked[check.fg] = true
    checked[check.bg] = true
  }
  checked
}

///|
fn surface_check_coverage(spec : TokenSpec, fg_name : String) -> (Bool, Bool) {
  let mut has_light = false
  let mut has_dark = false
  for check in spec.contrast_checks {
    if check.fg == fg_name && check.bg.has_prefix("surface.") {
      match check.mode {
        Light => has_light = true
        Dark => has_dark = true
        Both => {
          has_light = true
          has_dark = true
        }
      }
    }
  }
  (has_light, has_dark)
}

///|
pub fn audit_token_warnings(spec : TokenSpec) -> Array[String] {
  let warnings : Array[String] = []
  let checked_names = collect_checked_color_names(spec)
  for g in spec.colors {
    for t in g.tokens {
      let qname = g.group + "." + t.name
      if g.group == "ink" {
        let (has_light, has_dark) = surface_check_coverage(spec, qname)
        if !has_light && !has_dark {
          warnings.push(
            "token '\{qname}' has no contrast_checks entry against any surface.* background",
          )
        } else if !has_light {
          warnings.push(
            "token '\{qname}' has contrast_checks against surface.* in dark mode only; missing light mode check",
          )
        } else if !has_dark {
          warnings.push(
            "token '\{qname}' has contrast_checks against surface.* in light mode only; missing dark mode check",
          )
        }
      }
      if (g.group == "ink" || checked_names.contains(qname)) &&
        !t.platform_contrast_acknowledged {
        let overrides : Array[String] = []
        match t.ios {
          Some(v) => overrides.push("ios='\{v}'")
          None => ()
        }
        match t.android {
          Some(v) => overrides.push("android='\{v}'")
          None => ()
        }
        if overrides.length() > 0 {
          let joined = overrides.join(", ")
          warnings.push(
            "token '\{qname}' carries unaudited platform override(s) (\{joined}) that bypass hex-based WCAG contrast_checks",
          )
        }
      }
    }
  }
  warnings
}
