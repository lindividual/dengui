///|
/// Pure application runtime: owns `Model`, `Environment`, revision tracking,
/// correlated outbound effects, and deterministic trace recording.
pub(all) struct StepResult {
  rev : Int32
  changed : Bool
  view_model : Json
  effects : Array[EffectRequest]
  pending_effects : Int32
}

///|
pub fn StepResult::to_json_value(self : StepResult) -> Json {
  Json::object({
    "version": Json::number(2.0),
    "rev": Json::number(self.rev.to_double()),
    "changed": Json::boolean(self.changed),
    "view_model": self.view_model,
    "effects": Json::array(self.effects.map(fn(e) { e.to_json_value() })),
    "pending_effects": Json::number(self.pending_effects.to_double()),
  })
}

///|
pub fn StepResult::to_json_string(self : StepResult) -> String {
  self.to_json_value().stringify()
}

///|
/// Declarative specification of a MoonBit-core application.
pub(all) struct AppSpec[Model, Event] {
  init : () -> UpdateResult[Model, Event]
  update : (Event, Model) -> UpdateResult[Model, Event]
  view_model : (Model, Environment) -> Json
  decode_event : (Json) -> Result[Event, String]
}

///|
priv struct PendingEffect[Event] {
  id : Int32
  kind : String
  payload : Json
  on_result : (Json) -> Event?
}

///|
priv enum TraceKind {
  TraceDispatch(Json)
  TraceResolve(Int32, Json)
  TraceSetEnv(Json)
}

///|
priv struct TraceEntry {
  seq : Int32
  kind : TraceKind
  rev_after : Int32
}

///|
fn TraceEntry::to_json_value(self : TraceEntry) -> Json {
  let obj : Map[String, Json] = {
    "seq": Json::number(self.seq.to_double()),
    "rev_after": Json::number(self.rev_after.to_double()),
  }
  match self.kind {
    TraceDispatch(event_json) => {
      obj["op"] = Json::string("dispatch")
      obj["event"] = event_json
    }
    TraceResolve(id, result_json) => {
      obj["op"] = Json::string("resolve")
      obj["id"] = Json::number(id.to_double())
      obj["result"] = result_json
    }
    TraceSetEnv(env_json) => {
      obj["op"] = Json::string("set_env")
      obj["env"] = env_json
    }
  }
  Json::object(obj)
}

///|
pub struct Core[Model, Event] {
  priv spec : AppSpec[Model, Event]
  priv mut model : Model
  priv mut env : Environment
  priv mut rev : Int32
  priv mut started : Bool
  priv mut last_vm : Json
  priv mut last_vm_str : String
  priv mut next_effect_id : Int32
  priv pending : Map[Int32, PendingEffect[Event]]
  priv mut startup_effects : Array[Effect[Event]]
  priv mut dispatch_count : Int32
  priv mut resolve_count : Int32
  priv mut effects_emitted : Int32
  priv mut tracing : Bool
  priv trace : Array[TraceEntry]
  priv mut trace_seq : Int32
  priv mut last_diff_vm : Json?
}

///|
pub fn[Model, Event] Core::new(
  spec : AppSpec[Model, Event],
) -> Core[Model, Event] {
  let initial = (spec.init)()
  let env = Environment::default()
  let vm = (spec.view_model)(initial.model, env)
  let vm_str = vm.stringify()
  {
    spec,
    model: initial.model,
    env,
    rev: 0,
    started: false,
    last_vm: vm,
    last_vm_str: vm_str,
    next_effect_id: 1,
    pending: Map([]),
    startup_effects: initial.effects,
    dispatch_count: 0,
    resolve_count: 0,
    effects_emitted: 0,
    tracing: false,
    trace: [],
    trace_seq: 0,
    last_diff_vm: None,
  }
}

///|
fn[Model, Event] Core::materialize_effects(
  self : Core[Model, Event],
  effects : Array[Effect[Event]],
) -> Array[EffectRequest] {
  let requests : Array[EffectRequest] = []
  for eff in effects {
    let id = self.next_effect_id
    self.next_effect_id = self.next_effect_id + 1
    self.effects_emitted = self.effects_emitted + 1
    let expects_result = match eff.on_result {
      Some(mapper) => {
        self.pending[id] = {
          id,
          kind: eff.kind,
          payload: eff.payload,
          on_result: mapper,
        }
        true
      }
      None => false
    }
    requests.push({ id, kind: eff.kind, payload: eff.payload, expects_result, })
  }
  requests
}

///|
fn[Model, Event] Core::recompute_vm(self : Core[Model, Event]) -> Bool {
  let vm = (self.spec.view_model)(self.model, self.env)
  let vm_str = vm.stringify()
  let changed = vm_str != self.last_vm_str
  if changed {
    self.last_vm = vm
    self.last_vm_str = vm_str
    self.rev = self.rev + 1
  }
  changed
}

///|
fn[Model, Event] Core::current_step(
  self : Core[Model, Event],
  changed : Bool,
  effects : Array[EffectRequest],
) -> StepResult {
  {
    rev: self.rev,
    changed,
    view_model: self.last_vm,
    effects,
    pending_effects: self.pending.length(),
  }
}

///|
fn[Model, Event] Core::record_trace(
  self : Core[Model, Event],
  kind : TraceKind,
) -> Unit {
  if !self.tracing {
    return
  }
  self.trace_seq = self.trace_seq + 1
  self.trace.push({ seq: self.trace_seq, kind, rev_after: self.rev, })
}

