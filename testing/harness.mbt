///|
/// Headless virtual-clock test harness for pure MoonBit `AppSpec` cores.
/// Compiles on both native and JS targets without host shells.
pub struct TestApp[Model, Event] {
  priv core : @core.Core[Model, Event]
  priv mut last_step : @core.StepResult
  priv mut now_ms : Int32
  priv mut timers : Array[(Int32, Int32)]
  priv emitted : Array[@core.EffectRequest]
  priv violations : Array[String]
}

///|
fn[Model, Event] TestApp::record_step(
  self : TestApp[Model, Event],
  step : @core.StepResult,
) -> Unit {
  self.last_step = step
  if step.cancelled_effects.length() > 0 {
    let remaining : Array[(Int32, Int32)] = []
    for pair in self.timers {
      let (tid, _) = pair
      let mut is_cancelled = false
      for cid in step.cancelled_effects {
        if cid == tid {
          is_cancelled = true
          break
        }
      }
      if !is_cancelled {
        remaining.push(pair)
      }
    }
    self.timers = remaining
  }
  let mut has_db_migrate = false
  for eff in step.effects {
    if eff.kind == "db.migrate" {
      has_db_migrate = true
    }
  }
  for eff in step.effects {
    if has_db_migrate &&
      (eff.kind == "db.query" || eff.kind == "db.exec" || eff.kind == "db.batch") {
      self.violations.push(
        "concurrent db.migrate with \{eff.kind} at rev=\{step.rev}; chain sequentially with Effect::then_effect or effect_sequence",
      )
    }
    self.emitted.push(eff)
    if eff.kind == "timer.after" && eff.expects_result {
      let delay = match eff.payload {
        Object(obj) =>
          match obj.get("ms") {
            Some(Number(n, ..)) => if n < 0.0 { 0 } else { n.to_int() }
            _ => 0
          }
        _ => 0
      }
      self.timers.push((eff.id, self.now_ms + delay))
    }
  }
}

///|
pub fn[Model, Event] TestApp::start(
  spec : @core.AppSpec[Model, Event],
) -> TestApp[Model, Event] {
  let core = @core.Core::new(spec)
  let step = core.snapshot()
  let app : TestApp[Model, Event] = {
    core,
    last_step: step,
    now_ms: 0,
    timers: [],
    emitted: [],
    violations: [],
  }
  app.record_step(step)
  app
}

///|
pub fn[Model, Event] TestApp::dispatch(
  self : TestApp[Model, Event],
  ev : Event,
) -> Unit {
  self.record_step(self.core.dispatch(ev))
}

///|
pub fn[Model, Event] TestApp::dispatch_batch(
  self : TestApp[Model, Event],
  events : Array[Event],
) -> Unit {
  self.record_step(self.core.dispatch_batch(events))
}

///|
pub fn[Model, Event] TestApp::dispatch_json(
  self : TestApp[Model, Event],
  json : String,
) -> Unit raise {
  match self.core.dispatch_json(json) {
    Ok(step) => self.record_step(step)
    Err(msg) => fail("dispatch_json failed: " + msg)
  }
}

///|
pub fn[Model, Event] TestApp::set_env(
  self : TestApp[Model, Event],
  env : @core.Environment,
) -> Unit {
  self.record_step(self.core.set_env(env))
}

///|
pub fn[Model, Event] TestApp::set_env_json(
  self : TestApp[Model, Event],
  json : String,
) -> Unit {
  self.record_step(self.core.set_env_json(json))
}

///|
pub fn[Model, Event] TestApp::resolve(
  self : TestApp[Model, Event],
  id : Int32,
  result : Json,
) -> Unit {
  self.record_step(self.core.resolve(id, result.stringify()))
}

///|
pub fn[Model, Event] TestApp::resolve_effect(
  self : TestApp[Model, Event],
  kind : String,
  result : Json,
) -> Unit raise {
  for eff in self.core.pending_effects() {
    if eff.kind == kind {
      self.resolve(eff.id, result)
      return
    }
  }
  fail("no pending effect of kind: " + kind)
}

///|
pub fn[Model, Event] TestApp::resolve_storage_get(
  self : TestApp[Model, Event],
  value : String?,
) -> Unit raise {
  let payload = match value {
    Some(v) =>
      Json::object({
        "ok": Json::boolean(true),
        "found": Json::boolean(true),
        "value": Json::string(v),
      })
    None =>
      Json::object({
        "ok": Json::boolean(true),
        "found": Json::boolean(false),
        "value": Json::null(),
      })
  }
  self.resolve_effect("storage.get", payload)
}

