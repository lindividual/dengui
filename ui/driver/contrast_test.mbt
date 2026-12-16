///|
test "contrast includes tinted roles and full precision thresholds" {
  let style = @ui.UiStyle::default()
  let pairs = @driver.contrast_pairs(style)
  assert_eq(pairs.length(), 26)
  assert_true(pairs.all(pair => pair.ratio >= 4.5 && pair.ratio <= 21.0))
  let p = { ..style.light, ink: 0x777777, surface: 0xffffff, }
  let gray = @driver.contrast_pairs({ ..style, light: p, })
  assert_true(
    gray.any(pair => {
      pair.mode == "light" &&
      pair.foreground == "ink" &&
      pair.background == "surface" &&
      pair.ratio >= 4.47 &&
      pair.ratio < 4.5
    }),
  )
}

///|
test "contrast flags one broken appearance and updates on presentation without exposing events" {
  let app : @core.Core[Bool, Bool] = @ui.app(
    init=() => @core.pure(false),
    update=(fixed, _) => @core.pure(fixed),
    view=(fixed, _) => {
      let base = @ui.UiStyle::default()
      let dark = if fixed {
        base.dark
      } else {
        { ..base.dark, muted: base.dark.surface, }
      }
      let button = @ui.ui_button(
        "fix",
        Literal("Private label"),
        @ui.ui_event(true),
      )
      @ui.ui_page(
        "appearance",
        Literal("Account"),
        [@ui.stack([@ui.ui_section("actions", [Button(button)])])],
        style={ ..base, dark, },
      )
    },
  )
  guard @driver.Driver::new(app) is Ok(d) else { fail("missing app") }
  let first = d.command({ "cmd": "contrast" })
  guard first
    is {
      "ok": true,
      "rev": 1,
      "checked": 26,
      "passed": false,
      "minimum": 4.5,
      "worst": {
        "foreground": "muted",
        "background": "surface",
        "mode": "dark",
        "ratio": 1,
        "text": "#1B2827",
        "fill": "#1B2827",
        ..
      },
      "problems": Array(issues),
      ..
    } else {
    fail(first.stringify())
  }
  assert_true(
    issues.length() == 3 &&
    issues.all(item => item is { "mode": "dark", "foreground": "muted", .. }),
  )
  let error = d.command({ "cmd": "contrast", "expect": { "passed": true } })
  assert_true(error is { "ok": false, "rev": 1, "problems": [_, _, _], .. })
  assert_false(error.stringify().contains("Private label"))
  for invalid in [Json::null(), "4.5", 0.99, 21.1, true] {
    assert_true(
      d.command({ "cmd": "contrast", "minimum": invalid })
      is { "ok": false, "rev": 1, .. },
    )
  }
  assert_true(
    d.command({ "cmd": "contrast", "minimum": 1 }) is { "passed": true, .. },
  )
  assert_true(
    d.command({ "cmd": "activate", "id": "fix", "rev": 1 })
    is { "ok": true, .. },
  )
  assert_true(
    d.command({ "cmd": "contrast", "expect": { "passed": true } })
    is { "ok": true, "passed": true, "problems": [], .. },
  )
  assert_true(
    d.command({ "cmd": "contrast", "minimum": 21 }) is { "passed": false, .. },
  )
}