///|
/// Return the initial snapshot and emit `init()` effects on the first call.
/// Subsequent calls are idempotent and return `changed: false, effects: []`.
pub fn[Model, Event] Core::snapshot(self : Core[Model, Event]) -> StepResult {
  if !self.started {
    self.started = true
    let vm = (self.spec.view_model)(self.model, self.env)
    self.last_vm = vm
    self.last_vm_str = vm.stringify()
    if self.rev == 0 {
      self.rev = 1
    }
    let queued = self.startup_effects
    self.startup_effects = []
    let requests = self.materialize_effects(queued)
    return self.current_step(true, requests)
  }
  self.current_step(false, [])
}

///|
/// Ensure startup has happened before mutating state so `rev` and `startup_effects`
/// remain ordered if a caller skips `snapshot()`.
fn[Model, Event] Core::ensure_started(
  self : Core[Model, Event],
) -> Array[EffectRequest] {
  if self.started {
    return []
  }
  self.started = true
  if self.rev == 0 {
    self.rev = 1
  }
  let queued = self.startup_effects
  self.startup_effects = []
  self.materialize_effects(queued)
}

///|
/// Apply a typed application event and return the resulting ViewModel step.
pub fn[Model, Event] Core::dispatch(
  self : Core[Model, Event],
  event : Event,
) -> StepResult {
  let pre_effects = self.ensure_started()
  self.dispatch_count = self.dispatch_count + 1
  let res = (self.spec.update)(event, self.model)
  self.model = res.model
  let changed = self.recompute_vm()
  let effects = self.materialize_effects(res.effects)
  if pre_effects.length() > 0 {
    for eff in effects {
      pre_effects.push(eff)
    }
    self.current_step(changed || true, pre_effects)
  } else {
    self.current_step(changed, effects)
  }
}

///|
/// Decode and dispatch a JSON-encoded event, recording it if tracing is active.
pub fn[Model, Event] Core::dispatch_json(
  self : Core[Model, Event],
  event_json : String,
) -> Result[StepResult, String] {
  let parsed = @json.parse(event_json) catch {
    err => return Err("invalid event JSON: \{err}")
  }
  self.dispatch_json_value(parsed)
}

///|
fn[Model, Event] Core::dispatch_json_value(
  self : Core[Model, Event],
  parsed : Json,
) -> Result[StepResult, String] {
  match (self.spec.decode_event)(parsed) {
    Ok(ev) => {
      let step = self.dispatch(ev)
      self.record_trace(TraceDispatch(parsed))
      Ok(step)
    }
    Err(msg) => Err(msg)
  }
}

///|
fn parse_result_payload(result_json : String) -> Json {
  let trimmed = result_json.trim().to_owned()
  if trimmed == "" {
    return Json::null()
  }
  @json.parse(trimmed) catch {
    _ => Json::string(result_json)
  }
}

///|
/// Resolve a pending correlated effect by `effect_id` with its JSON result.
/// Stale or unknown effect IDs are safe no-ops (`changed: false`, `effects: []`).
pub fn[Model, Event] Core::resolve(
  self : Core[Model, Event],
  effect_id : Int32,
  result_json : String,
) -> StepResult {
  let parsed = parse_result_payload(result_json)
  self.resolve_json_value(effect_id, parsed)
}

///|
fn[Model, Event] Core::resolve_json_value(
  self : Core[Model, Event],
  effect_id : Int32,
  parsed : Json,
) -> StepResult {
  match self.pending.get(effect_id) {
    None => self.current_step(false, [])
    Some(entry) => {
      self.pending.remove(effect_id)
      self.resolve_count = self.resolve_count + 1
      let mut changed = false
      let mut effects : Array[EffectRequest] = []
      match (entry.on_result)(parsed) {
        Some(ev) => {
          let res = (self.spec.update)(ev, self.model)
          self.model = res.model
          changed = self.recompute_vm()
          effects = self.materialize_effects(res.effects)
        }
        None => ()
      }
      self.record_trace(TraceResolve(effect_id, parsed))
      self.current_step(changed, effects)
    }
  }
}

///|
/// Update typed platform environment facts and recompute the ViewModel.
pub fn[Model, Event] Core::set_env(
  self : Core[Model, Event],
  env : Environment,
) -> StepResult {
  let pre_effects = self.ensure_started()
  if env == self.env && pre_effects.length() == 0 {
    return self.current_step(false, [])
  }
  self.env = env
  let changed = self.recompute_vm()
  self.current_step(changed || pre_effects.length() > 0, pre_effects)
}

///|
/// Parse and apply platform environment JSON.
pub fn[Model, Event] Core::set_env_json(
  self : Core[Model, Event],
  env_json : String,
) -> StepResult {
  let parsed = @json.parse(env_json) catch { _ => Json::null() }
  let env = parse_environment(env_json)
  let step = self.set_env(env)
  if !(parsed is Null) {
    self.record_trace(TraceSetEnv(parsed))
  }
  step
}

///|
pub fn[Model, Event] Core::model(self : Core[Model, Event]) -> Model {
  self.model
}

///|
pub fn[Model, Event] Core::environment(
  self : Core[Model, Event],
) -> Environment {
  self.env
}

///|
pub fn[Model, Event] Core::rev(self : Core[Model, Event]) -> Int32 {
  self.rev
}

///|
pub fn[Model, Event] Core::view_model(self : Core[Model, Event]) -> Json {
  self.last_vm
}

///|
pub fn[Model, Event] Core::pending_effects(
  self : Core[Model, Event],
) -> Array[PendingEffectInfo] {
  let out : Array[PendingEffectInfo] = []
  for _, entry in self.pending {
    out.push({ id: entry.id, kind: entry.kind, payload: entry.payload, })
  }
  out.sort_by(fn(a, b) { a.id.compare(b.id) })
  out
}

///|
pub fn[Model, Event] Core::is_settled(self : Core[Model, Event]) -> Bool {
  self.pending.length() == 0
}