///|
pub fn[Model, Event] TestApp::resolve_storage_set(
  self : TestApp[Model, Event],
  ok~ : Bool = true,
  error~ : String = "",
) -> Unit raise {
  let payload = if ok {
    Json::object({ "ok": Json::boolean(true) })
  } else {
    Json::object({ "ok": Json::boolean(false), "error": Json::string(error) })
  }
  self.resolve_effect("storage.set", payload)
}

///|
pub fn[Model, Event] TestApp::resolve_db_query(
  self : TestApp[Model, Event],
  rows : Array[Json],
) -> Unit raise {
  self.resolve_effect(
    "db.query",
    Json::object({ "ok": Json::boolean(true), "rows": Json::array(rows) }),
  )
}

///|
pub fn[Model, Event] TestApp::resolve_db_batch(
  self : TestApp[Model, Event],
  ok~ : Bool = true,
  applied~ : Int32 = 0,
  error~ : String = "",
) -> Unit raise {
  let payload = if ok {
    Json::object({
      "ok": Json::boolean(true),
      "applied": Json::number(applied.to_double()),
    })
  } else {
    Json::object({ "ok": Json::boolean(false), "error": Json::string(error) })
  }
  self.resolve_effect("db.batch", payload)
}

///|
pub fn[Model, Event] TestApp::resolve_db_migrate(
  self : TestApp[Model, Event],
  from_version~ : Int32 = 0,
  to_version~ : Int32 = 1,
  applied~ : Int32 = 1,
) -> Unit raise {
  self.resolve_effect(
    "db.migrate",
    Json::object({
      "ok": Json::boolean(true),
      "from_version": Json::number(from_version.to_double()),
      "to_version": Json::number(to_version.to_double()),
      "applied": Json::number(applied.to_double()),
    }),
  )
}

///|
pub fn[Model, Event] TestApp::emit_sub(
  self : TestApp[Model, Event],
  key : String,
  payload : Json,
) -> Unit raise {
  for sub in self.core.active_subscriptions() {
    if sub.key == key {
      self.resolve(sub.id, payload)
      return
    }
  }
  fail("no active subscription with key: " + key)
}

///|
pub fn[Model, Event] TestApp::advance_ms(
  self : TestApp[Model, Event],
  delta_ms : Int32,
) -> Unit {
  let step_delta = if delta_ms < 0 { 0 } else { delta_ms }
  let target = self.now_ms + step_delta
  for ;; {
    let mut best_idx = -1
    let mut best_id = 0
    let mut best_due = 0
    for i, pair in self.timers {
      let (id, due) = pair
      if due <= target &&
        (best_idx == -1 || due < best_due || (due == best_due && id < best_id)) {
        best_idx = i
        best_id = id
        best_due = due
      }
    }
    if best_idx == -1 {
      break
    }
    ignore(self.timers.remove(best_idx))
    if best_due > self.now_ms {
      self.now_ms = best_due
    }
    self.resolve(best_id, Json::object({ "ok": Json::boolean(true) }))
  }
  self.now_ms = target
}

///|
pub fn[Model, Event] TestApp::violations(
  self : TestApp[Model, Event],
) -> Array[String] {
  self.violations.copy()
}

///|
pub fn[Model, Event] TestApp::assert_no_violations(
  self : TestApp[Model, Event],
) -> Unit raise {
  if self.violations.length() > 0 {
    let joined = self.violations.join("; ")
    fail("effect safety violations detected: \{joined}")
  }
}

///|
pub fn[Model, Event] TestApp::assert_settled(
  self : TestApp[Model, Event],
) -> Unit raise {
  self.assert_no_violations()
  if !self.core.is_settled() {
    fail(
      "expected app to be settled, but \{self.core.pending_effects().length()} effects remain pending",
    )
  }
}

///|
/// Advance the virtual clock by `ms` and assert that all pending effects and
/// linked timeout timers settled with zero safety violations.
pub fn[Model, Event] TestApp::assert_timeout_settles(
  self : TestApp[Model, Event],
  ms : Int32,
) -> Unit raise {
  self.advance_ms(ms)
  self.assert_settled()
}

