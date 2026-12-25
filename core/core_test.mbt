///|
priv struct CounterModel {
  count : Int32
  last_loaded : String
  note : String
}

///|
priv enum CounterEvent {
  Inc
  NoOp
  Load
  Loaded(String)
  ChainA
  ChainB(String)
}

///|
fn counter_spec() -> @core.AppSpec[CounterModel, CounterEvent] {
  @core.AppSpec::new(
    init=fn() {
      @core.with_effect(
        { count: 0, last_loaded: "", note: "", },
        @core.effect_storage_get("counter.init", fn(res) {
          match res {
            String(s) => Some(Loaded(s))
            _ => None
          }
        }),
      )
    },
    update=fn(ev, m) {
      match ev {
        Inc => @core.pure({ ..m, count: m.count + 1, })
        NoOp => @core.pure(m)
        Load =>
          @core.with_effects(m, [
            @core.effect_storage_get("counter.key", fn(res) {
              match res {
                String(s) => Some(Loaded(s))
                _ => None
              }
            }),
            @core.effect_storage_set("counter.saved", m.count.to_string()),
          ])
        Loaded(v) => @core.pure({ ..m, last_loaded: v, })
        ChainA =>
          @core.with_effect(
            m,
            @core.effect_timer_after(10, fn(_) { Some(ChainB("done")) }),
          )
        ChainB(msg) =>
          @core.with_effect(
            { ..m, note: msg, },
            @core.effect_clipboard_write(msg),
          )
      }
    },
    view_model=fn(m, env) {
      Json::object({
        "count": Json::number(m.count.to_double()),
        "last_loaded": Json::string(m.last_loaded),
        "note": Json::string(m.note),
        "compact": Json::boolean(env.is_compact()),
      })
    },
    decode_event=fn(json) {
      guard json is Object(obj) else { return Err("expected object") }
      match obj.get("type") {
        Some(String("inc")) => Ok(Inc)
        Some(String("noop")) => Ok(NoOp)
        Some(String("load")) => Ok(Load)
        Some(String("chain")) => Ok(ChainA)
        Some(String(other)) => Err("unknown event: " + other)
        _ => Err("missing type")
      }
    },
  )
}

///|
test "snapshot emits startup effects once and stays idempotent" {
  let core = @core.Core::new(counter_spec())
  assert_eq(core.rev(), 0)
  let s1 = core.snapshot()
  assert_eq(s1.rev, 1)
  assert_true(s1.changed)
  assert_eq(s1.effects.length(), 1)
  assert_eq(s1.effects[0].id, 1)
  assert_eq(s1.effects[0].kind, "storage.get")
  assert_true(s1.effects[0].expects_result)
  assert_eq(s1.pending_effects, 1)
  assert_false(core.is_settled())

  let s2 = core.snapshot()
  assert_eq(s2.rev, 1)
  assert_false(s2.changed)
  assert_eq(s2.effects.length(), 0)
  assert_eq(s2.pending_effects, 1)
}

///|
test "unchanged view_model does not bump rev" {
  let core = @core.Core::new(counter_spec())
  ignore(core.snapshot())
  let r1 = core.dispatch(NoOp)
  assert_eq(r1.rev, 1)
  assert_false(r1.changed)

  let r2 = core.dispatch(Inc)
  assert_eq(r2.rev, 2)
  assert_true(r2.changed)
  assert_eq(core.model().count, 1)
}

