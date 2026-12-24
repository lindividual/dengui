///|
fn persist_value(
  config~ : @core.Storage[Int32, Int32] = @core.local_state("counter"),
) -> @core.Core[@core.Stored[Int32, Int32], @core.StoredEvent[Int32]] {
  let spec : @core.AppSpec[Int32, Int32] = @core.AppSpec::new(
    init=() => @core.pure(0),
    update=(value, _) => @core.pure(value),
    view_model=(model, _) => Json(model),
    decode_event=raw => {
      match raw {
        Number(n, ..) => Ok(n.to_int())
        _ => Err("expected a number")
      }
    },
  )
  @core.Core::new(
    spec.with_storage(config, storage_action=value => {
      match value {
        -1 => Some(Retry)
        -2 => Some(ReplaceInvalid)
        _ => None
      }
    }),
  )
}

///|
fn record_reply(raw : String) -> Json {
  { "ok": true, "found": true, "value": Json(raw) }
}

///|
fn saved_value(step : @core.StepResult) -> Json raise {
  assert_eq(step.effects.length(), 1)
  let request = step.effects[0]
  assert_eq(request.kind, "storage.set")
  assert_true(request.expects_result)
  guard request.payload is { "key": "counter", "value": String(v), .. } else {
    fail("bad write")
  }
  @json.parse(v)
}

///|
test "storage loads one record and coalesces in-flight edits until acknowledged" {
  let app = persist_value()
  let started = app.snapshot()
  assert_eq(app.model().status, Restoring)
  assert_eq(started.effects.length(), 1)
  let get = started.effects[0]
  assert_eq(get.kind, "storage.get")
  assert_eq(get.payload, Json::object({ "key": "counter" }))
  assert_true(app.snapshot().effects.is_empty())
  assert_true(app.dispatch_json("{\"DidWrite\":true}") is Err(_))
  assert_true(
    app.resolve_checked(get.id, kind="storage.set", { "ok": true }) is Err(_),
  )
  let loaded = app
    .resolve_checked(
      get.id,
      kind=get.kind,
      record_reply("{\"version\":1,\"data\":3}"),
    )
    .unwrap()
  assert_eq(loaded.view_model, Json(3))
  assert_eq(app.model().status, Ready)
  assert_eq(app.model().model, 3)
  assert_true(app.is_settled())
  assert_true(app.dispatch_json("3").unwrap().effects.is_empty())
  assert_true(
    app.resolve_checked(get.id, kind=get.kind, { "ok": false }) is Err(_),
  )
  let first = app.dispatch_json("4").unwrap()
  assert_eq(saved_value(first), Json::object({ "version": 1, "data": 4 }))
  assert_eq(app.model().status, Saving)
  let edits = app.dispatch_batch(
    Array::makei(1000, i => @core.StoredEvent::send(i)),
  )
  assert_eq(edits.pending_effects, 1)
  assert_true(edits.effects.is_empty())
  let last = app
    .resolve_checked(first.effects[0].id, kind="storage.set", { "ok": true })
    .unwrap()
  assert_eq(saved_value(last), Json::object({ "version": 1, "data": 999 }))
  let id = last.effects[0].id
  ignore(app.dispatch(@core.StoredEvent::send(5)))
  ignore(app.dispatch(@core.StoredEvent::send(999)))
  let done = app
    .resolve_checked(id, kind="storage.set", { "ok": true })
    .unwrap()
  assert_true(done.effects.is_empty())
  assert_eq(app.model().status, Ready)
  assert_eq(app.model().model, 999)
  assert_true(app.is_settled())
}

///|
test "local edits including a reset to the initial value survive a slow restore" {
  let app = persist_value()
  let read = app.dispatch_json("3").unwrap().effects[0]
  assert_true(app.dispatch_json("0").unwrap().effects.is_empty())
  let next = app
    .resolve_checked(
      read.id,
      kind=read.kind,
      record_reply("{\"version\":1,\"data\":9}"),
    )
    .unwrap()
  assert_eq(app.model().model, 0)
  assert_eq(saved_value(next), Json::object({ "version": 1, "data": 0 }))
  let merged = persist_value(
    config=@core.local_state("counter", merge=(initial, saved, current) => {
      saved + current - initial
    }),
  )
  let get = merged.dispatch_json("5").unwrap().effects[0]
  let write = merged
    .resolve_checked(
      get.id,
      kind=get.kind,
      record_reply("{\"version\":1,\"data\":10}"),
    )
    .unwrap()
  assert_eq(merged.model().model, 15)
  assert_eq(saved_value(write), Json::object({ "version": 1, "data": 15 }))
}

