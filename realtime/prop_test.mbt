///|
fn prop_backoff_bounded(triple : (Int32, Int32, Int32)) -> Bool {
  let (attempt, base, max_ms) = triple
  let safe_base = if base <= 0 {
    100
  } else if base > 600000 {
    600000
  } else {
    base
  }
  let safe_max = if max_ms < safe_base {
    safe_base
  } else if max_ms > 3600000 {
    3600000
  } else {
    max_ms
  }
  let out = @realtime.compute_backoff_ms(attempt, base, max_ms)
  out >= safe_base && out <= safe_max
}

///|
test "quickcheck realtime backoff stays bounded across all Int32 inputs" {
  @qc.quick_check_fn(prop_backoff_bounded, max_success=200, max_size=50)
}

///|
fn prop_realtime_state_invariants(ops : @qcm.NonEmptyArray[Int32]) -> Bool {
  let cfg = @realtime.RealtimeConfig::new(
    sub_key="ws:prop",
    url="wss://ex.test/ws",
    heartbeat_ms=1000,
    liveness_timeout_ms=500,
    base_backoff_ms=100,
    max_backoff_ms=2000,
  )
  let spec = @core.AppSpec::new(
    init=fn() { @core.pure(@realtime.realtime_init(cfg)) },
    update=@realtime.realtime_update,
    view_model=fn(m, _env) { @realtime.realtime_view_json(m) },
    decode_event=fn(_) { Err("unused") },
    subscriptions=@realtime.realtime_subscriptions,
  )
  let core = @core.Core::new(spec)
  ignore(core.snapshot())
  for raw in ops.0 {
    let op = (raw % 10 + 10) % 10
    let ev : @realtime.RealtimeEvent = match op {
      0 => Connect
      1 => Disconnect
      2 => WsOpened
      3 => WsClosed(Some("eof"))
      4 => WsError("err")
      5 => HeartbeatTick
      6 => PongReceived
      7 => LivenessTimeout
      8 => NetworkChanged((raw & 16) == 0)
      _ =>
        LifecycleChanged(if (raw & 32) == 0 { "background" } else { "active" })
    }
    let step = core.dispatch(ev)
    let m = core.model()
    if m.status != Connected && m.awaiting_pong {
      return false
    }
    if !m.enabled &&
      (step.active_subscriptions != 0 || core.pending_effects().length() != 0) {
      return false
    }
    if core.pending_effects().length() > 1 {
      return false
    }
  }
  true
}

///|
test "quickcheck realtime invariants across arbitrary event sequences" {
  @qc.quick_check_fn(
    prop_realtime_state_invariants,
    max_success=150,
    max_size=30,
  )
}
