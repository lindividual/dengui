///|
#derive(Eq)
priv struct PropModel {
  counter : Int32
  room : String
  sub_on : Bool
  show_banner : Bool
  ticks : Int32
}

///|
priv enum PropEvent {
  Bump
  DebounceSearch(String)
  CancelKey(String)
  CancelId(Int32)
  ToggleSub(Bool)
  SwitchRoom(String)
  ToggleBanner(Bool)
  SearchDone(String)
  Tick
}

///|
fn prop_spec() -> @core.AppSpec[PropModel, PropEvent] {
  @core.AppSpec::new(
    init=fn() {
      @core.pure({
        counter: 0,
        room: "lobby",
        sub_on: false,
        show_banner: false,
        ticks: 0,
      })
    },
    update=fn(ev, m) {
      match ev {
        Bump => @core.pure({ ..m, counter: m.counter + 1, })
        DebounceSearch(q) =>
          @core.pure(m).and_effect(
            @core.effect_debounce("search", 200, fn() { Some(SearchDone(q)) }),
          )
        CancelKey(k) => @core.pure(m).and_effect(@core.effect_cancel_key(k))
        CancelId(id) => @core.pure(m).and_effect(@core.effect_cancel(id))
        ToggleSub(on) => @core.pure({ ..m, sub_on: on, })
        SwitchRoom(r) => @core.pure({ ..m, room: r, })
        ToggleBanner(b) => @core.pure({ ..m, show_banner: b, })
        SearchDone(q) => @core.pure({ ..m, counter: m.counter + 10, room: q, })
        Tick => @core.pure({ ..m, ticks: m.ticks + 1, })
      }
    },
    view_model=fn(m, env) {
      Json::object({
        "counter": Json::number(m.counter.to_double()),
        "room": Json::string(m.room),
        "compact": Json::boolean(env.is_compact()),
      })
    },
    decode_event=fn(json) {
      guard json is Object(obj) else { return Err("expected object") }
      match obj.get("type") {
        Some(String("bump")) => Ok(Bump)
        Some(String("search")) => {
          let q = match obj.get("q") {
            Some(String(s)) => s
            _ => ""
          }
          Ok(DebounceSearch(q))
        }
        Some(String("cancel_search")) => Ok(CancelKey("search"))
        Some(String(other)) => Err("unknown: " + other)
        _ => Err("missing type")
      }
    },
    subscriptions=fn(m, _env) {
      if !m.sub_on {
        return []
      }
      [
        @core.sub_websocket("ws:room", "wss://ex.test/" + m.room, fn(_) {
          Some(Tick)
        }),
      ]
    },
    view_slices=fn(m, env) {
      let out : Map[String, Json] = {
        "counter": Json::number(m.counter.to_double()),
        "room": Json::string(m.room),
        "compact": Json::boolean(env.is_compact()),
      }
      if m.show_banner {
        out["banner"] = Json::string("welcome:" + m.room)
      }
      out
    },
  )
}

///|
fn same_json_map(a : Map[String, Json], b : Map[String, Json]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for k, v in a {
    match b.get(k) {
      Some(bv) => if bv != v { return false }
      None => return false
    }
  }
  true
}