///|
test "missing data does not trigger a default write, malformed replies never erase data" {
  for
    reply in [
      Json::object({ "ok": true, "found": false }),
      Json::object({ "ok": true, "found": false, "value": Json::null() }),
    ] {
    let app = persist_value()
    let read = app.snapshot().effects[0]
    let result = app.resolve_checked(read.id, kind=read.kind, reply).unwrap()
    assert_true(result.effects.is_empty())
    assert_eq(app.model().status, Ready)
    assert_true(app.is_settled())
  }
  for
    reply in [
      Json::object({ "ok": false, "error": "unavailable" }),
      Json::object({ "ok": true }),
      Json::object({ "ok": true, "found": true, "value": 4 }),
      Json::object({ "ok": true, "found": false, "value": "old" }),
    ] {
    let app = persist_value()
    let read = app.dispatch_json("2").unwrap().effects[0]
    let problem = app.resolve_checked(read.id, kind=read.kind, reply).unwrap()
    assert_true(problem.effects.is_empty())
    assert_eq(app.model().status, ReadFailed)
    assert_true(app.dispatch_json("-2").unwrap().effects.is_empty())
    assert_true(app.dispatch_json("7").unwrap().effects.is_empty())
    let retry = app.dispatch_json("-1").unwrap().effects[0]
    assert_eq(retry.kind, "storage.get")
    let write = app
      .resolve_checked(retry.id, kind=retry.kind, { "ok": true, "found": false })
      .unwrap()
    assert_eq(saved_value(write), Json::object({ "version": 1, "data": 7 }))
    let failed = app
      .resolve_checked(write.effects[0].id, kind="storage.set", { "ok": false })
      .unwrap()
    assert_eq(app.model().status, WriteFailed)
    assert_true(failed.effects.is_empty())
    assert_true(app.dispatch_json("8").unwrap().effects.is_empty())
    let save = app.dispatch_json("-1").unwrap()
    assert_eq(saved_value(save), Json::object({ "version": 1, "data": 8 }))
    ignore(
      app
      .resolve_checked(save.effects[0].id, kind="storage.set", { "ok": true })
      .unwrap(),
    )
    assert_eq(app.model().status, Ready)
    assert_true(app.is_settled())
  }
}

///|
test "older records migrate only when understood and newer versions stay protected" {
  let config = @core.local_state("counter", version=2, migrate=(version, data) => {
    if version == 1 && data is { "n": Number(n, ..), .. } {
      Ok(n.to_int())
    } else {
      Err("unsupported")
    }
  })
  let app = persist_value(config~)
  let read = app.snapshot().effects[0]
  let updated = app
    .resolve_checked(
      read.id,
      kind=read.kind,
      record_reply("{\"version\":1,\"data\":{\"n\":17}}"),
    )
    .unwrap()
  assert_eq(saved_value(updated), Json::object({ "version": 2, "data": 17 }))
  assert_eq(app.model().model, 17)
  for version in [1, 3] {
    let app = persist_value(config~)
    let get = app.snapshot().effects[0]
    let value = Json::object({ "version": Json(version), "data": 0 }).stringify()
    let step = app
      .resolve_checked(get.id, kind=get.kind, record_reply(value))
      .unwrap()
    assert_true(step.effects.is_empty())
    assert_eq(app.model().status, UnsupportedVersion(version))
    assert_true(app.dispatch_json("5").unwrap().effects.is_empty())
    assert_true(app.dispatch_json("-2").unwrap().effects.is_empty())
    assert_eq(app.dispatch_json("-1").unwrap().effects[0].kind, "storage.get")
  }
}

