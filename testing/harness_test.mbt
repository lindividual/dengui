///|
priv struct HarnessModel {
  loaded : String
  rows : Array[String]
  ticks : Int32
  active : Bool
}

///|
priv enum HarnessEvent {
  Hydrated(String?)
  DbLoaded(Array[String])
  LoadDb
  ScheduleTimer
  CancelTimer(Int32)
  TimerFired
  SubPing(String)
  ToggleSub(Bool)
}

///|
fn harness_spec() -> @core.AppSpec[HarnessModel, HarnessEvent] {
  @core.AppSpec::new(
    init=fn() {
      @core.with_effect(
        { loaded: "", rows: [], ticks: 0, active: false, },
        @core.effect_storage_get("k", fn(res) {
          match res {
            Object(obj) =>
              match obj.get("value") {
                Some(String(s)) => Some(Hydrated(Some(s)))
                _ => Some(Hydrated(None))
              }
            _ => Some(Hydrated(None))
          }
        }),
      )
    },
    update=fn(ev, m) {
      match ev {
        Hydrated(v) =>
          @core.with_effect(
            { ..m, loaded: v.unwrap_or("none"), },
            @core.effect_storage_set(
              "saved",
              v.unwrap_or("none"),
              on_result=Some(fn(_) { None }),
            ),
          )
        LoadDb =>
          @core.with_effect(
            m,
            @core.effect_db_query("SELECT name FROM t", fn(res) {
              let out : Array[String] = []
              if res is Object(obj) {
                if obj.get("rows") is Some(Array(arr)) {
                  for row in arr {
                    if row is Object(r) {
                      if r.get("name") is Some(String(s)) {
                        out.push(s)
                      }
                    }
                  }
                }
              }
              Some(DbLoaded(out))
            }),
          )
        DbLoaded(rows) => @core.pure({ ..m, rows, })
        ScheduleTimer =>
          @core.with_effect(
            m,
            @core.effect_timer_after(500, fn(_) { Some(TimerFired) }),
          )
        CancelTimer(id) => @core.with_effect(m, @core.effect_cancel(id))
        TimerFired => @core.pure({ ..m, ticks: m.ticks + 1, })
        SubPing(s) => {
          let next = m.rows.copy()
          next.push(s)
          @core.pure({ ..m, rows: next, })
        }
        ToggleSub(on) => @core.pure({ ..m, active: on, })
      }
    },
    view_model=fn(m, env) {
      Json::object({
        "loaded": Json::string(m.loaded),
        "rows": Json::array(m.rows.map(Json::string)),
        "ticks": Json::number(m.ticks.to_double()),
        "compact": Json::boolean(env.is_compact()),
      })
    },
    decode_event=fn(json) {
      guard json is Object(obj) else { return Err("bad") }
      match obj.get("type") {
        Some(String("load_db")) => Ok(LoadDb)
        _ => Err("unknown")
      }
    },
    subscriptions=fn(m, _env) {
      if !m.active {
        return []
      }
      [
        @core.sub("feed", "ws", Json::null(), fn(payload) {
          match payload {
            Object(obj) =>
              match obj.get("msg") {
                Some(String(s)) => Some(SubPing(s))
                _ => None
              }
            _ => None
          }
        }),
      ]
    },
    view_slices=fn(m, _env) {
      {
        "loaded": Json::string(m.loaded),
        "rows": Json::array(m.rows.map(Json::string)),
      }
    },
  )
}

///|
test "testing harness drives storage, db, timers, cancellation, subs, and slices" {
  let app = @testing.TestApp::start(harness_spec())
  app.assert_emitted("storage.get")
  app.assert_pending_count(1)

  app.resolve_storage_get(Some("abc"))
  app.assert_vm_eq("loaded", Json::string("abc"))
  app.assert_changed_slices(["loaded"])
  app.resolve_storage_set()
  app.assert_settled()

  app.dispatch_json("{\"type\":\"load_db\"}")
  app.resolve_db_query([Json::object({ "name": Json::string("Alice") })])
  app.assert_vm_contains("rows", "Alice")
  app.assert_changed_slices(["rows"])
  app.assert_settled()

  app.dispatch(ScheduleTimer)
  app.advance_ms(499)
  assert_eq(app.model().ticks, 0)
  app.advance_ms(1)
  assert_eq(app.model().ticks, 1)
  assert_eq(app.now_ms(), 500)
  app.assert_settled()

  let app2 = @testing.TestApp::start(harness_spec())
  app2.resolve_storage_get(None)
  app2.resolve_storage_set()
  app2.dispatch(ScheduleTimer)
  let tid = app2.last_step().effects[0].id
  app2.dispatch(CancelTimer(tid))
  app2.advance_ms(2000)
  assert_eq(app2.model().ticks, 0)
  app2.assert_settled()

  app.assert_no_sub("feed")
  app.dispatch(ToggleSub(true))
  app.assert_active_sub("feed")
  app.emit_sub("feed", Json::object({ "msg": Json::string("live") }))
  app.assert_vm_contains("rows", "live")
  app.set_env_json("{\"viewport_width\":390}")
  app.assert_vm_eq("compact", Json::boolean(true))
  assert_eq(app.last_step().rev > 0, true)
  assert_true(app.view_model() is Object(_))
  assert_true(app.core().is_settled())
}

