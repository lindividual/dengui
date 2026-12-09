///|
test "chat_realtime sign-in hydrates sqlite, runs ws/net subs, and scopes slices" {
  let core = @core.Core::new(@chat_realtime.spec())
  let s0 = core.snapshot()
  assert_eq(s0.effects.length(), 1)
  assert_eq(s0.effects[0].kind, "storage.get")
  assert_eq(s0.sub_ops.length(), 0)

  // Empty storage marks hydrated while staying signed out
  ignore(
    core.resolve(
      s0.effects[0].id,
      "{\"ok\":true,\"found\":false,\"value\":null}",
    ),
  )
  assert_true(core.model().hydrated)
  assert_eq(core.model().auth.phase, @chat_realtime.AuthPhase::SignedOut)

  // Sign-in emits storage.set, haptic, and db.migrate (never db.query before migration finishes) AND starts net + ws subs
  let s_in = core.dispatch(
    @chat_realtime.ChatRealtimeEvent::Auth(SignIn("me@madolumo.com")),
  )
  assert_eq(s_in.sub_ops.length(), 2)
  assert_eq(s_in.active_subscriptions, 2)
  assert_true(s_in.changed_slices.contains("session"))
  assert_false(s_in.changed_slices.contains("messages"))

  // Verify db.migrate is emitted first and db.query is NOT emitted concurrently
  let mut migrate_id = -1
  let mut query_id = -1
  for eff in s_in.effects {
    if eff.kind == "db.migrate" {
      migrate_id = eff.id
    } else if eff.kind == "db.query" {
      query_id = eff.id
    }
  }
  assert_true(migrate_id > 0)
  assert_eq(query_id, -1)

  // Resolving db.migrate triggers db.query sequentially
  let s_migrated = core.resolve(
    migrate_id, "{\"ok\":true,\"from_version\":0,\"to_version\":1,\"applied\":1}",
  )
  for eff in s_migrated.effects {
    if eff.kind == "db.query" {
      query_id = eff.id
    }
  }
  assert_true(query_id > 0)
  let hydrated = core.resolve(
    query_id, "{\"ok\":true,\"rows\":[{\"id\":\"m1\",\"peer\":\"lin@madolumo.com\",\"body\":\"hi from db\",\"outgoing\":0,\"status\":\"sent\"}]}",
  )
  assert_eq(hydrated.changed_slices, ["messages"])
  assert_eq(core.model().messages.length(), 1)

  // Find active ws & net subscription IDs
  let subs = core.active_subscriptions()
  let mut ws_id = -1
  let mut net_id = -1
  for sub in subs {
    if sub.key == "ws:main" {
      ws_id = sub.id
    } else if sub.key == "net:path" {
      net_id = sub.id
    }
  }
  assert_true(ws_id > 0 && net_id > 0)

  // WS open + incoming DM + duplicate DM suppression
  ignore(core.resolve(ws_id, "{\"type\":\"open\"}"))
  assert_true(core.model().ws_connected)
  let dm = core.resolve(
    ws_id, "{\"type\":\"dm\",\"id\":\"srv-1\",\"peer\":\"lin@madolumo.com\",\"body\":\"hello\"}",
  )
  assert_eq(dm.changed_slices, ["messages"])
  assert_eq(core.model().messages.length(), 2)
  let dup = core.resolve(
    ws_id, "{\"type\":\"dm\",\"id\":\"srv-1\",\"peer\":\"lin@madolumo.com\",\"body\":\"hello\"}",
  )
  assert_false(dup.changed)

  // Typing draft ONLY dirties composer slice
  let typed = core.dispatch(
    @chat_realtime.ChatRealtimeEvent::EditDraft("reply"),
  )
  assert_eq(typed.changed_slices, ["composer"])

  // Optimistic send emits db.exec + ws.send + haptic, then ack marks Sent
  let sent = core.dispatch(@chat_realtime.ChatRealtimeEvent::Send)
  assert_eq(sent.effects.length(), 3)
  assert_eq(sent.effects[0].kind, "db.exec")
  assert_eq(sent.effects[1].kind, "ws.send")
  assert_eq(sent.effects[2].kind, "haptic.impact")
  assert_eq(
    core.model().messages[2].status,
    @chat_realtime.MessageStatus::Sending,
  )

  let acked = core.resolve(ws_id, "{\"type\":\"ack\",\"id\":\"local-2\"}")
  assert_eq(acked.changed_slices, ["messages"])
  assert_eq(core.model().messages[2].status, @chat_realtime.MessageStatus::Sent)

  // Network offline updates session slice and drops ws:main; online restores it
  let net = core.resolve(net_id, "{\"online\":false}")
  assert_false(core.model().online)
  assert_eq(net.changed_slices, ["session"])
  assert_eq(net.active_subscriptions, 1)
  let net_back = core.resolve(net_id, "{\"online\":true}")
  assert_true(core.model().online)
  assert_eq(net_back.active_subscriptions, 2)
  let online_ws_id = core
    .active_subscriptions()
    .filter(fn(s) { s.key == "ws:main" })[0].id

  // Backgrounding stops ws:main while keeping net:path, and drops stale ws frames
  let bg = core.set_env_json("{\"lifecycle\":\"background\"}")
  assert_eq(bg.sub_ops.length(), 1)
  assert_eq(bg.active_subscriptions, 1)
  let stale = core.resolve(
    online_ws_id, "{\"type\":\"dm\",\"id\":\"srv-2\",\"peer\":\"lin\",\"body\":\"stale\"}",
  )
  assert_false(stale.changed)

  // Foregrounding restarts ws:main
  let fg = core.set_env_json("{\"lifecycle\":\"active\"}")
  assert_eq(fg.sub_ops.length(), 1)
  assert_eq(fg.active_subscriptions, 2)

  // Session expiry stops all subscriptions and sets notice
  let new_ws_id = core
    .active_subscriptions()
    .filter(fn(s) { s.key == "ws:main" })[0].id
  let expired = core.resolve(new_ws_id, "{\"type\":\"auth_expired\"}")
  assert_eq(expired.active_subscriptions, 0)
  assert_eq(core.model().auth.phase, @chat_realtime.AuthPhase::SignedOut)
  assert_true(core.model().auth.expired_notice is Some(_))
}