///|
test "invalid data can be explicitly replaced and bad configuration never writes" {
  for
    raw in [
      "}", "null", "{\"version\":0,\"data\":3}", "{\"version\":1.5,\"data\":1}",
      "{\"version\":2147483648,\"data\":3}", "{\"version\":1}", "{\"version\":1,\"data\":\"nan\"}",
    ] {
    let app = persist_value()
    let read = app.snapshot().effects[0]
    let bad = app
      .resolve_checked(read.id, kind=read.kind, record_reply(raw))
      .unwrap()
    assert_true(bad.effects.is_empty())
    assert_eq(app.model().status, InvalidRecord)
    assert_true(app.dispatch_json("9").unwrap().effects.is_empty())
    assert_eq(
      saved_value(app.dispatch_json("-2").unwrap()),
      Json::object({ "version": 1, "data": 9 }),
    )
  }
  for
    config in [@core.local_state("  "), @core.local_state("counter", version=0)] {
    let app = persist_value(config~)
    assert_true(app.snapshot().effects.is_empty())
    assert_eq(app.model().status, InvalidConfiguration)
    assert_true(app.dispatch_json("10").unwrap().effects.is_empty())
    assert_eq(app.model().model, 10)
  }
}

///|
test "storage lifts initial and chained effects, subscriptions and projections" {
  let spec : @core.AppSpec[Int32, Int32] = @core.AppSpec::new(
    init=() => @core.with_effect(0, @core.effect_timer_after(1, _ => Some(1))),
    update=(n, current) => {
      if n == 1 {
        @core.with_effect(
          current + n,
          @core.effect_timer_after(2, _ => Some(2)).then_effect(_ => {
            Some(@core.effect_timer_after(3, _ => Some(3)))
          }),
        )
      } else {
        @core.pure(current + n)
      }
    },
    view_model=(n, _) => Json::object({ "value": Json(n) }),
    view_slices=(n, _) => { "value": Json(n) },
    subscriptions=(_, _) => {
      [@core.sub_interval("heartbeat", 1000, _ => Some(4))]
    },
    decode_event=_ => Err("unused"),
  )
  let app = @core.Core::new(spec.with_storage(@core.local_state("counter")))
  let first = app.snapshot()
  let tick = app.active_subscriptions()[0]
  let get = first.effects[0]
  assert_eq(get.kind, "storage.get")
  assert_eq(first.effects[1].kind, "timer.after")
  let step = app
    .resolve_checked(first.effects[1].id, kind="timer.after", { "ok": true })
    .unwrap()
  assert_eq(step.slices["value"], Json(1))
  assert_eq(step.effects[0].kind, "timer.after")
  let chain = app
    .resolve_checked(step.effects[0].id, kind="timer.after", { "ok": true })
    .unwrap()
  assert_eq(app.model().model, 3)
  let saved = app
    .resolve_checked(get.id, kind=get.kind, { "ok": true, "found": false })
    .unwrap()
  assert_eq(saved_value(saved), Json::object({ "version": 1, "data": 3 }))
  ignore(
    app
    .resolve_checked(chain.effects[0].id, kind="timer.after", { "ok": true })
    .unwrap(),
  )
  ignore(app.resolve_checked(tick.id, kind=tick.kind, {}).unwrap())
  assert_eq(app.model().model, 10)
  let complete = app
    .resolve_checked(saved.effects[0].id, kind="storage.set", { "ok": true })
    .unwrap()
  assert_eq(saved_value(complete), Json::object({ "version": 1, "data": 10 }))
  assert_eq(app.active_subscriptions()[0].id, tick.id)
}

///|
fn prop_stored_edits(ops : @qcm.NonEmptyArray[Int32]) -> Bool {
  let app = persist_value()
  ignore(app.snapshot())
  let mut expected = 0
  let mut saved = 0
  for i in 0..<(ops.0.length() + 2) {
    let pending = app.pending_effects()
    if i < ops.0.length() && ((ops.0[i] & 3) != 0 || pending.is_empty()) {
      expected = ops.0[i] & 255
      ignore(app.dispatch(@core.StoredEvent::send(expected)))
    } else if !pending.is_empty() {
      let next = pending[0]
      let reply : Json = if next.kind == "storage.get" {
        { "ok": true, "found": false }
      } else {
        guard next.kind == "storage.set" &&
          next.payload is { "value": String(raw), .. } else {
          return false
        }
        let decoded = @json.parse(raw) catch { _ => return false }
        guard decoded is { "version": 1, "data": Number(n, ..), .. } else {
          return false
        }
        saved = n.to_int()
        { "ok": true }
      }
      ignore(app.resolve_checked(next.id, kind=next.kind, reply).unwrap())
    }
    if app.pending_effects().length() > 1 || app.model().model != expected {
      return false
    }
  }
  saved == expected && app.is_settled() && app.model().status == Ready
}

///|
test "arbitrary interleavings persist the last edit with one request in flight" {
  @qc.quick_check_fn(prop_stored_edits, max_success=150, max_size=50)
}