///|
/// Start deterministic trace recording on the underlying `Core`.
pub fn[Model, Event] TestApp::start_trace(self : TestApp[Model, Event]) -> Unit {
  ignore(self.core.debug_command("{\"cmd\":\"trace_start\"}"))
}

///|
/// Stop tracing and verify that deterministic `trace_replay` succeeds with zero errors.
pub fn[Model, Event] TestApp::assert_replay_verified(
  self : TestApp[Model, Event],
) -> Unit raise {
  ignore(self.core.debug_command("{\"cmd\":\"trace_stop\"}"))
  let raw = self.core.debug_command("{\"cmd\":\"trace_replay\"}")
  let parsed = @json.parse(raw) catch {
    err => fail("trace_replay returned invalid JSON: \{err}")
  }
  guard parsed is Object(obj) else {
    fail("trace_replay did not return an object: " + raw)
  }
  if !(obj.get("verified") is Some(True)) {
    fail("trace_replay failed verification: " + raw)
  }
  match obj.get("errors") {
    Some(Array(errs)) if errs.length() == 0 => ()
    _ => fail("trace_replay reported errors: " + raw)
  }
}

///|
pub fn[Model, Event] TestApp::assert_pending_count(
  self : TestApp[Model, Event],
  expected : Int32,
) -> Unit raise {
  let actual = self.core.pending_effects().length()
  if actual != expected {
    fail("expected \{expected} pending effects, got \{actual}")
  }
}

///|
pub fn[Model, Event] TestApp::assert_active_sub(
  self : TestApp[Model, Event],
  key : String,
) -> Unit raise {
  for sub in self.core.active_subscriptions() {
    if sub.key == key {
      return
    }
  }
  fail("expected active subscription: " + key)
}

///|
pub fn[Model, Event] TestApp::assert_no_sub(
  self : TestApp[Model, Event],
  key : String,
) -> Unit raise {
  for sub in self.core.active_subscriptions() {
    if sub.key == key {
      fail("expected subscription to be inactive: " + key)
    }
  }
}

///|
pub fn[Model, Event] TestApp::assert_changed_slices(
  self : TestApp[Model, Event],
  expected : Array[String],
) -> Unit raise {
  let actual = self.last_step.changed_slices
  if actual != expected {
    let exp_s = expected.join(", ")
    let act_s = actual.join(", ")
    fail("changed_slices mismatch: expected [\{exp_s}], got [\{act_s}]")
  }
}

///|
pub fn[Model, Event] TestApp::assert_vm_eq(
  self : TestApp[Model, Event],
  path : String,
  expected : Json,
) -> Unit raise {
  match @core.json_path(self.core.view_model(), path) {
    Some(actual) =>
      if actual != expected {
        fail(
          "view_model[\{path}] mismatch: expected \{expected.stringify()}, got \{actual.stringify()}",
        )
      }
    None => fail("view_model path missing: " + path)
  }
}

///|
pub fn[Model, Event] TestApp::assert_vm_contains(
  self : TestApp[Model, Event],
  path : String,
  needle : String,
) -> Unit raise {
  match @core.json_path(self.core.view_model(), path) {
    Some(String(s)) =>
      if !s.contains(needle) {
        fail("view_model[\{path}] = \{s} does not contain \{needle}")
      }
    Some(other) =>
      if !other.stringify().contains(needle) {
        fail(
          "view_model[\{path}] = \{other.stringify()} does not contain \{needle}",
        )
      }
    None => fail("view_model path missing: " + path)
  }
}

///|
pub fn[Model, Event] TestApp::assert_emitted(
  self : TestApp[Model, Event],
  kind : String,
) -> Unit raise {
  for eff in self.emitted {
    if eff.kind == kind {
      return
    }
  }
  fail("expected effect to have been emitted: " + kind)
}

///|
pub fn[Model, Event] TestApp::model(self : TestApp[Model, Event]) -> Model {
  self.core.model()
}

///|
pub fn[Model, Event] TestApp::view_model(self : TestApp[Model, Event]) -> Json {
  self.core.view_model()
}

///|
pub fn[Model, Event] TestApp::last_step(
  self : TestApp[Model, Event],
) -> @core.StepResult {
  self.last_step
}

///|
pub fn[Model, Event] TestApp::now_ms(self : TestApp[Model, Event]) -> Int32 {
  self.now_ms
}

///|
pub fn[Model, Event] TestApp::core(
  self : TestApp[Model, Event],
) -> @core.Core[Model, Event] {
  self.core
}