///|
fn did_fail(f : () -> Unit raise) -> Bool {
  try {
    f()
    false
  } catch {
    _ => true
  }
}

///|
test "testing harness set_env and assertion failure paths" {
  let app = @testing.TestApp::start(harness_spec())
  assert_true(did_fail(() => app.assert_settled()))
  assert_true(did_fail(() => app.assert_pending_count(2)))
  assert_true(did_fail(() => app.resolve_effect("db.query", Json::null())))
  assert_true(did_fail(() => app.emit_sub("feed", Json::null())))
  assert_true(did_fail(() => app.dispatch_json("{\"type\":\"nope\"}")))
  assert_true(did_fail(() => app.assert_active_sub("feed")))
  assert_true(did_fail(() => app.assert_changed_slices(["nope"])))
  assert_true(did_fail(() => app.assert_emitted("db.query")))
  assert_true(did_fail(() => app.assert_vm_eq("missing", Json::null())))
  assert_true(did_fail(() => app.assert_vm_contains("missing", "x")))

  app.resolve_storage_get(Some("alpha"))
  app.assert_vm_contains("loaded", "alp")
  assert_true(did_fail(() => app.assert_vm_eq("loaded", Json::string("beta"))))
  assert_true(did_fail(() => app.assert_vm_contains("loaded", "zzz")))
  assert_true(did_fail(() => app.assert_vm_contains("rows", "zzz")))

  app.resolve_storage_set(ok=false, error="disk full")
  app.dispatch(ToggleSub(true))
  assert_true(did_fail(() => app.assert_no_sub("feed")))
  app.set_env({
    ..@core.Environment::default(),
    os: "macos",
    host: "swiftui",
    viewport_width: 1200.0,
    viewport_height: 800.0,
    scale: 2.0,
    color_scheme: "light",
    lifecycle: "active",
    locale: "en-US",
  })
  app.assert_vm_eq("compact", Json::boolean(false))
}

///|
test "testing harness db_batch, db_migrate, and dispatch_batch helpers" {
  let spec : @core.AppSpec[Int32, Int32] = @core.AppSpec::new(
    init=fn() {
      let migrate_eff = @core.effect_db_migrate(
        [@core.db_migration(1, [@core.db_stmt("CREATE TABLE t (x INT)")])],
        on_result=Some(fn(r) {
          match r {
            Object(o) =>
              match o.get("to_version") {
                Some(Number(n, ..)) => Some(n.to_int())
                _ => None
              }
            _ => None
          }
        }),
      )
      let batch_eff = @core.effect_db_batch(
        [@core.db_stmt("INSERT INTO t VALUES (1)")],
        on_result=Some(fn(r) {
          match r {
            Object(o) =>
              if o.get("ok") is Some(True) {
                Some(10)
              } else {
                Some(-1)
              }
            _ => None
          }
        }),
      )
      @core.with_effect(0, migrate_eff.then_effect(fn(_) { Some(batch_eff) }))
    },
    update=fn(ev, m) { @core.pure(m + ev) },
    view_model=fn(m, _env) { Json::number(m.to_double()) },
    decode_event=fn(_) { Err("unused") },
  )
  let app = @testing.TestApp::start(spec)
  app.resolve_db_migrate(from_version=0, to_version=2, applied=2)
  assert_eq(app.model(), 2)
  app.resolve_db_batch(ok=true, applied=1)
  assert_eq(app.model(), 12)
  app.dispatch_batch([3, 5])
  assert_eq(app.model(), 20)
  app.assert_settled()
}

