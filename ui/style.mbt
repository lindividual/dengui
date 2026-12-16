///|
/// Opaque sRGB colors, written as 0xRRGGBB. Hosts choose the palette
/// from their live appearance without dispatching a model event.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct UiPalette {
  page : Int32
  surface : Int32
  ink : Int32
  muted : Int32
  accent : Int32
  hero : Int32
  on_hero : Int32
  highlight : Int32
}

///|
/// Shared logical dimensions. The paired layout switches back to one
/// column when two columns no longer fit at the user's font scale.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct UiStyle {
  light : UiPalette
  dark : UiPalette
  inset : Int32
  gap : Int32
  radius : Int32
  min_column : Int32
  max_width : Int32
  motion_ms : Int32
  serif : Bool
}

///|
/// Start with a complete light/dark style, then override individual fields.
/// Example: `let compact = { ..@ui.UiStyle::default(), gap: 12, motion_ms: 0 }`.
pub fn UiStyle::default() -> UiStyle {
  let light : UiPalette = {
    page: 0xf3f2ed,
    surface: 0xffffff,
    ink: 0x152d2a,
    muted: 0x596967,
    accent: 0x146253,
    hero: 0x133d38,
    on_hero: 0xfffdf5,
    highlight: 0xe6f3ba,
  }
  let dark : UiPalette = {
    ..light,
    page: 0x101817,
    surface: 0x1b2827,
    ink: 0xf1f5ee,
    muted: 0xb3c4c1,
    accent: 0x91e5cd,
  }
  {
    light,
    dark,
    inset: 16,
    gap: 20,
    radius: 20,
    min_column: 360,
    max_width: 1040,
    motion_ms: 200,
    serif: false,
  }
}

///|
fn UiStyle::valid(self : UiStyle) -> Bool {
  for p in [self.light, self.dark] {
    for
      rgb in [
        p.page,
        p.surface,
        p.ink,
        p.muted,
        p.accent,
        p.hero,
        p.on_hero,
        p.highlight,
      ] {
      if rgb < 0 || rgb > 0xffffff {
        return false
      }
    }
  }
  self.inset >= 0 &&
  self.inset <= 64 &&
  self.gap >= 0 &&
  self.gap <= 64 &&
  self.radius >= 0 &&
  self.radius <= 64 &&
  self.min_column >= 240 &&
  self.min_column <= 2048 &&
  self.max_width >= self.min_column + 2 * self.inset &&
  self.max_width <= 4096 &&
  self.motion_ms >= 0 &&
  self.motion_ms <= 1000
}

///|
/// Encode the same semantic screen with an optional shared presentation.
/// Invalid dimensions or colors fall back to the platform presentation.
///
/// ```mbt check
/// test {
///   let screen = @ui.ui_screen("feed", Literal("Feed"), [])
///   let style = { ..@ui.UiStyle::default(), serif: true, motion_ms: 180, }
///   assert_eq(@ui.UiStyle::read(screen.styled(style)), Ok(Some(style)))
/// }
/// ```
pub fn UiScreen::styled(self : UiScreen, style : UiStyle) -> Json {
  let value = self.to_json_value()
  if value is Object(obj) && style.valid() {
    obj["style"] = Json(style)
  }
  value
}

///|
/// Decode presentation independently from semantic interaction state.
/// Example: `let appearance = @ui.UiStyle::read(slice)`.
pub fn UiStyle::read(value : Json) -> Result[UiStyle?, String] {
  guard value is { "style": raw, .. } else { return Ok(None) }
  let style : UiStyle = @json.from_json(raw) catch {
    _ => return Err("invalid screen style")
  }
  if style.valid() {
    Ok(Some(style))
  } else {
    Err("invalid screen style bounds")
  }
}
