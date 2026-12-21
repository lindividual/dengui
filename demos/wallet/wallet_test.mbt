///|
fn ready() -> @core.Core[
  @core.Stored[@wallet.Model, @wallet.Saved],
  @core.StoredEvent[@wallet.Event],
] {
  let app = @wallet.runtime()
  let get = app.snapshot().effects[0]
  ignore(
    app
    .resolve_checked(get.id, kind=get.kind, { "ok": true, "found": false })
    .unwrap(),
  )
  app
}

///|
test "saved layout does not include data, preview can be discarded, rollback keeps latest data" {
  let app = ready()
  fn send(event : @wallet.Event) -> Unit {
    ignore(app.dispatch(@core.StoredEvent::send(event)))
  }
  send(Choose("daily"))
  send(Replay)
  assert_eq(app.model().model.saved.document, "")
  assert_true(app.slice_raw("wallet").unwrap().contains("680 USDT"))
  send(Privacy)
  assert_false(app.slice_raw("wallet").unwrap().contains("680 USDT"))
  send(Privacy)
  send(Save)
  let first = app.model().model.saved.document
  assert_false(first.contains("680 USDT"))
  assert_true(first.contains("/balances/USDT"))
  send(Credit)
  send(Replay)
  assert_true(app.slice_raw("wallet").unwrap().contains("日常收付"))
  assert_true(app.slice_raw("wallet").unwrap().contains("705 USDT"))
  send(Cancel)
  assert_eq(app.model().model.saved.document, first)
  send(Replay)
  send(Save)
  assert_eq(app.model().model.saved.revision, 2)
  assert_true(app.model().model.saved.document.contains("日常收付"))
  send(Restore)
  assert_eq(app.model().model.saved.revision, 3)
  assert_eq(app.model().model.saved.document, first)
  assert_true(app.slice_raw("wallet").unwrap().contains("$1,955.00"))
}

///|
test "live proposals are preview only and stale messages fail" {
  let app = ready()
  fn send(event : @wallet.Event) -> Unit {
    ignore(app.dispatch(@core.StoredEvent::send(event)))
  }
  let raw =
    #|{"version":"1.0","createSurface":{"surfaceId":"home","catalogId":"urn:dengui:wallet:v1","components":[{"id":"root","component":"Text","text":{"@path":"/balances/WBTC"}}]}}
  send(Choose("mix"))
  send(Live)
  send(Connect)
  send(Propose(1, raw))
  assert_eq(app.model().model.draft, "")
  send(Propose(0, raw))
  assert_true(app.slice_raw("wallet").unwrap().contains("0.025 WBTC"))
  assert_eq(app.model().model.saved.document, "")
  send(Cancel)
  send(Propose(0, raw))
  assert_eq(app.model().model.draft, "")
  send(Edit)
  send(Input(raw.replace(old="WBTC", new="BTC")))
  send(Preview)
  assert_true(app.slice_raw("wallet").unwrap().contains("0 BTC"))
  assert_false(app.slice_raw("wallet").unwrap().contains("0.025 BTC"))
  assert_true(@wallet.validate("", raw.replace(old="home", new="other")) != "")
  assert_true(
    @wallet.validate(
      "",
      raw.replace(old="{\"@path\":\"/balances/WBTC\"}", new="\"900 BTC\""),
    ) !=
    "",
  )
}