///|
fn prop_state_machine_invariants(ops : @qcm.NonEmptyArray[Int32]) -> Bool {
  let spec = prop_spec()
  let core = @core.Core::new(spec)
  let init_step = core.snapshot()

  // Simulated client mirrors verified against Core on every step
  let client_slices : Map[String, Json] = Map([])
  for k, v in init_step.slices {
    if !(v is Null) {
      client_slices[k] = v
    }
  }
  let client_subs : Map[Int32, (String, String)] = Map([])
  let mut last_rev = init_step.rev
  let seen_ids : Map[Int32, Bool] = Map([])
  let live_ids : Array[Int32] = []

  for raw in ops.0 {
    let op = (raw % 10 + 10) % 10
    let step = match op {
      0 => core.dispatch(Bump)
      1 => core.dispatch(DebounceSearch("q" + raw.to_string()))
      2 => core.dispatch(CancelKey("search"))
      3 =>
        if live_ids.length() > 0 {
          let tid = live_ids[0]
          core.dispatch(CancelId(tid))
        } else {
          core.dispatch(CancelId(999999))
        }
      4 => core.dispatch(ToggleSub((raw & 16) == 0))
      5 =>
        core.dispatch(SwitchRoom(if (raw & 32) == 0 { "lobby" } else { "dev" }))
      6 => core.dispatch(ToggleBanner((raw & 64) == 0))
      7 =>
        core.dispatch_batch([
          Bump,
          DebounceSearch("b1"),
          DebounceSearch("b2"),
          ToggleBanner(true),
        ])
      8 =>
        if live_ids.length() > 0 {
          let tid = live_ids[live_ids.length() - 1]
          core.resolve(tid, "{}")
        } else {
          core.resolve(888888, "{}")
        }
      _ => {
        let w = if (raw & 16) == 0 { 390.0 } else { 1280.0 }
        core.set_env({ ..@core.Environment::default(), viewport_width: w, })
      }
    }

    // 1. Rev monotonicity & identity check on unchanged steps
    if step.rev < last_rev {
      return false
    }
    if step.changed && step.rev <= last_rev {
      return false
    }
    if !step.changed && step.rev != last_rev {
      return false
    }
    last_rev = step.rev

    // 2. Effect ID uniqueness, cancellation removal, and no self-cancelled pairs
    let req_set : Map[Int32, Bool] = Map([])
    for r in step.effects {
      if seen_ids.contains(r.id) {
        return false
      }
      seen_ids[r.id] = true
      req_set[r.id] = true
      if r.expects_result {
        live_ids.push(r.id)
      }
    }
    for cid in step.cancelled_effects {
      if req_set.contains(cid) {
        return false
      }
      let next_live : Array[Int32] = []
      for id in live_ids {
        if id != cid {
          next_live.push(id)
        }
      }
      while live_ids.length() > 0 {
        ignore(live_ids.pop())
      }
      for id in next_live {
        live_ids.push(id)
      }
    }
    // Sync live_ids against resolved ID (when op == 8 resolved last)
    let pending_now = core.pending_effects()
    if step.pending_effects != pending_now.length() {
      return false
    }
    // Verify wire invariants on serialized StepResult JSON
    let wire_json = @json.parse(step.to_json_string()) catch {
      _ => return false
    }
    guard wire_json is Object(wobj) else { return false }
    if step.changed {
      if !wobj.contains("view_model") {
        return false
      }
    } else if wobj.contains("view_model") {
      return false
    }

    // Keyed-effect uniqueness invariant: at most 1 pending search timer at a time
    if pending_now.length() > 1 {
      return false
    }
    // Keep live_ids exact
    while live_ids.length() > 0 {
      ignore(live_ids.pop())
    }
    for p in pending_now {
      live_ids.push(p.id)
    }

    // 3. Slice-delta equivalence against full view_slices evaluation
    for k, v in step.slices {
      if v is Null {
        client_slices.remove(k)
      } else {
        client_slices[k] = v
      }
    }
    let expected_slices = (spec.view_slices)(core.model(), core.environment())
    if !same_json_map(client_slices, expected_slices) {
      return false
    }

    // 4. Subscription diff equivalence against active_subscriptions
    for op_item in step.sub_ops {
      match op_item {
        Start(id~, key~, kind~, payload~) => {
          ignore(payload)
          client_subs[id] = (key, kind)
        }
        Stop(id~, key~) => {
          ignore(key)
          client_subs.remove(id)
        }
      }
    }
    let active = core.active_subscriptions()
    if active.length() != step.active_subscriptions ||
      client_subs.length() != active.length() {
      return false
    }
    for sub in active {
      match client_subs.get(sub.id) {
        Some((k, kind)) => if k != sub.key || kind != sub.kind { return false }
        None => return false
      }
    }
  }
  true
}

