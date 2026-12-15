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
test "route projection validates path and retained visit identities" {
  let nav = start().push(Account).push(Detail(1))
  let proj = nav.projection()
  assert_true(proj.valid())
  let wire = ToJson::to_json(proj)
  let decoded : @navigation.Projection = @json.from_json(wire)
  assert_eq(decoded, proj)
  assert_eq(@navigation.Projection::read({}), Ok(None))
  assert_eq(@navigation.Projection::read(Json::array([])), Ok(None))
  assert_eq(@navigation.Projection::read({ "route": wire }), Ok(Some(proj)))
  let too_long : Array[Int32] = []
  for i in 1..<=66 {
    too_long.push(i)
  }
  let bads : Array[Json] = [
    {
      "version": 1,
      "tab": -1,
      "path": [1],
      "retained": [1],
      "presented": false,
    },
    { "version": 1, "tab": 0, "path": [], "retained": [1], "presented": false },
    {
      "version": 1,
      "tab": 0,
      "path": Json(too_long),
      "retained": Json(too_long),
      "presented": false,
    },
    {
      "version": 1,
      "tab": 0,
      "path": [1, 1],
      "retained": [1, 2, 3, 4, 5],
      "presented": false,
    },
    {
      "version": 1,
      "tab": 0,
      "path": [1, 4],
      "retained": [1, 4, 4],
      "presented": false,
    },
    {
      "version": 1,
      "tab": 0,
      "path": [1, 99],
      "retained": [1, 4, 5],
      "presented": false,
    },
  ]
  for bad_json in bads {
    let bad : @navigation.Projection = @json.from_json(bad_json)
    assert_false(bad.valid())
    assert_true(@navigation.Projection::read({ "route": bad_json }) is Err(_))
  }
  assert_true(@navigation.Projection::read({ "route": "bad" }) is Err(_))
}
