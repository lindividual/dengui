///|
#derive(Eq, Debug)
enum Tab {
  Explore
  Invest
  Saved
}

///|
#derive(Eq, Debug)
enum Page {
  Home
  Detail(Int32)
  Account
}

///|
fn start() -> @navigation.Navigation[Tab, Page, String] {
  @navigation.Navigation::new(Explore, Home)
  .add_tab(Invest, Home)
  .add_tab(Saved, Home)
}

///|
test "tab selection resumes an occurrence, not a route name" {
  let first = start().push(Detail(1))
  let second = first.push(Detail(1))
  assert_true(first.current().id != second.current().id)
  let fork = second.select(Invest).push(Account)
  assert_eq(fork.depth(), 1)
  assert_eq(fork.select(Explore).path(), second.path())
  assert_eq(fork.reset().select(Explore).back().current(), first.current())
  assert_eq(fork.add_tab(Explore, Account), fork)
  let copy = first.path()
  copy.clear()
  assert_eq(first.depth(), 1)
  assert_eq(start().pop().replace(Account), start())
  assert_eq(second.update(Detail(2)).current().id, second.current().id)
  assert_true(second.replace(Account).current().id != second.current().id)
}

///|
test "dismiss once, never pop a page with the same callback" {
  let page = start().push(Account)
  let overlay = page.present("private")
  assert_eq(overlay.push(Home).reset().select(Invest).present("other"), overlay)
  let closed = overlay.back(expected=overlay.version)
  assert_eq(closed.current(), page.current())
  assert_eq(closed.back(expected=overlay.version), closed)
  assert_false(closed.back().can_go_back())
  assert_eq(overlay.projection().path, [1, 4])
  assert_true(overlay.projection().presented)
  assert_eq(overlay.projection().retained, [1, 4, 2, 3])
}

///|
test "restoration validates every edge and native pop only accepts a live ancestor" {
  let app = start().push(Account)
  let allow = fn(_tab : Tab, parent : Page, child : Page) {
    (parent == Home && child == Detail(1)) ||
    (parent == Detail(1) && child == Detail(2))
  }
  assert_true(
    app.open_path(Invest, [Detail(1), Account], expected=app.version, allow~)
    is None,
  )
  assert_true(app.open_path(Saved, [], expected=1, allow~) is None)
  assert_true(
    app.present("ask").open_path(Invest, [], expected=app.version + 1, allow~)
    is None,
  )
  let restored = app
    .open_path(Invest, [Detail(1), Detail(2)], expected=app.version, allow~)
    .unwrap()
  assert_eq(restored.depth(), 2)
  assert_eq(
    restored.pop_to(app.current().id, expected=restored.version),
    restored,
  )
  assert_eq(restored.pop_to(2, expected=app.version), restored)
  assert_eq(restored.pop_to(2, expected=restored.version).current().route, Home)
  assert_eq(restored.select(Explore).path(), app.path())
}

///|
test "motion theme exports bounded native tokens" {
  let theme = @navigation.MotionTheme::new(
    card_ms=12000,
    parallax_percent=-3,
    press_percent=50,
    corner=99,
  )
  assert_eq(theme.card_ms, 800)
  assert_eq(theme.parallax_percent, 0)
  assert_eq(theme.press_percent, 90)
  assert_eq(theme.corner, 64)
  assert_eq(@navigation.MotionTheme::new().card_ms, 420)
}
