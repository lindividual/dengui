///|
fn rt_spec() -> @core.AppSpec[@realtime.RealtimeModel, @realtime.RealtimeEvent] {
  let cfg = @realtime.RealtimeConfig::new(
    sub_key="ws:chat",
    url="wss://example.test/ws",
    headers={ "Authorization": "Bearer test" },
    heartbeat_ms=5000,
    liveness_timeout_ms=2000,
    base_backoff_ms=500,
    max_backoff_ms=4000,
  )
  @core.AppSpec::new(
    init=fn() { @core.pure(@realtime.realtime_init(cfg)) },
    update=@realtime.realtime_update,
    view_model=fn(m, _env) { @realtime.realtime_view_json(m) },
    decode_event=fn(json) {
      guard json is Object(obj) else { return Err("expected object") }
      match obj.get("type") {
        Some(String("connect")) => Ok(Connect)
        Some(String("disconnect")) => Ok(Disconnect)
        _ => Err("unknown event")
      }
    },
    subscriptions=@realtime.realtime_subscriptions,
  )
}

///|
test "realtime lifecycle: connect, open, heartbeat/pong, liveness timeout, backoff, and recover" {
  let core = @core.Core::new(rt_spec())
  let s0 = core.snapshot()
  assert_eq(s0.active_subscriptions, 0)

  // Connect declares net + ws subscriptions
  let s1 = core.dispatch(Connect)
  assert_eq(core.model().status, Connecting)
  assert_eq(s1.active_subscriptions, 2)

  // WsOpened transitions to Connected and starts heartbeat interval sub (3 active subs)
  let s2 = core.dispatch(WsOpened)
  assert_eq(core.model().status, Connected)
  assert_eq(core.model().connected_count, 1)
  assert_eq(s2.active_subscriptions, 3)

  // Heartbeat sends ws.send + schedules keyed liveness timer
  let s3 = core.dispatch(HeartbeatTick)
  assert_true(core.model().awaiting_pong)
  assert_eq(s3.effects.length(), 2)
  assert_eq(s3.effects[0].kind, "ws.send")
  assert_eq(s3.effects[1].kind, "timer.after")
  let liveness_id = s3.effects[1].id

  // Pong cancels liveness timer
  let s4 = core.dispatch(PongReceived)
  assert_false(core.model().awaiting_pong)
  assert_eq(s4.cancelled_effects, [liveness_id])
  assert_eq(core.pending_effects().length(), 0)

  // Missing pong -> LivenessTimeout schedules Reconnect with backoff
  let s5 = core.dispatch(HeartbeatTick)
  assert_eq(s5.pending_effects, 1)
  let s6 = core.dispatch(LivenessTimeout)
  assert_true(
    match core.model().status {
      Reconnecting(attempt=1, ..) => true
      _ => false
    },
  )
  assert_eq(core.pending_effects().length(), 1)
  assert_eq(s6.active_subscriptions, 1) // net remains, ws/hb stopped while waiting

  // Reconnect timer fires -> Connecting again
  let reconnect_id = core.pending_effects()[0].id
  ignore(core.resolve(reconnect_id, "{\"ok\":true}"))
  assert_eq(core.model().status, Connecting)
}

///|
test "realtime pauses on offline/background and resets cleanly on disconnect" {
  let core = @core.Core::new(rt_spec())
  ignore(core.snapshot())
  ignore(core.dispatch(Connect))
  ignore(core.dispatch(WsOpened))

  // Offline drops socket & heartbeat, preserves enabled=true
  let off = core.dispatch(NetworkChanged(false))
  assert_eq(core.model().status, Disconnected)
  assert_eq(off.active_subscriptions, 1)

  // Online resumes Connecting immediately
  let on = core.dispatch(NetworkChanged(true))
  assert_eq(core.model().status, Connecting)
  assert_eq(on.active_subscriptions, 2)

  // Background pauses, foreground resumes
  ignore(core.dispatch(LifecycleChanged("background")))
  assert_eq(core.model().status, Disconnected)
  ignore(core.dispatch(LifecycleChanged("active")))
  assert_eq(core.model().status, Connecting)

  // WsError triggers Reconnecting; Disconnect clears pending timer and all subs
  ignore(core.dispatch(WsError("econnreset")))
  assert_eq(core.pending_effects().length(), 1)
  let disc = core.dispatch(Disconnect)
  assert_eq(disc.active_subscriptions, 0)
  assert_eq(core.pending_effects().length(), 0)
  assert_true(@realtime.realtime_view_json(core.model()) is Object(_))
  assert_eq(@realtime.realtime_status_name(core.model().status), "disconnected")
}
