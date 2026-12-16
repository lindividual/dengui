///|
test "a stream retains revisions, handles invalid frames and checks numeric references" {
  let core : @core.Core[Int32, Int32] = @ui.app(
    init=() => @core.pure(0),
    update=(delta, count) => @core.pure(count + delta),
    view=(count, _) => {
      @ui.ui_page("counter", Literal(count.to_string()), [
        @ui.stack([
          @ui.ui_section("actions", [
            Button(@ui.ui_button("add", Literal("Add"), @ui.ui_event(1))),
          ]),
        ]),
      ])
    },
  )
  guard @driver.Driver::new(core) is Ok(driver) else { fail("no screen") }
  for
    invalid in [
      b"", b"\xff", b"[]", b"private", b"{\"cmd\":\"activate\",\"id\":\"add\",\"rev\":\"current\"}",
    ] {
    let r = reply(driver, invalid)
    assert_true(r is { "ok": false, "rev": 1, .. })
    assert_false(r.stringify().contains("private"))
    assert_eq(core.model(), 0)
  }
  let add = b"{\"cmd\":\"activate\",\"id\":\"add\",\"rev\":1}"
  assert_true(
    reply(driver, add) is { "ok": true, "rev": next, .. } && next != 1,
  )
  assert_true(reply(driver, add) is { "ok": false, .. })
  assert_eq(core.model(), 1)
  assert_true(
    reply(driver, b"{\"cmd\":\"content\"}\r")
    is { "ok": true, "title": { "text": "1", .. }, .. },
  )
}

///|
test "driver created with strings resolves UiText::Key through reply" {
  let raw_strings =
    #|{
    #|  "name": "CliTest",
    #|  "default_locale": "en",
    #|  "locales": ["en", "ja"],
    #|  "entries": [
    #|    { "key": "app.title", "values": { "en": "Home", "ja": "ホーム" } }
    #|  ]
    #|}
  let strings = match @i18n.parse_strings(raw_strings) {
    Ok(spec) => spec
    Err(err) => fail(err)
  }
  let core : @core.Core[Int32, Int32] = @ui.app(
    init=() => @core.pure(0),
    update=(d, n) => @core.pure(n + d),
    view=(_, _) => @ui.ui_page("home", @ui.UiText::key("app.title"), []),
  )
  guard @driver.Driver::new(core, strings~) is Ok(driver) else {
    fail("no screen")
  }
  assert_true(
    reply(driver, b"{\"cmd\":\"content\"}")
    is { "ok": true, "title": { "key": "app.title", "text": "Home", .. }, .. },
  )
  assert_true(
    reply(
      driver, b"{\"cmd\":\"viewport\",\"width\":390,\"locale\":\"ja\",\"rev\":1}",
    )
    is { "ok": true, .. },
  )
  assert_true(
    reply(driver, b"{\"cmd\":\"content\"}")
    is {
      "ok": true,
      "title": { "key": "app.title", "text": "ホーム", .. },
      ..
    },
  )
}