///|
test "correlated effect resolution, stale ids, and chained effects" {
  let core = @core.Core::new(counter_spec())
  let boot = core.snapshot()
  let boot_id = boot.effects[0].id

  let res1 = core.resolve(boot_id, "\"hello\"")
  assert_true(res1.changed)
  assert_eq(core.model().last_loaded, "hello")
  assert_eq(core.pending_effects().length(), 0)
  assert_true(core.is_settled())

  let stale = core.resolve(boot_id, "\"ignored\"")
  assert_false(stale.changed)
  assert_eq(stale.effects.length(), 0)

  let load_step = core.dispatch(Load)
  assert_eq(load_step.effects.length(), 2)
  assert_true(load_step.effects[0].expects_result)
  assert_false(load_step.effects[1].expects_result)
  assert_eq(load_step.pending_effects, 1)

  let chain_step = core.dispatch(ChainA)
  let timer_id = chain_step.effects[0].id
  let resolved_chain = core.resolve(timer_id, "{}")
  assert_true(resolved_chain.changed)
  assert_eq(core.model().note, "done")
  assert_eq(resolved_chain.effects.length(), 1)
  assert_eq(resolved_chain.effects[0].kind, "clipboard.write")
  assert_false(resolved_chain.effects[0].expects_result)
}

///|
test "environment parsing uses canonical flat JSON" {
  let flat = @core.parse_environment(
    "{\"viewport_width\":390,\"viewport_height\":844,\"scale\":3,\"font_scale\":1.25,\"now_ms\":1733800000123,\"safe_area_top\":47,\"safe_area_bottom\":34,\"keyboard_visible\":true,\"keyboard_bottom_inset\":280,\"lifecycle\":\"active\",\"color_scheme\":\"dark\",\"horizontal_size_class\":\"compact\",\"os\":\"ios\",\"host\":\"swiftui\"}",
  )
  assert_eq(flat.safe_width(), 390.0)
  assert_eq(flat.safe_height(), 763.0)
  assert_true(flat.is_compact())
  assert_true(flat.keyboard_visible)
  assert_eq(flat.keyboard_bottom_inset, 280.0)
  assert_eq(flat.lifecycle, "active")
  assert_eq(flat.color_scheme, "dark")
  assert_eq(flat.font_scale, 1.25)
  assert_eq(flat.now_ms, 1733800000123L)

  let bad = @core.parse_environment("not json")
  assert_eq(bad, @core.Environment::default())
}

///|
test "set_env updates view_model only when relevant" {
  let core = @core.Core::new(counter_spec())
  ignore(core.snapshot())
  let step1 = core.set_env_json("{\"viewport_width\":400}")
  assert_true(step1.changed)
  assert_eq(step1.rev, 2)

  let step2 = core.set_env_json("{\"viewport_width\":400}")
  assert_false(step2.changed)
  assert_eq(step2.rev, 2)
}

///|
test "effect helpers build expected kinds and payloads" {
  let http_eff : @core.Effect[CounterEvent] = @core.effect_http(
    "POST",
    "https://example.com",
    headers={ "X-Test": "1" },
    body=Some("{}"),
    fn(_) { None },
  )
  assert_eq(http_eff.kind, "http.request")
  let rem_eff : @core.Effect[CounterEvent] = @core.effect_storage_remove("k")
  assert_eq(rem_eff.kind, "storage.remove")
  let custom_eff : @core.Effect[CounterEvent] = @core.effect(
    "custom.ping",
    Json::null(),
  )
  assert_eq(custom_eff.kind, "custom.ping")

  let batch_eff : @core.Effect[CounterEvent] = @core.effect_db_batch([
    @core.db_stmt("INSERT INTO t VALUES (?)", params=[Json::number(1.0)]),
    @core.db_stmt("INSERT INTO t VALUES (?)", params=[Json::number(2.0)]),
  ])
  assert_eq(batch_eff.kind, "db.batch")

  let mig_eff : @core.Effect[CounterEvent] = @core.effect_db_migrate([
    @core.db_migration(2, [@core.db_stmt("ALTER TABLE t ADD c INT")]),
    @core.db_migration(1, [@core.db_stmt("CREATE TABLE t (a INT)")]),
  ])
  assert_eq(mig_eff.kind, "db.migrate")
  guard mig_eff.payload is Object(mobj) &&
    mobj.get("migrations") is Some(Array(marr)) else {
    fail("expected sorted migrations array")
  }
  assert_eq(marr.length(), 2)
  guard marr[0] is Object(m0) && m0.get("version") is Some(Number(1.0, ..)) else {
    fail("expected version 1 first after sorting")
  }

  let stat_eff : @core.Effect[CounterEvent] = @core.effect_file_stat(
    "/tmp/a.bin",
    fn(_) { None },
  )
  assert_eq(stat_eff.kind, "file.stat")
  let del_eff : @core.Effect[CounterEvent] = @core.effect_file_delete(
    "/tmp/a.bin",
  )
  assert_eq(del_eff.kind, "file.delete")
  let copy_eff : @core.Effect[CounterEvent] = @core.effect_file_copy(
    "/tmp/a.bin", "/tmp/b.bin",
  )
  assert_eq(copy_eff.kind, "file.copy")
  let up_eff : @core.Effect[CounterEvent] = @core.effect_http_upload(
    "https://example.com/upload",
    "/tmp/a.bin",
    headers={ "Authorization": "Bearer t" },
    fn(_) { None },
  )
  assert_eq(up_eff.kind, "http.upload")
  let dl_eff : @core.Effect[CounterEvent] = @core.effect_http_download(
    "https://example.com/file.bin",
    "/tmp/out.bin",
    headers={ "Authorization": "Bearer t" },
    fn(_) { None },
  )
  assert_eq(dl_eff.kind, "http.download")
}

