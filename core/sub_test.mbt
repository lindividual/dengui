///|
priv struct SubTestModel {
  connected : Bool
  channel : String
  ticks : Int32
  draft : String
  messages : Array[String]
}

///|
priv enum SubEvent {
  Tick
  Msg(String)
}

///|
priv enum RootEvent {
  SetConnected(Bool)
  SwitchChannel(String)
  EditDraft(String)
  Sub(SubEvent)
}

///|
fn sub_test_spec() -> @core.AppSpec[SubTestModel, RootEvent] {
  @core.AppSpec::new(
    init=fn() {
      @core.pure({
        connected: false,
        channel: "general",
        ticks: 0,
        draft: "",
        messages: [],
      })
    },
    update=fn(ev, m) {
      match ev {
        SetConnected(c) => @core.pure({ ..m, connected: c, })
        SwitchChannel(ch) => @core.pure({ ..m, channel: ch, })
        EditDraft(d) => @core.pure({ ..m, draft: d, })
        Sub(Tick) => @core.pure({ ..m, ticks: m.ticks + 1, })
        Sub(Msg(txt)) => {
          let next = m.messages.copy()
          next.push(txt)
          @core.pure({ ..m, messages: next, })
        }
      }
    },
    view_model=fn(m, _env) {
      Json::object({
        "connected": Json::boolean(m.connected),
        "channel": Json::string(m.channel),
        "ticks": Json::number(m.ticks.to_double()),
        "draft": Json::string(m.draft),
        "messages": Json::array(m.messages.map(Json::string)),
      })
    },
    decode_event=fn(json) {
      guard json is Object(obj) else { return Err("expected object") }
      match obj.get("type") {
        Some(String("connect")) => Ok(SetConnected(true))
        Some(String("disconnect")) => Ok(SetConnected(false))
        _ => Err("unknown")
      }
    },
    subscriptions=fn(m, env) {
      if !m.connected || env.lifecycle == "background" {
        return []
      }
      [
        @core.sub_websocket(
          "ws:main",
          "wss://example.com/" + m.channel,
          headers={ "X-Room": m.channel },
          fn(payload) {
            match payload {
              Object(obj) =>
                match obj.get("body") {
                  Some(String(s)) => Some(Msg(s))
                  _ => None
                }
              _ => None
            }
          },
        ).map(fn(se) { Sub(se) }),
        @core.sub_interval("heartbeat", 1000, fn(_) { Some(Sub(Tick)) }),
        @core.sub_network("net", fn(_) { None }),
      ]
    },
    view_slices=fn(m, _env) {
      {
        "session": Json::object({
          "connected": Json::boolean(m.connected),
          "channel": Json::string(m.channel),
        }),
        "messages": Json::array(m.messages.map(Json::string)),
        "composer": Json::string(m.draft),
      }
    },
  )
}

///|
test "subscriptions reconcile start, refresh, payload restart, stop, and stream events" {
  let core = @core.Core::new(sub_test_spec())
  let s0 = core.snapshot()
  assert_eq(s0.sub_ops.length(), 0)
  assert_eq(s0.active_subscriptions, 0)
  assert_eq(s0.changed_slices, ["composer", "messages", "session"])

  // Connecting starts ws + interval + network subscriptions, while staying settled
  let s1 = core.dispatch(SetConnected(true))
  assert_eq(s1.sub_ops.length(), 3)
  assert_eq(s1.active_subscriptions, 3)
  assert_true(core.is_settled())
  assert_eq(s1.changed_slices, ["session"])

  // Editing draft refreshes closures with zero sub_ops and only dirties composer slice
  let s2 = core.dispatch(EditDraft("hello"))
  assert_eq(s2.sub_ops.length(), 0)
  assert_eq(s2.changed_slices, ["composer"])
  assert_eq(s2.slices.length(), 1)
  assert_eq(s2.slices.get("composer"), Some(Json::string("hello")))
  assert_eq(s2.slices.get("messages"), None)

  // Deliver multiple stream events to ws subscription while keeping it active
  let subs = core.active_subscriptions()
  assert_eq(subs.length(), 3)
  let ws_id = subs[0].id
  let r1 = core.resolve(ws_id, "{\"body\":\"first\"}")
  assert_eq(r1.changed_slices, ["messages"])
  let r2 = core.resolve(ws_id, "{\"body\":\"second\"}")
  assert_eq(r2.changed_slices, ["messages"])
  assert_eq(core.model().messages, ["first", "second"])
  assert_eq(core.active_subscriptions().length(), 3)

  // Changing channel payload restarts only ws:main (Stop + Start)
  let s3 = core.dispatch(SwitchChannel("random"))
  assert_eq(s3.sub_ops.length(), 2)
  assert_true(s3.sub_ops[0] is Stop(_))
  assert_true(s3.sub_ops[1] is Start(_))

  // Stale message arriving for the stopped ws_id is dropped safely
  let stale = core.resolve(ws_id, "{\"body\":\"ghost\"}")
  assert_false(stale.changed)
  assert_eq(core.model().messages, ["first", "second"])

  // Backgrounding stops all subscriptions cleanly
  let bg = core.set_env_json("{\"lifecycle\":\"background\"}")
  assert_eq(bg.sub_ops.length(), 3)
  assert_eq(bg.active_subscriptions, 0)

  // Debug active_subscriptions command works
  let dbg = core.debug_command("{\"cmd\":\"active_subscriptions\"}")
  assert_true(dbg.contains("\"subscriptions\":[]"))
}

