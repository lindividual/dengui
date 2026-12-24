///|
fn timer_spec() -> @core.AppSpec[Array[Int32], Int32] {
  @core.AppSpec::new(
    init=() => @core.pure([]),
    update=(event, log) => {
      match event {
        0 =>
          @core.with_effects(log, [
            @core.effect_timer_after(20, _ => Some(1)),
            @core.effect_debounce("obsolete", 20, () => Some(2)),
            @core.effect_timer_after(20, _ => Some(3)),
          ])
        1 =>
          @core.with_effects(log + [event], [
            @core.effect_cancel_key("obsolete"),
            @core.effect_timer_after(0, _ => Some(4)).then_effect(_ => {
              Some(@core.effect_timer_after(5, _ => Some(5)))
            }),
          ])
        -1 =>
          @core.with_effect(log, @core.effect_timer_after(10, _ => Some(10)))
        -2 =>
          @core.with_effect(
            log,
            @core.effect_storage_get("value", _ => Some(11)).with_timeout(5, () => {
              Some(12)
            }),
          )
        -3 => @core.with_effect(log, @core.effect_timer_after(0, _ => Some(-3)))
        _ => @core.pure(log + [event])
      }
    },
    view_model=(model, _) => Json(model),
    decode_event=_ => Err("typed only"),
  )
}

///|
test "coincident timers run by ID and observe cancellation before the next callback" {
  let app = @testing.TestApp::start(timer_spec())
  app.start_trace()
  app.dispatch(0)
  assert_eq(app.next_ms(), Some(20L))
  assert_eq(app.try_advance_ms(19), Ok(0))
  assert_eq(app.try_advance_ms(1), Ok(3))
  assert_eq(app.model(), [1, 3, 4])
  assert_eq(app.next_ms(), Some(25L))
  app.advance_ms(5)
  assert_eq(app.model(), [1, 3, 4, 5])
  assert_eq(app.next_ms(), None)
  app.assert_settled()
  app.assert_replay_verified()
}

///|
test "clock keeps full time beyond the old 32-bit horizon and rejects invalid moves" {
  let app = @testing.TestApp::start(timer_spec())
  assert_eq(app.try_advance_ms(2147483646), Ok(0))
  app.dispatch(-1)
  assert_eq(app.next_ms(), Some(2147483656L))
  app.advance_ms(-2)
  assert_true(app.try_advance_ms(-1) is Err(_))
  assert_true(app.try_advance_ms(1, max_steps=0) is Err(_))
  assert_eq(app.elapsed_ms(), 2147483646L)
  assert_eq(app.try_advance_ms(9), Ok(0))
  assert_eq(app.elapsed_ms(), 2147483655L)
  assert_eq(app.now_ms(), 2147483647)
  app.advance_ms(1)
  assert_eq(app.model(), [10])
  app.assert_settled()
}

///|
test "manual replies and coupled timeouts cannot leave phantom callbacks" {
  let app = @testing.TestApp::start(timer_spec())
  app.dispatch(-2)
  assert_eq(app.next_ms(), Some(5L))
  app.resolve_storage_get(None)
  assert_eq(app.next_ms(), None)
  app.dispatch(-1)
  app.resolve_effect("timer.after", { "ok": true })
  assert_eq(app.next_ms(), None)
  app.dispatch(-2)
  assert_eq(app.try_advance_ms(20), Ok(1))
  assert_eq(app.model(), [11, 10, 12])
  app.assert_settled()
}

///|
test "budget pauses at the last callback, preserving work at the same deadline" {
  let app = @testing.TestApp::start(timer_spec())
  app.dispatch(0)
  assert_true(app.try_advance_ms(30, max_steps=1) is Err(_))
  assert_eq(app.elapsed_ms(), 20L)
  assert_eq(app.model(), [1])
  assert_eq(app.next_ms(), Some(20L))
  assert_eq(app.try_advance_ms(10, max_steps=3), Ok(3))
  assert_eq(app.elapsed_ms(), 30L)
  assert_eq(app.model(), [1, 3, 4, 5])
  app.assert_settled()
  app.dispatch(-3)
  assert_true(app.try_advance_ms(5, max_steps=4) is Err(_))
  assert_eq(app.elapsed_ms(), 30L)
  assert_eq(app.next_ms(), Some(30L))
  app.advance_ms(1)
  assert_eq(app.violations().length(), 1)
}

///|
test "interval restart resets tick and a stop in its own callback removes the next tick" {
  let spec : @core.AppSpec[Array[Int32], Int32] = @core.AppSpec::new(
    init=() => @core.pure([]),
    update=(event, log) => @core.pure(log + [event]),
    subscriptions=(log, _) => {
      if log.length() >= 3 {
        []
      } else {
        let period = if log.length() == 2 { 25 } else { 1 }
        [
          @core.sub_interval("pulse", period, data => {
            match data {
              { "tick": Number(t, ..), .. } => Some(t.to_int())
              _ => None
            }
          }),
        ]
      }
    },
    view_model=(log, _) => Json(log),
    decode_event=_ => Err("typed only"),
  )
  let manual = @testing.TestApp::start(spec)
  manual.advance_ms(100)
  assert_eq(manual.model(), [])
  manual.emit_sub("pulse", { "tick": 7 })
  assert_eq(manual.model(), [7])
  let app = @testing.TestApp::start(spec, intervals=true)
  assert_eq(app.next_ms(), Some(10L))
  app.start_trace()
  assert_eq(app.try_advance_ms(20), Ok(2))
  assert_eq(app.model(), [1, 2])
  assert_eq(app.next_ms(), Some(45L))
  assert_eq(app.try_advance_ms(100), Ok(1))
  assert_eq(app.model(), [1, 2, 1])
  assert_eq(app.next_ms(), None)
  app.assert_no_sub("pulse")
  app.assert_replay_verified()
}

///|
test "custom observers see every step exactly once and can stop safely" {
  let app = @core.Core::new(timer_spec())
  let clock = @testing.VirtualClock::new()
  clock.record(app.snapshot())
  let setup = app.dispatch(0)
  clock.record(setup)
  assert_eq(clock.advance(app, 4), Ok(0))
  clock.record(setup)
  assert_eq(clock.next_ms(), Some(20L))
  assert_eq(clock.scheduled(), 3)
  let mut seen = 0
  let stopped = clock.advance(app, 25, on_step=_ => {
    if clock.advance(app, 1) is Err(_) {
      seen += 1
    }
    Err("stop")
  })
  assert_eq(stopped, Err("stop"))
  assert_eq(seen, 1)
  assert_eq(clock.now_ms(), 20L)
  assert_eq(clock.scheduled(), 2)
  assert_eq(clock.advance(app, 5), Ok(3))
  assert_eq(app.model(), [1, 3, 4, 5])
  assert_eq(clock.scheduled(), 0)
  clock.record(app.dispatch(-1))
  ignore(app.resolve(app.pending_effects()[0].id, "{}"))
  assert_true(clock.advance(app, 15) is Err(_))
  assert_eq(clock.scheduled(), 0)
}