///|
test "testing harness flags concurrent db.migrate+query violations and verifies timeouts and replay" {
  let bad_spec : @core.AppSpec[Int32, Int32] = @core.AppSpec::new(
    init=fn() {
      @core.with_effects(0, [
        @core.effect_db_migrate([
          @core.db_migration(1, [@core.db_stmt("CREATE TABLE t (x INT)")]),
        ]),
        @core.effect_db_query("SELECT * FROM t", fn(_) { None }),
      ])
    },
    update=fn(_ev, m) { @core.pure(m) },
    view_model=fn(m, _env) { Json::number(m.to_double()) },
    decode_event=fn(_) { Err("unused") },
  )
  let bad_app = @testing.TestApp::start(bad_spec)
  assert_eq(bad_app.violations().length(), 1)
  assert_true(did_fail(() => bad_app.assert_no_violations()))
  assert_true(did_fail(() => bad_app.assert_settled()))

  let good_spec : @core.AppSpec[String, String] = @core.AppSpec::new(
    init=fn() { @core.pure("idle") },
    update=fn(ev, m) {
      match ev {
        "fetch" =>
          @core.with_effect(
            "busy",
            @core.effect_http("GET", "https://example.test", fn(_) {
              Some("ok")
            }).with_timeout(3000, fn() { Some("timeout") }),
          )
        "timeout" => @core.pure("timed_out")
        "ok" => @core.pure("done")
        _ => @core.pure(m)
      }
    },
    view_model=fn(m, _env) { Json::string(m) },
    decode_event=fn(json) {
      match json {
        Object(o) =>
          match o.get("type") {
            Some(String(s)) => Ok(s)
            _ => Err("missing type")
          }
        _ => Err("bad")
      }
    },
  )
  let good_app = @testing.TestApp::start(good_spec)
  good_app.start_trace()
  good_app.dispatch_json("{\"type\":\"fetch\"}")
  good_app.assert_timeout_settles(3000)
  assert_eq(good_app.model(), "timed_out")
  good_app.assert_replay_verified()
}

///|
test "TestApp capability resolution and http stream helpers" {
  let spec : @core.AppSpec[Array[String], String] = @core.AppSpec::new(
    init=fn() { @core.pure([]) },
    update=fn(ev, log) {
      match ev {
        "sec" =>
          @core.with_effect(
            log,
            @core.effect_secure_storage_get("k", res => {
              match res {
                Ok(Some(v)) => Some("got:" + v)
                Ok(None) => Some("got:none")
                Err(e) => Some("err:" + e.code.as_wire())
              }
            }),
          )
        "perm" =>
          @core.with_effect(
            log,
            @core.effect_permission_request("camera", res => {
              match res {
                Ok(Granted) => Some("perm:granted")
                Ok(Denied) => Some("perm:denied")
                Ok(Restricted) => Some("perm:restricted")
                Ok(Undetermined) => Some("perm:undetermined")
                Err(e) => Some("err:" + e.code.as_wire())
              }
            }),
          )
        "bio" =>
          @core.with_effect(
            log,
            @core.effect_biometrics_authenticate("unlock", res => {
              match res {
                Ok(true) => Some("bio:ok")
                Ok(false) => Some("bio:no")
                Err(e) => Some("err:" + e.code.as_wire())
              }
            }),
          )
        "fail" =>
          @core.with_effect(
            log,
            @core.effect_open_url("https://example.com", res => {
              match res {
                Ok(_) => Some("open:ok")
                Err(e) => Some("err:" + e.code.as_wire())
              }
            }),
          )
        msg => {
          let next = log.copy()
          next.push(msg)
          @core.pure(next)
        }
      }
    },
    subscriptions=fn(_, _) {
      [
        @core.sub_http_stream_typed("sse", "https://example.com/sse", res => {
          match res {
            Ok(Message(event~, data~, id~)) => {
              let id_str = id.unwrap_or("")
              Some("sse:\{event}:\{data}:\{id_str}")
            }
            Ok(Done) => Some("sse:done")
            Err(e) => Some("sse:err:" + e.code.as_wire())
          }
        }),
      ]
    },
    view_model=fn(m, _) { Json::array(m.map(Json::string)) },
    decode_event=fn(_) { Err("unused") },
  )
  let app = @testing.TestApp::start(spec)
  app.dispatch("sec")
  app.resolve_secure_storage_get(Some("tok"))
  app.dispatch("sec")
  app.resolve_secure_storage_get(None)
  app.dispatch("perm")
  app.resolve_permission(Granted)
  app.dispatch("bio")
  app.resolve_biometrics(true)
  app.dispatch("fail")
  app.resolve_capability_error("url.open", Unavailable, message="offline")
  app.emit_http_stream_event("sse", "hi", event="delta", id="7")
  app.emit_http_stream_done("sse")
  app.emit_http_stream_error("sse", Timeout)
  app.assert_settled()
  assert_eq(app.model(), [
    "got:tok", "got:none", "perm:granted", "bio:ok", "err:unavailable", "sse:delta:hi:7",
    "sse:done", "sse:err:timeout",
  ])
}