///|
test "effect and update result map and new madolumo effect constructors" {
  let inner : @core.UpdateResult[Int32, SubEvent] = @core.with_effect(
    1,
    @core.effect_db_query("SELECT 1", params=[Json::number(1.0)], fn(_) {
      Some(Tick)
    }),
  )
  let mapped = inner.map(fn(n) { n + 10 }, fn(ev) { Sub(ev) })
  assert_eq(mapped.model, 11)
  assert_eq(mapped.effects[0].kind, "db.query")
  guard mapped.effects[0].on_result is Some(cb) else {
    fail("expected callback")
  }
  assert_true(cb(Json::null()) is Some(Sub(Tick)))

  let ws_eff : @core.Effect[RootEvent] = @core.effect_ws_send(
    "ws:main",
    Json::object({ "body": Json::string("hi") }),
  )
  assert_eq(ws_eff.kind, "ws.send")
  let db_exec : @core.Effect[RootEvent] = @core.effect_db_exec("DELETE FROM t")
  assert_eq(db_exec.kind, "db.exec")
  let haptic : @core.Effect[RootEvent] = @core.effect_haptic("medium")
  assert_eq(haptic.kind, "haptic.impact")
}

///|
priv struct CancelModel {
  inflight_id : Int32?
  result : String
}

///|
priv enum CancelEvent {
  StartTimer
  Fired(String)
  Abort
}

///|
test "effect_cancel removes pending effect, reports cancelled_effects, and drops late resolve" {
  let spec : @core.AppSpec[CancelModel, CancelEvent] = @core.AppSpec::new(
    init=fn() { @core.pure({ inflight_id: None, result: "", }) },
    update=fn(ev, m) {
      match ev {
        StartTimer =>
          @core.with_effect(
            { ..m, inflight_id: Some(1), },
            @core.effect_timer_after(5000, fn(_) { Some(Fired("boom")) }),
          )
        Fired(s) => @core.pure({ inflight_id: None, result: s, })
        Abort =>
          match m.inflight_id {
            Some(id) =>
              @core.with_effect(
                { ..m, inflight_id: None, },
                @core.effect_cancel(id),
              )
            None => @core.pure(m)
          }
      }
    },
    view_model=fn(m, _env) {
      Json::object({ "result": Json::string(m.result) })
    },
    decode_event=fn(_) { Err("unused") },
  )
  let core = @core.Core::new(spec)
  ignore(core.snapshot())
  let s1 = core.dispatch(StartTimer)
  assert_eq(s1.effects.length(), 1)
  let timer_id = s1.effects[0].id
  assert_false(core.is_settled())

  let s2 = core.dispatch(Abort)
  assert_eq(s2.cancelled_effects, [timer_id])
  assert_eq(s2.effects.length(), 0)
  assert_true(core.is_settled())
  assert_eq(core.pending_effects().length(), 0)

  // Late resolve of the cancelled effect is safely ignored
  let late = core.resolve(timer_id, "{}")
  assert_false(late.changed)
  assert_eq(core.model().result, "")
}