///|
fn prop_core_invariants(ops : @qcm.NonEmptyArray[Int32]) -> Bool {
  let core = @core.Core::new(counter_spec())
  let mut last_rev = core.snapshot().rev
  let seen_ids : Map[Int32, Bool] = Map([])
  seen_ids[1] = true
  let live_ids : Array[Int32] = [1]
  for raw in ops.0 {
    let code = raw & 3
    let step = if code == 0 {
      core.dispatch(Inc)
    } else if code == 1 {
      core.dispatch(Load)
    } else if code == 2 {
      core.dispatch(NoOp)
    } else if live_ids.length() > 0 {
      let id = live_ids.remove(0)
      core.resolve(id, "\"v\"")
    } else {
      core.resolve(99999, "\"stale\"")
    }
    if step.rev < last_rev {
      return false
    }
    last_rev = step.rev
    for eff in step.effects {
      if seen_ids.contains(eff.id) {
        return false
      }
      seen_ids[eff.id] = true
      if eff.expects_result {
        live_ids.push(eff.id)
      }
    }
    if step.pending_effects != live_ids.length() {
      return false
    }
  }
  true
}

///|
test "quickcheck core rev monotonicity and pending effect invariants" {
  @qc.quick_check_fn(prop_core_invariants, max_success=100, max_size=25)
}

///|
#derive(Eq, Debug)
priv enum SeqTimeoutEvent {
  StartTimeout(String)
  ReqDone(String)
  ReqTimeout
  CancelReq
  RunSeq(Bool)
  SeqStepDone(String)
  Wrapped(Int32)
}

