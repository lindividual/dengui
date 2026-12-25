///|
/// Pure MoonBit design tokens adapting to `@core.Environment.color_scheme`.
/// Zero host-side theme plumbing required — every host renders the exact same
/// resolved hex colors and radii.
pub(all) struct Theme {
  is_dark : Bool
  background : String
  surface : String
  surface_subtle : String
  surface_active : String
  border : String
  border_active : String
  text_primary : String
  text_secondary : String
  accent : String
  accent_text : String
  radius_sm : Double
  radius_md : Double
  radius_lg : Double
}

///|
pub fn Theme::light() -> Theme {
  {
    is_dark: false,
    background: "#FFFFFF",
    surface: "#FFFFFF",
    surface_subtle: "#F9FAFB",
    surface_active: "#FFF1F2",
    border: "#E5E7EB",
    border_active: "#FECDD3",
    text_primary: "#111827",
    text_secondary: "#6B7280",
    accent: "#FA233B",
    accent_text: "#BE123C",
    radius_sm: 8.0,
    radius_md: 12.0,
    radius_lg: 16.0,
  }
}

///|
pub fn Theme::dark() -> Theme {
  {
    is_dark: true,
    background: "#0B0B0F",
    surface: "#16161D",
    surface_subtle: "#1E1E28",
    surface_active: "#2E151B",
    border: "#2A2A36",
    border_active: "#881337",
    text_primary: "#F9FAFB",
    text_secondary: "#9CA3AF",
    accent: "#FA233B",
    accent_text: "#FDA4AF",
    radius_sm: 8.0,
    radius_md: 12.0,
    radius_lg: 16.0,
  }
}

///|
pub fn Theme::for_env(env : @core.Environment) -> Theme {
  if env.color_scheme == "dark" {
    Theme::dark()
  } else {
    Theme::light()
  }
}
