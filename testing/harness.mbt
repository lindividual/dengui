///|
struct TestApp[Model, Event] {
  core : @core.Core[Model, Event]
  mut last_step : @core.StepResult
  clock : VirtualClock
  storage : (MemoryStorage, StorageQueue)?
  emitted : Array[@core.EffectRequest]
  violations : Array[String]
}

///|
fn[Model, Event] TestApp::record_step(
  self : TestApp[Model, Event],
  step : @core.StepResult,
  resolved? : Int32,
) -> Unit {
  self.clock.record(step, resolved?)
  if self.storage is Some((_, queue)) {
    queue.record(step, resolved?)
  }
  self.observe(step)
}

///|
fn[Model, Event] TestApp::observe(
  self : TestApp[Model, Event],
  step : @core.StepResult,
) -> Unit {
  self.last_step = step
  for issue in db_conflicts(self.core, step) {
    self.violations.push(
      "concurrent db.migrate with \{issue.kind} at rev=\{issue.core_rev} (requests \{issue.migration_id}, \{issue.operation_id}). Chain with Effect::then_effect or effect_sequence",
    )
  }
  for eff in step.effects {
    self.emitted.push(eff)
  }
}

///|
pub fn[Model, Event] TestApp::start(
  spec : @core.AppSpec[Model, Event],
  intervals~ : Bool = false,
  storage? : MemoryStorage,
) -> TestApp[Model, Event] {
  TestApp::from_core(@core.Core::new(spec), intervals~, storage?)
}

///|
pub fn[Model, Event] TestApp::from_core(
  core : @core.Core[Model, Event],
  intervals~ : Bool = false,
  storage? : MemoryStorage,
) -> TestApp[Model, Event] {
  let step = core.snapshot()
  let app : TestApp[Model, Event] = {
    core,
    last_step: step,
    clock: VirtualClock::new(intervals~),
    storage: storage.map(records => (records, StorageQueue::new())),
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
  self.record_step(self.core.resolve(id, result.stringify()), resolved=id)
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
pub fn[Model, Event] TestApp::resolve_capability_ok(
  self : TestApp[Model, Event],
  kind : String,
  value : Json,
) -> Unit raise {
  self.resolve_effect(
    kind,
    Json::object({ "ok": Json::boolean(true), "value": value }),
  )
}

///|
pub fn[Model, Event] TestApp::resolve_capability_error(
  self : TestApp[Model, Event],
  kind : String,
  code : @core.CapabilityErrorCode,
  message~ : String = "capability error",
  retryable~ : Bool = false,
) -> Unit raise {
  self.resolve_effect(
    kind,
    Json::object({
      "ok": Json::boolean(false),
      "error": Json::object({
        "code": Json::string(code.as_wire()),
        "message": Json::string(message),
        "retryable": Json::boolean(retryable),
      }),
    }),
  )
}

///|
pub fn[Model, Event] TestApp::resolve_secure_storage_get(
  self : TestApp[Model, Event],
  value : String?,
) -> Unit raise {
  let payload = match value {
    Some(v) => Json::object({ "found": true, "value": Json::string(v) })
    None => Json::object({ "found": false, "value": Json::null() })
  }
  self.resolve_capability_ok("secure_storage.get", payload)
}

///|
pub fn[Model, Event] TestApp::resolve_permission(
  self : TestApp[Model, Event],
  status : @core.PermissionStatus,
  kind~ : String = "permission.request",
) -> Unit raise {
  let wire = match status {
    Granted => "granted"
    Denied => "denied"
    Restricted => "restricted"
    Undetermined => "undetermined"
  }
  self.resolve_capability_ok(
    kind,
    Json::object({ "status": Json::string(wire) }),
  )
}

///|
pub fn[Model, Event] TestApp::resolve_biometrics(
  self : TestApp[Model, Event],
  authenticated : Bool,
) -> Unit raise {
  self.resolve_capability_ok(
    "biometrics.authenticate",
    Json::object({ "authenticated": Json::boolean(authenticated) }),
  )
}

///|
pub fn[Model, Event] TestApp::emit_http_stream_event(
  self : TestApp[Model, Event],
  key : String,
  data : String,
  event~ : String = "message",
  id? : String,
) -> Unit raise {
  let body : Map[String, Json] = {
    "event": Json::string(event),
    "data": Json::string(data),
  }
  if id is Some(ev_id) {
    body["id"] = Json::string(ev_id)
  }
  self.emit_sub(
    key,
    Json::object({ "ok": Json::boolean(true), "value": Json::object(body) }),
  )
}

///|
pub fn[Model, Event] TestApp::emit_http_stream_done(
  self : TestApp[Model, Event],
  key : String,
) -> Unit raise {
  self.emit_sub(
    key,
    Json::object({
      "ok": Json::boolean(true),
      "value": Json::object({ "done": Json::boolean(true) }),
    }),
  )
}

///|
pub fn[Model, Event] TestApp::emit_http_stream_error(
  self : TestApp[Model, Event],
  key : String,
  code : @core.CapabilityErrorCode,
  message~ : String = "stream error",
  retryable~ : Bool = true,
) -> Unit raise {
  self.emit_sub(
    key,
    Json::object({
      "ok": Json::boolean(false),
      "error": Json::object({
        "code": Json::string(code.as_wire()),
        "message": Json::string(message),
        "retryable": Json::boolean(retryable),
      }),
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
  if self.try_advance_ms(delta_ms.max(0)) is Err(message) {
    self.violations.push(message)
  }
}

///|
pub fn[Model, Event] TestApp::try_advance_ms(
  self : TestApp[Model, Event],
  delta_ms : Int32,
  max_steps~ : Int32 = 10000,
) -> Result[Int32, String] {
  self.clock.advance(self.core, delta_ms, max_steps~, on_step=step => {
    if self.storage is Some((_, queue)) {
      queue.record(step)
    }
    self.observe(step)
    Ok(())
  })
}

///|
pub fn[Model, Event] TestApp::flush_storage(
  self : TestApp[Model, Event],
  max_steps~ : Int32 = 10000,
) -> Result[Int32, String] {
  guard self.storage is Some((records, queue)) else {
    return Err("start the test with storage=MemoryStorage::new()")
  }
  queue.flush(self.core, records, max_steps~, on_step=step => {
    self.clock.record(step)
    self.observe(step)
    Ok(())
  })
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
/// linked timeout timers settled with zero safety violations.
pub fn[Model, Event] TestApp::assert_timeout_settles(
  self : TestApp[Model, Event],
  ms : Int32,
) -> Unit raise {
  self.advance_ms(ms)
  self.assert_settled()
}

///|
pub fn[Model, Event] TestApp::start_trace(self : TestApp[Model, Event]) -> Unit {
  ignore(self.core.debug_command("{\"cmd\":\"trace_start\"}"))
}

///|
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
  self.clock.now_ms().min(2147483647L).to_int()
}

///|
pub fn[Model, Event] TestApp::elapsed_ms(self : TestApp[Model, Event]) -> Int64 {
  self.clock.now_ms()
}

///|
pub fn[Model, Event] TestApp::next_ms(self : TestApp[Model, Event]) -> Int64? {
  self.clock.next_ms()
}

///|
pub fn[Model, Event] TestApp::core(
  self : TestApp[Model, Event],
) -> @core.Core[Model, Event] {
  self.core
}