///|
test "Effect::with_timeout auto-cancels timer on resolve, auto-cancels parent on timeout, and links cancel keys" {
  let spec : @core.AppSpec[String, SeqTimeoutEvent] = @core.AppSpec::new(
    init=fn() { @core.pure("idle") },
    update=fn(ev, m) {
      match ev {
        StartTimeout(key) =>
          @core.with_effect(
            "waiting",
            @core.effect_http("GET", "https://example.test", fn(_) {
              Some(ReqDone("ok"))
            })
            .with_key(key)
            .with_timeout(5000, fn() { Some(ReqTimeout) }),
          )
        ReqDone(v) => @core.pure("done:" + v)
        ReqTimeout => @core.pure("timed_out")
        CancelReq =>
          @core.with_effect("cancelled", @core.effect_cancel_key("req"))
        _ => @core.pure(m)
      }
    },
    view_model=fn(m, _env) { Json::string(m) },
    decode_event=fn(_) { Err("unused") },
  )

  let c1 = @core.Core::new(spec)
  ignore(c1.snapshot())
  let s1 = c1.dispatch(StartTimeout("req"))
  assert_eq(s1.effects.length(), 2)
  assert_eq(s1.effects[0].kind, "http.request")
  assert_eq(s1.effects[1].kind, "timer.after")
  let req_id = s1.effects[0].id
  let timer_id = s1.effects[1].id
  let r1 = c1.resolve(req_id, "{\"ok\":true}")
  assert_eq(r1.cancelled_effects, [timer_id])
  assert_true(c1.is_settled())
  assert_eq(c1.model(), "done:ok")

  let c2 = @core.Core::new(spec)
  ignore(c2.snapshot())
  let s2 = c2.dispatch(StartTimeout("req"))
  let r2 = c2.resolve(s2.effects[1].id, "{\"ok\":true}")
  assert_eq(r2.cancelled_effects, [s2.effects[0].id])
  assert_true(c2.is_settled())
  assert_eq(c2.model(), "timed_out")

  let c3 = @core.Core::new(spec)
  ignore(c3.snapshot())
  let s3a = c3.dispatch(StartTimeout("req"))
  let s3b = c3.dispatch(StartTimeout("req"))
  assert_eq(s3b.cancelled_effects, [s3a.effects[0].id, s3a.effects[1].id])
  assert_eq(c3.pending_effects().length(), 2)

  let s3c = c3.dispatch(CancelReq)
  assert_eq(s3c.cancelled_effects, [s3b.effects[0].id, s3b.effects[1].id])
  assert_true(c3.is_settled())
}

///|
test "Effect::then_effect, effect_sequence, map, and prefix_key enforce strict sequential ordering" {
  let spec : @core.AppSpec[Array[String], SeqTimeoutEvent] = @core.AppSpec::new(
    init=fn() { @core.pure([]) },
    update=fn(ev, log) {
      match ev {
        RunSeq(stop_on_error) => {
          let e1 = @core.effect_db_migrate(
            [@core.db_migration(1, [@core.db_stmt("CREATE TABLE t (x INT)")])],
            on_result=Some(fn(_) { Some(SeqStepDone("migrated")) }),
          )
          let e2 = @core.effect_db_query("SELECT * FROM t", fn(_) {
            Some(SeqStepDone("queried"))
          })
          let e3 = @core.effect_storage_set(
            "done",
            "1",
            on_result=Some(fn(_) { Some(SeqStepDone("saved")) }),
          )
          match @core.effect_sequence([e1, e2, e3], stop_on_error~) {
            Some(seq_eff) => @core.with_effect(log, seq_eff)
            None => @core.pure(log)
          }
        }
        SeqStepDone(s) => {
          let next = log.copy()
          next.push(s)
          @core.pure(next)
        }
        CancelReq => @core.with_effect(log, @core.effect_cancel_key("seq_key"))
        _ => @core.pure(log)
      }
    },
    view_model=fn(m, _env) { Json::array(m.map(Json::string)) },
    decode_event=fn(_) { Err("unused") },
  )

  let c1 = @core.Core::new(spec)
  ignore(c1.snapshot())
  let s1 = c1.dispatch(RunSeq(true))
  assert_eq(s1.effects.length(), 1)
  assert_eq(s1.effects[0].kind, "db.migrate")
  let s2 = c1.resolve(s1.effects[0].id, "{\"ok\":true}")
  assert_eq(s2.effects.length(), 1)
  assert_eq(s2.effects[0].kind, "db.query")
  let s3 = c1.resolve(s2.effects[0].id, "{\"ok\":true,\"rows\":[]}")
  assert_eq(s3.effects.length(), 1)
  assert_eq(s3.effects[0].kind, "storage.set")
  ignore(c1.resolve(s3.effects[0].id, "{\"ok\":true}"))
  assert_true(c1.is_settled())
  assert_eq(c1.model(), ["migrated", "queried", "saved"])

  let c2 = @core.Core::new(spec)
  ignore(c2.snapshot())
  let b1 = c2.dispatch(RunSeq(true))
  let b2 = c2.resolve(b1.effects[0].id, "{\"ok\":false,\"error\":\"boom\"}")
  assert_eq(b2.effects.length(), 0)
  assert_true(c2.is_settled())

  let c3 = @core.Core::new(spec)
  ignore(c3.snapshot())
  let f1 = c3.dispatch(RunSeq(false))
  let f2 = c3.resolve(f1.effects[0].id, "{\"ok\":false}")
  assert_eq(f2.effects.length(), 1)
  assert_eq(f2.effects[0].kind, "db.query")

  assert_true(
    (@core.effect_sequence([]) : @core.Effect[SeqTimeoutEvent]?) is None,
  )
  let base : @core.Effect[Int32] = @core.effect_storage_get("k", fn(_) {
      Some(1)
    })
    .with_key("k")
    .with_timeout(100, fn() { Some(2) })
    .then_effect(fn(_) {
      Some(@core.effect_storage_set("k2", "v").with_key("child"))
    })
  let mapped : @core.Effect[SeqTimeoutEvent] = base
    .prefix_key("mod")
    .map(fn(x) { Wrapped(x) })
  assert_eq(mapped.cancel_key, Some("mod:k"))
  assert_true(mapped.timeout is Some(_))
  assert_true(mapped.next_effect is Some(_))
  let mapped_ev = match mapped.on_result {
    Some(f) => f(Json::null())
    None => None
  }
  assert_eq(mapped_ev, Some(Wrapped(1)))
  let timeout_ev = match mapped.timeout {
    Some((_, f)) => f()
    None => None
  }
  assert_eq(timeout_ev, Some(Wrapped(2)))
  let follow_key = match mapped.next_effect {
    Some(f) =>
      match f(Json::null()) {
        Some(follow) => follow.cancel_key
        None => None
      }
    None => None
  }
  assert_eq(follow_key, Some("mod:child"))
}

