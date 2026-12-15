///|
test "motion theme exports bounded native tokens" {
  let theme = @motion.MotionTheme::new(
    card_ms=12000,
    parallax_percent=-3,
    press_percent=50,
    corner=99,
  )
  assert_eq(theme.card_ms, 800)
  assert_eq(theme.parallax_percent, 0)
  assert_eq(theme.press_percent, 90)
  assert_eq(theme.corner, 64)
  assert_eq(@motion.MotionTheme::default(), @motion.MotionTheme::new())
  assert_eq(@motion.MotionTheme::new().card_ms, 420)
  assert_eq(ToJson::to_json(@motion.MotionTheme::new()), {
    "route_ms": 340,
    "tab_ms": 240,
    "card_ms": 420,
    "fade_ms": 220,
    "press_ms": 75,
    "release_ms": 320,
    "press_percent": 96,
    "parallax_percent": 26,
    "corner": 22,
  })
}

///|
test "motion theme validates bounds and round-trips through JSON" {
  let custom = @motion.MotionTheme::new(
    route_ms=300,
    tab_ms=200,
    card_ms=460,
    fade_ms=180,
    press_ms=60,
    release_ms=280,
    press_percent=95,
    parallax_percent=24,
    corner=18,
  )
  assert_true(custom.valid())
  let wire = ToJson::to_json(custom)
  let decoded : @motion.MotionTheme = @json.from_json(wire)
  assert_eq(decoded, custom)
  assert_eq(@motion.MotionTheme::read({}), Ok(None))
  assert_eq(@motion.MotionTheme::read(Json::array([])), Ok(None))
  assert_eq(
    @motion.MotionTheme::read({ "motion_theme": wire }),
    Ok(Some(custom)),
  )
  let base : Map[String, Json] = {
    "route_ms": 340,
    "tab_ms": 240,
    "card_ms": 420,
    "fade_ms": 220,
    "press_ms": 75,
    "release_ms": 320,
    "press_percent": 96,
    "parallax_percent": 26,
    "corner": 22,
  }
  for
    (key, val) in [
      ("route_ms", 79),
      ("route_ms", 801),
      ("tab_ms", 79),
      ("card_ms", 801),
      ("fade_ms", 79),
      ("press_ms", 29),
      ("press_ms", 201),
      ("release_ms", 79),
      ("press_percent", 89),
      ("press_percent", 101),
      ("parallax_percent", -1),
      ("parallax_percent", 51),
      ("corner", -1),
      ("corner", 65),
    ] {
    let bad_map = base.copy()
    bad_map[key] = Json(val)
    let bad_json = Json::object(bad_map)
    let bad : @motion.MotionTheme = @json.from_json(bad_json)
    assert_false(bad.valid())
    assert_true(
      @motion.MotionTheme::read({ "motion_theme": bad_json }) is Err(_),
    )
  }
  assert_true(@motion.MotionTheme::read({ "motion_theme": 42 }) is Err(_))
}
