///|
/// Shared presentation tokens for native hosts. Interactions never wait for
/// these durations. A host or system motion preference can disable them.
#derive(Eq, Debug, ToJson)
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