///|
test "compact policy uses safe dimensions and ignores invalid host metrics" {
  let env = @core.parse_environment(
    (
      #|{"viewport_width":660,"viewport_height":380,"safe_area_leading":45,"safe_area_trailing":16,"safe_area_top":-1,"font_scale":-1,"scale":0,"keyboard_bottom_inset":-10}
    ),
  )
  assert_eq(env.safe_width(), 599.0)
  assert_eq(env.safe_height(), 380.0)
  assert_true(env.is_compact())
  assert_eq(env.scale, 1.0)
  assert_eq(env.font_scale, 1.0)
  assert_eq(env.keyboard_bottom_inset, 0.0)
  let wider = { ..env, viewport_width: 661.0, }
  assert_false(wider.is_compact())
  let compact = { ..wider, horizontal_size_class: "compact", }
  assert_true(compact.is_compact())
  assert_false(@core.Environment::default().is_compact())
}

///|
test "environment capabilities normalize, query, and omit empty wire field" {
  let empty = @core.Environment::default()
  assert_false(empty.supports("biometrics.authenticate"))
  assert_false(empty.to_json_value() is { "capabilities": _, .. })

  let env = empty.with_capabilities([
    "url.open", " ", "clipboard.read", "url.open", "biometrics.authenticate",
  ])
  assert_eq(env.capabilities, [
    "biometrics.authenticate", "clipboard.read", "url.open",
  ])
  assert_true(env.supports("clipboard.read"))
  assert_true(env.supports(" url.open "))
  assert_false(env.supports("iap.purchase"))
  assert_false(env.supports(""))

  let encoded = env.to_json_value()
  assert_true(
    encoded
    is {
      "capabilities": ["biometrics.authenticate", "clipboard.read", "url.open"],
      ..
    },
  )
  let reparsed = @core.parse_environment(encoded.stringify())
  assert_eq(reparsed.capabilities, env.capabilities)
}
