///|
/// Shared presentation tokens for native hosts. Interactions never wait for
/// these durations. A host or system motion preference can disable them.
#derive(Eq, Debug, ToJson, FromJson)
pub struct MotionTheme {
  route_ms : Int32
  tab_ms : Int32
  card_ms : Int32
  fade_ms : Int32
  press_ms : Int32
  release_ms : Int32
  press_percent : Int32
  parallax_percent : Int32
  corner : Int32
}

///|
pub fn MotionTheme::new(
  route_ms~ : Int32 = 340,
  tab_ms~ : Int32 = 240,
  card_ms~ : Int32 = 420,
  fade_ms~ : Int32 = 220,
  press_ms~ : Int32 = 75,
  release_ms~ : Int32 = 320,
  press_percent~ : Int32 = 96,
  parallax_percent~ : Int32 = 26,
  corner~ : Int32 = 22,
) -> MotionTheme {
  {
    route_ms: route_ms.clamp(min=80, max=800),
    tab_ms: tab_ms.clamp(min=80, max=800),
    card_ms: card_ms.clamp(min=80, max=800),
    fade_ms: fade_ms.clamp(min=80, max=800),
    press_ms: press_ms.clamp(min=30, max=200),
    release_ms: release_ms.clamp(min=80, max=800),
    press_percent: press_percent.clamp(min=90, max=100),
    parallax_percent: parallax_percent.clamp(min=0, max=50),
    corner: corner.clamp(min=0, max=64),
  }
}

///|
pub fn MotionTheme::default() -> MotionTheme {
  MotionTheme::new()
}

///|
pub fn MotionTheme::valid(self : MotionTheme) -> Bool {
  self.route_ms >= 80 &&
  self.route_ms <= 800 &&
  self.tab_ms >= 80 &&
  self.tab_ms <= 800 &&
  self.card_ms >= 80 &&
  self.card_ms <= 800 &&
  self.fade_ms >= 80 &&
  self.fade_ms <= 800 &&
  self.press_ms >= 30 &&
  self.press_ms <= 200 &&
  self.release_ms >= 80 &&
  self.release_ms <= 800 &&
  self.press_percent >= 90 &&
  self.press_percent <= 100 &&
  self.parallax_percent >= 0 &&
  self.parallax_percent <= 50 &&
  self.corner >= 0 &&
  self.corner <= 64
}

///|
pub fn MotionTheme::read(value : Json) -> Result[MotionTheme?, String] {
  guard value is Object(obj) else { return Ok(None) }
  match obj.get("motion_theme") {
    None => Ok(None)
    Some(raw) => {
      let theme : MotionTheme = @json.from_json(raw) catch {
        _ => return Err("invalid motion theme")
      }
      if theme.valid() {
        Ok(Some(theme))
      } else {
        Err("invalid motion theme")
      }
    }
  }
}
