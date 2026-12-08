///|
fn prop_virtual_clock(delays : Array[Int32]) -> Bool {
  let fired : Array[Int32] = []
  let spec : @core.AppSpec[Int32, Int32] = @core.AppSpec::new(
    init=fn() { @core.pure(0) },
    update=fn(ev, m) {
      if ev >= 0 {
        @core.with_effect(
          m,
          @core.effect_timer_after(ev, fn(_) {
            fired.push(ev)
            None
          }),
        )
      } else {
        @core.with_effect(m, @core.effect_cancel(-ev))
      }
    },
    view_model=fn(m, _env) { Json::number(m.to_double()) },
    decode_event=fn(_) { Err("unused") },
  )
  let app = @testing.TestApp::start(spec)
  let mut max_due = 0
  let scheduled : Array[(Int32, Int32)] = []
  for raw in delays {
    let d = (raw % 2000 + 2000) % 2000
    app.dispatch(d)
    let effs = app.last_step().effects
    if effs.length() == 1 {
      scheduled.push((effs[0].id, d))
      if d > max_due {
        max_due = d
      }
    }
  }
  // Cancel every third scheduled timer by ID
  let cancelled : Map[Int32, Bool] = Map([])
  for i, pair in scheduled {
    if i % 3 == 0 {
      app.dispatch(-pair.0)
      cancelled[pair.0] = true
    }
  }
  let mut prev = 0
  for step in [100, 350, 700, 1500] {
    app.advance_ms(step)
    if app.now_ms() < prev {
      return false
    }
    prev = app.now_ms()
  }
  app.advance_ms(max_due + 10)
  if !app.core().is_settled() {
    return false
  }
  let mut expected_fired = 0
  for pair in scheduled {
    if !cancelled.contains(pair.0) {
      expected_fired = expected_fired + 1
    }
  }
  fired.length() == expected_fired
}

///|
test "quickcheck virtual clock monotonic advancement and cancellation" {
  @qc.quick_check_fn(prop_virtual_clock, max_success=150, max_size=25)
}
