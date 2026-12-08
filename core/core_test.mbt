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

  // Resolve startup effect
  let res1 = core.resolve(boot_id, "\"hello\"")
  assert_true(res1.changed)
  assert_eq(core.model().last_loaded, "hello")
  assert_eq(core.pending_effects().length(), 0)
  assert_true(core.is_settled())

  // Stale ID is a safe no-op
  let stale = core.resolve(boot_id, "\"ignored\"")
  assert_false(stale.changed)
  assert_eq(stale.effects.length(), 0)

  // Load emits one tracked get + one fire-and-forget set
  let load_step = core.dispatch(Load)
  assert_eq(load_step.effects.length(), 2)
  assert_true(load_step.effects[0].expects_result)
  assert_false(load_step.effects[1].expects_result)
  assert_eq(load_step.pending_effects, 1)

  // ChainA -> resolve -> ChainB + fire-and-forget clipboard write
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
test "environment parsing supports flat and nested dialects" {
  let flat = @core.parse_environment(
    "{\"viewport_width\":390,\"viewport_height\":844,\"scale\":3,\"safe_area_top\":47,\"safe_area_bottom\":34,\"color_scheme\":\"dark\",\"horizontal_size_class\":\"compact\",\"os\":\"ios\",\"host\":\"swiftui\"}",
  )
  assert_eq(flat.safe_width(), 390.0)
  assert_eq(flat.safe_height(), 763.0)
  assert_true(flat.is_compact())
  assert_eq(flat.color_scheme, "dark")

  let nested = @core.parse_environment(
    "{\"screen\":{\"width\":1200,\"height\":800,\"scale\":2},\"safe_area\":{\"top\":24,\"bottom\":0,\"left\":0,\"right\":0},\"keyboard\":{\"visible\":true,\"bottom_inset\":280},\"scene_phase\":\"active\"}",
  )
  assert_eq(nested.viewport_width, 1200.0)
  assert_eq(nested.safe_area_top, 24.0)
  assert_true(nested.keyboard_visible)
  assert_eq(nested.keyboard_bottom_inset, 280.0)
  assert_eq(nested.lifecycle, "active")
  assert_false(nested.is_compact())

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

  // Same environment again -> unchanged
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
