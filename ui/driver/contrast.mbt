///|
#derive(Eq, Debug, ToJson)
pub struct ContrastPair {
  mode : String
  foreground : String
  background : String
  text : String
  fill : String
  ratio : Double
}

///|
fn rgb(value : Int32, alpha~ : Int32 = 255) -> @tokens.Rgba {
  { r: (value >> 16) & 255, g: (value >> 8) & 255, b: value & 255, a: alpha, }
}

///|
pub fn contrast_pairs(style : @ui.UiStyle) -> Array[ContrastPair] {
  let pairs : Array[ContrastPair] = []
  for (mode, p) in [("light", style.light), ("dark", style.dark)] {
    fn check(
      foreground : String,
      fg : @tokens.Rgba,
      background : String,
      bg : @tokens.Rgba,
    ) -> Unit {
      let text = @tokens.composite_over(fg, bg)
      pairs.push({
        mode,
        foreground,
        background,
        text: text.to_hex(),
        fill: bg.to_hex(),
        ratio: @tokens.contrast_ratio(text, bg),
      })
    }
    let tinted = @tokens.composite_over(rgb(p.accent, alpha=26), rgb(p.surface))
    for
      (name, fill) in [
        ("page", rgb(p.page)),
        ("surface", rgb(p.surface)),
        ("tinted_surface", tinted),
      ] {
      check("ink", rgb(p.ink), name, fill)
      check("muted", rgb(p.muted), name, fill)
      check("accent", rgb(p.accent), name, fill)
    }
  }
  pairs
}

///|
fn[Model, Event] Driver::contrast(
  self : Driver[Model, Event],
  input : Json,
) -> Json {
  guard self.session.style() is Some(style) else {
    return self.error("contrast requires a shared screen style")
  }
  guard input is Object(args) &&
    args.get("minimum").unwrap_or(4.5) is Number(minimum, ..) &&
    minimum >= 1.0 &&
    minimum <= 21.0 else {
    return self.error("expected contrast minimum in 1..21")
  }
  let pairs = contrast_pairs(style)
  let problems = pairs.filter(pair => pair.ratio < minimum)
  let worst = pairs.fold(init=pairs[0], (a, b) => {
    if b.ratio < a.ratio {
      b
    } else {
      a
    }
  })
  let reply = self.session.command({ "cmd": "state" })
  if reply is Object(fields) {
    fields["checked"] = Json(pairs.length())
    fields["minimum"] = Json(minimum)
    fields["passed"] = Json(problems.is_empty())
    fields["worst"] = Json(worst)
    fields["problems"] = Json(problems)
  }
  reply
}
