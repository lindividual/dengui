# Portable motion theme

Export `dengui/motion` tokens alongside a route projection or `@ui.ui_page`.
Hosts bound incoming values and respect the user's motion preference.

```mbt check
///|
test "one theme for native hosts" {
  let theme = @motion.MotionTheme::new(card_ms=460, parallax_percent=24)
  assert_eq(theme.card_ms, 460)
  assert_eq(theme.route_ms, 340)
  assert_true(theme.valid())
}
```

| Keys | Defaults | Bounds |
| --- | --- | --- |
| `route_ms`, `tab_ms`, `card_ms`, `fade_ms`, `release_ms` | 340, 240, 420, 220, 320 | 80–800 ms |
| `press_ms` | 75 | 30–200 ms |
| `press_percent` | 96 | 90–100% |
| `parallax_percent` | 26 | 0–50% |
| `corner` | 22 | 0–64 pt/dp |

Run `moon test motion --target native` and `moon test motion --target js`.