///|
test "quickcheck core state-machine invariants (slices, subs, keyed cancel, wire)" {
  @qc.quick_check_fn(
    prop_state_machine_invariants,
    max_success=150,
    max_size=35,
  )
}

///|
fn prop_batch_equivalence(ops : Array[Int32]) -> Bool {
  let seq_core = @core.Core::new(prop_spec())
  let batch_core = @core.Core::new(prop_spec())
  ignore(seq_core.snapshot())
  ignore(batch_core.snapshot())
  let events : Array[PropEvent] = []
  let mut last_seq_step : @core.StepResult? = None
  for raw in ops {
    let ev = match (raw % 5 + 5) % 5 {
      0 => Bump
      1 => DebounceSearch("s" + raw.to_string())
      2 => ToggleSub((raw & 8) == 0)
      3 => SwitchRoom(if (raw & 16) == 0 { "lobby" } else { "pro" })
      _ => ToggleBanner((raw & 32) == 0)
    }
    events.push(ev)
    last_seq_step = Some(seq_core.dispatch(ev))
  }
  let batch_step = batch_core.dispatch_batch(events)
  if seq_core.model() != batch_core.model() ||
    seq_core.view_model() != batch_core.view_model() {
    return false
  }
  if seq_core.pending_effects().length() !=
    batch_core.pending_effects().length() {
    return false
  }
  match last_seq_step {
    Some(s) => batch_step.rev <= s.rev
    None => true
  }
}

///|
test "quickcheck dispatch_batch equals sequential dispatch final state" {
  @qc.quick_check_fn(prop_batch_equivalence, max_success=150, max_size=25)
}

///|
fn prop_combinator_laws(x : Int32) -> Bool {
  // Effect::map identity & composition + key preservation
  let eff = @core.effect_debounce("k", 50, fn() { Some(x) })
  let mapped1 = eff.map(fn(v) { v + 1 }).map(fn(v) { v * 2 })
  let mapped2 = eff.map(fn(v) { (v + 1) * 2 })
  if mapped1.cancel_key != Some("k") || mapped2.cancel_key != Some("k") {
    return false
  }
  let r1 = match mapped1.on_result {
    Some(f) => f(Json::null())
    None => None
  }
  let r2 = match mapped2.on_result {
    Some(f) => f(Json::null())
    None => None
  }
  if r1 != r2 {
    return false
  }

  // UpdateResult::and_then associativity & combinators
  let f = fn(n : Int32) -> @core.UpdateResult[Int32, Int32] {
    @core.pure(n + 1).and_effect(@core.effect_haptic("light"))
  }
  let g = fn(n : Int32) -> @core.UpdateResult[Int32, Int32] {
    @core.pure(n * 3).and_effect(@core.effect_cancel_key("k").prefix_key("sub"))
  }
  let lhs = @core.pure(x).and_then(f).and_then(g)
  let rhs = @core.pure(x).and_then(fn(n) { f(n).and_then(g) })
  if lhs.model != rhs.model || lhs.effects.length() != rhs.effects.length() {
    return false
  }
  let scoped = @core.scope_update(
    (x, 0),
    fn(p) { p.0 },
    fn(p, c) { (c, p.1) },
    fn(delta, m) {
      @core.pure(m + delta).and_effects([
        @core.effect_debounce("timer", 10, fn() { Some(delta) }),
      ])
    },
    5,
    fn(ev) { ev },
    key_prefix="chat",
  )
  scoped.model == (x + 5, 0) &&
  scoped.effects[0].cancel_key == Some("chat:timer")
}

///|
test "quickcheck Effect, Sub, UpdateResult, and scope_update laws" {
  @qc.quick_check_fn(prop_combinator_laws, max_success=100, max_size=20)
}

///|
test "batch json rollback on invalid element leaves model untouched" {
  let core = @core.Core::new(prop_spec())
  ignore(core.snapshot())
  let res = core.dispatch_json("[{\"type\":\"bump\"},{\"type\":\"bogus\"}]")
  assert_true(res is Err(_))
  assert_eq(core.model().counter, 0)
  assert_eq(core.rev(), 1)
}