///|
test "chat_realtime restores stored address, decodes json events, and handles sign-out" {
  let core = @core.Core::new(@chat_realtime.spec())
  let boot = core.snapshot()
  let restored = core.resolve(
    boot.effects[0].id,
    "{\"ok\":true,\"found\":true,\"value\":\"saved@madolumo.com\"}",
  )
  assert_eq(
    core.model().auth.phase,
    @chat_realtime.AuthPhase::SignedIn("saved@madolumo.com"),
  )
  assert_eq(restored.active_subscriptions, 2)

  assert_true(
    core.dispatch_json("{\"type\":\"edit_draft\",\"text\":\"yo\"}") is Ok(_),
  )
  assert_true(core.dispatch_json("{\"type\":\"send\"}") is Ok(_))
  assert_true(core.dispatch_json("{\"type\":\"sign_out\"}") is Ok(_))
  assert_eq(core.active_subscriptions().length(), 0)
  assert_true(core.dispatch_json("{\"type\":\"bad\"}") is Err(_))

  @chat_realtime.register()
  assert_true(@bridge.snapshot().contains("\"signed_in\":false"))
}

///|
test "chat_realtime v0.6 plugins, migrations, peer switching, and realtime reconnect" {
  let app = @testing.TestApp::start(@chat_realtime.spec())
  app.assert_emitted("storage.get")
  app.resolve_storage_get(None)
  app.assert_settled()

  // Apple Sign-In plugin flow triggers db.migrate + db.query
  app.dispatch_json("{\"type\":\"sign_in_apple\"}")
  app.assert_emitted("auth.apple_signin")
  app.resolve_effect(
    "auth.apple_signin",
    Json::object({
      "ok": Json::boolean(true),
      "email": Json::string("apple@madolumo.com"),
    }),
  )
  app.assert_emitted("db.migrate")
  app.resolve_db_migrate(from_version=0, to_version=1, applied=1)
  app.assert_emitted("db.query")
  app.resolve_db_query([])
  app.assert_settled()
  assert_eq(
    app.model().auth.phase,
    @chat_realtime.AuthPhase::SignedIn("apple@madolumo.com"),
  )

  // Peer switching + PhotosPicker -> http.upload -> banner auto-dismiss
  app.dispatch_json("{\"type\":\"select_peer\",\"peer\":\"kai@madolumo.com\"}")
  assert_eq(app.model().peer, "kai@madolumo.com")
  app.dispatch_json("{\"type\":\"pick_photo\"}")
  app.resolve_effect(
    "photos.pick",
    Json::object({
      "ok": Json::boolean(true),
      "path": Json::string("/tmp/pic.jpg"),
    }),
  )
  app.resolve_effect(
    "http.upload",
    Json::object({
      "ok": Json::boolean(true),
      "url": Json::string("https://cdn.madolumo.com/pic.jpg"),
    }),
  )
  assert_eq(app.model().messages.length(), 1)
  assert_eq(app.model().messages[0].peer, "kai@madolumo.com")
  assert_eq(app.model().banner, Some("Photo sent"))
  app.advance_ms(2600)
  assert_eq(app.model().banner, None)

  // StoreKit IAP plugin upgrade
  app.dispatch_json("{\"type\":\"upgrade_pro\"}")
  app.resolve_effect(
    "iap.purchase",
    Json::object({ "ok": Json::boolean(true) }),
  )
  assert_true(app.model().is_pro)
  app.advance_ms(2600)
  assert_eq(app.model().banner, None)

  // Realtime heartbeat -> pong, then liveness timeout -> backoff reconnect
  app.emit_sub("ws:main", Json::object({ "type": Json::string("open") }))
  app.assert_active_sub("ws:main:hb")
  app.emit_sub("ws:main:hb", Json::object({ "tick": Json::number(1.0) }))
  app.emit_sub("ws:main", Json::object({ "type": Json::string("pong") }))
  assert_false(app.model().realtime.awaiting_pong)

  // Second heartbeat without pong -> liveness timeout -> reconnect backoff timer -> connecting
  app.emit_sub("ws:main:hb", Json::object({ "tick": Json::number(2.0) }))
  app.advance_ms(11000)
  assert_eq(app.model().realtime.status, @realtime.RealtimeStatus::Connecting)

  // Google Sign-In after sign-out
  app.dispatch_json("{\"type\":\"sign_out\"}")
  app.dispatch_json("{\"type\":\"sign_in_google\"}")
  app.resolve_effect(
    "auth.google_signin",
    Json::object({
      "ok": Json::boolean(true),
      "email": Json::string("goog@madolumo.com"),
    }),
  )
  assert_eq(
    app.model().auth.phase,
    @chat_realtime.AuthPhase::SignedIn("goog@madolumo.com"),
  )
}

///|
test "chat_realtime failed migration marks hydrated without issuing db.query" {
  let app = @testing.TestApp::start(@chat_realtime.spec())
  app.resolve_storage_get(Some("saved@madolumo.com"))
  app.assert_emitted("db.migrate")
  app.resolve_effect(
    "db.migrate",
    Json::object({ "ok": Json::boolean(false), "error": Json::string("io error") }),
  )
  app.assert_settled()
  assert_true(app.model().hydrated)
}
