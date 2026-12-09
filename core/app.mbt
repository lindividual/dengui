///|
/// Pure application runtime: owns `Model`, `Environment`, revision tracking,
/// correlated outbound effects, declarative subscriptions, ViewModel slices,
/// and deterministic trace recording.
pub(all) struct StepResult {
  rev : Int32
  changed : Bool
  view_model : Json
  effects : Array[EffectRequest]
  pending_effects : Int32
  sub_ops : Array[SubOp]
  active_subscriptions : Int32
  changed_slices : Array[String]
  slices : Map[String, Json]
  cancelled_effects : Array[Int32]
}

///|
pub fn StepResult::to_json_value(self : StepResult) -> Json {
  let obj : Map[String, Json] = {
    "version": Json::number(2.0),
    "rev": Json::number(self.rev.to_double()),
    "changed": Json::boolean(self.changed),
    "effects": Json::array(self.effects.map(fn(e) { e.to_json_value() })),
    "pending_effects": Json::number(self.pending_effects.to_double()),
    "sub_ops": Json::array(self.sub_ops.map(fn(op) { op.to_json_value() })),
    "active_subscriptions": Json::number(self.active_subscriptions.to_double()),
    "changed_slices": Json::array(self.changed_slices.map(Json::string)),
    "slices": Json::object(self.slices),
    "cancelled_effects": Json::array(
      self.cancelled_effects.map(fn(id) { Json::number(id.to_double()) }),
    ),
  }
  if self.changed {
    obj["view_model"] = self.view_model
  }
  Json::object(obj)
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
  subscriptions : (Model, Environment) -> Array[Sub[Event]]
  view_slices : (Model, Environment) -> Map[String, Json]
}

///|
pub fn[Model, Event] AppSpec::new(
  init~ : () -> UpdateResult[Model, Event],
  update~ : (Event, Model) -> UpdateResult[Model, Event],
  view_model~ : (Model, Environment) -> Json,
  decode_event~ : (Json) -> Result[Event, String],
  subscriptions~ : (Model, Environment) -> Array[Sub[Event]] = fn(_m, _e) { [] },
  view_slices~ : (Model, Environment) -> Map[String, Json] = fn(_m, _e) {
    Map([])
  },
) -> AppSpec[Model, Event] {
  { init, update, view_model, decode_event, subscriptions, view_slices, }
}

///|
priv struct PendingEffect[Event] {
  id : Int32
  kind : String
  payload : Json
  on_result : (Json) -> Event?
  cancel_key : String?
  linked_timeout_id : Int32?
  linked_parent_id : Int32?
  next_effect : ((Json) -> Effect[Event]?)?
}

///|
priv struct ActiveSub[Event] {
  id : Int32
  key : String
  kind : String
  payload : Json
  payload_str : String
  mut on_event : (Json) -> Event?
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
priv struct TraceCheckpoint[Model, Event] {
  model : Model
  env : Environment
  rev : Int32
  started : Bool
  last_vm : Json
  last_vm_str : String
  last_slices : Map[String, String]
  next_effect_id : Int32
  pending : Map[Int32, PendingEffect[Event]]
  pending_key_to_id : Map[String, Int32]
  active_subs : Map[String, ActiveSub[Event]]
  sub_id_to_key : Map[Int32, String]
  startup_effects : Array[Effect[Event]]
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
  priv mut last_slices : Map[String, String]
  priv mut next_effect_id : Int32
  priv pending : Map[Int32, PendingEffect[Event]]
  priv pending_key_to_id : Map[String, Int32]
  priv active_subs : Map[String, ActiveSub[Event]]
  priv sub_id_to_key : Map[Int32, String]
  priv mut startup_effects : Array[Effect[Event]]
  priv mut dispatch_count : Int32
  priv mut resolve_count : Int32
  priv mut effects_emitted : Int32
  priv mut tracing : Bool
  priv trace : Array[TraceEntry]
  priv mut trace_seq : Int32
  priv mut trace_checkpoint : TraceCheckpoint[Model, Event]?
  priv mut trace_start_rev : Int32
  priv mut trace_from_initial : Bool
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
    last_slices: Map([]),
    next_effect_id: 1,
    pending: Map([]),
    pending_key_to_id: Map([]),
    active_subs: Map([]),
    sub_id_to_key: Map([]),
    startup_effects: initial.effects,
    dispatch_count: 0,
    resolve_count: 0,
    effects_emitted: 0,
    tracing: false,
    trace: [],
    trace_seq: 0,
    trace_checkpoint: None,
    trace_start_rev: 0,
    trace_from_initial: true,
    last_diff_vm: None,
  }
}

///|
fn[Model, Event] Core::capture_checkpoint(
  self : Core[Model, Event],
) -> TraceCheckpoint[Model, Event] {
  let last_slices : Map[String, String] = Map([])
  for k, v in self.last_slices {
    last_slices[k] = v
  }
  let pending : Map[Int32, PendingEffect[Event]] = Map([])
  for id, entry in self.pending {
    pending[id] = entry
  }
  let pending_key_to_id : Map[String, Int32] = Map([])
  for k, id in self.pending_key_to_id {
    pending_key_to_id[k] = id
  }
  let active_subs : Map[String, ActiveSub[Event]] = Map([])
  for k, sub in self.active_subs {
    active_subs[k] = { ..sub, }
  }
  let sub_id_to_key : Map[Int32, String] = Map([])
  for id, k in self.sub_id_to_key {
    sub_id_to_key[id] = k
  }
  {
    model: self.model,
    env: self.env,
    rev: self.rev,
    started: self.started,
    last_vm: self.last_vm,
    last_vm_str: self.last_vm_str,
    last_slices,
    next_effect_id: self.next_effect_id,
    pending,
    pending_key_to_id,
    active_subs,
    sub_id_to_key,
    startup_effects: self.startup_effects.copy(),
  }
}

///|
fn[Model, Event] Core::from_checkpoint(
  spec : AppSpec[Model, Event],
  cp : TraceCheckpoint[Model, Event],
) -> Core[Model, Event] {
  let last_slices : Map[String, String] = Map([])
  for k, v in cp.last_slices {
    last_slices[k] = v
  }
  let pending : Map[Int32, PendingEffect[Event]] = Map([])
  for id, entry in cp.pending {
    pending[id] = entry
  }
  let pending_key_to_id : Map[String, Int32] = Map([])
  for k, id in cp.pending_key_to_id {
    pending_key_to_id[k] = id
  }
  let active_subs : Map[String, ActiveSub[Event]] = Map([])
  for k, sub in cp.active_subs {
    active_subs[k] = { ..sub, }
  }
  let sub_id_to_key : Map[Int32, String] = Map([])
  for id, k in cp.sub_id_to_key {
    sub_id_to_key[id] = k
  }
  {
    spec,
    model: cp.model,
    env: cp.env,
    rev: cp.rev,
    started: cp.started,
    last_vm: cp.last_vm,
    last_vm_str: cp.last_vm_str,
    last_slices,
    next_effect_id: cp.next_effect_id,
    pending,
    pending_key_to_id,
    active_subs,
    sub_id_to_key,
    startup_effects: cp.startup_effects.copy(),
    dispatch_count: 0,
    resolve_count: 0,
    effects_emitted: 0,
    tracing: false,
    trace: [],
    trace_seq: 0,
    trace_checkpoint: None,
    trace_start_rev: 0,
    trace_from_initial: true,
    last_diff_vm: None,
  }
}

///|
fn[Model, Event] Core::alloc_id(self : Core[Model, Event]) -> Int32 {
  let id = self.next_effect_id
  self.next_effect_id = id + 1
  id
}

///|
fn[Model, Event] Core::cancel_pending_id(
  self : Core[Model, Event],
  target_id : Int32,
) -> Array[Int32] {
  match self.pending.get(target_id) {
    Some(entry) => {
      self.pending.remove(target_id)
      match entry.cancel_key {
        Some(key) =>
          if self.pending_key_to_id.get(key) == Some(target_id) {
            self.pending_key_to_id.remove(key)
          }
        None => ()
      }
      let out : Array[Int32] = [target_id]
      match entry.linked_timeout_id {
        Some(tid) =>
          if self.pending.contains(tid) {
            self.pending.remove(tid)
            out.push(tid)
          }
        None => ()
      }
      match entry.linked_parent_id {
        Some(pid) =>
          match self.pending.get(pid) {
            Some(parent) => {
              self.pending.remove(pid)
              match parent.cancel_key {
                Some(pkey) =>
                  if self.pending_key_to_id.get(pkey) == Some(pid) {
                    self.pending_key_to_id.remove(pkey)
                  }
                None => ()
              }
              out.push(pid)
            }
            None => ()
          }
        None => ()
      }
      out
    }
    None => []
  }
}

///|
fn[Model, Event] Core::materialize_effects(
  self : Core[Model, Event],
  effects : Array[Effect[Event]],
) -> (Array[EffectRequest], Array[Int32]) {
  let requests : Array[EffectRequest] = []
  let cancelled : Array[Int32] = []
  for eff in effects {
    if eff.kind == "effect.cancel" {
      if eff.payload is Object(obj) {
        if obj.get("id") is Some(Number(n, ..)) {
          let target_id = n.to_int()
          for cid in self.cancel_pending_id(target_id) {
            cancelled.push(cid)
          }
        }
      }
      continue
    }
    if eff.kind == "effect.cancel_key" {
      if eff.payload is Object(obj) {
        if obj.get("key") is Some(String(key)) {
          match self.pending_key_to_id.get(key) {
            Some(target_id) =>
              for cid in self.cancel_pending_id(target_id) {
                cancelled.push(cid)
              }
            None => ()
          }
        }
      }
      continue
    }
    let needs_tracking = eff.on_result is Some(_) ||
      eff.next_effect is Some(_) ||
      eff.timeout is Some(_)
    if needs_tracking {
      match eff.cancel_key {
        Some(key) =>
          match self.pending_key_to_id.get(key) {
            Some(old_id) =>
              for cid in self.cancel_pending_id(old_id) {
                cancelled.push(cid)
              }
            None => ()
          }
        None => ()
      }
    }
    let id = self.alloc_id()
    self.effects_emitted = self.effects_emitted + 1
    if needs_tracking {
      let mapper = match eff.on_result {
        Some(m) => m
        None => fn(_) { None }
      }
      match eff.timeout {
        Some((raw_ms, on_timeout)) => {
          let ms = if raw_ms < 0 { 0 } else { raw_ms }
          let timer_id = self.alloc_id()
          self.effects_emitted = self.effects_emitted + 1
          self.pending[id] = {
            id,
            kind: eff.kind,
            payload: eff.payload,
            on_result: mapper,
            cancel_key: eff.cancel_key,
            linked_timeout_id: Some(timer_id),
            linked_parent_id: None,
            next_effect: eff.next_effect,
          }
          let timer_payload = Json::object({ "ms": Json::number(ms.to_double()) })
          self.pending[timer_id] = {
            id: timer_id,
            kind: "timer.after",
            payload: timer_payload,
            on_result: fn(_) { on_timeout() },
            cancel_key: None,
            linked_timeout_id: None,
            linked_parent_id: Some(id),
            next_effect: None,
          }
          match eff.cancel_key {
            Some(key) => self.pending_key_to_id[key] = id
            None => ()
          }
          requests.push({
            id,
            kind: eff.kind,
            payload: eff.payload,
            expects_result: true,
          })
          requests.push({
            id: timer_id,
            kind: "timer.after",
            payload: timer_payload,
            expects_result: true,
          })
        }
        None => {
          self.pending[id] = {
            id,
            kind: eff.kind,
            payload: eff.payload,
            on_result: mapper,
            cancel_key: eff.cancel_key,
            linked_timeout_id: None,
            linked_parent_id: None,
            next_effect: eff.next_effect,
          }
          match eff.cancel_key {
            Some(key) => self.pending_key_to_id[key] = id
            None => ()
          }
          requests.push({
            id,
            kind: eff.kind,
            payload: eff.payload,
            expects_result: true,
          })
        }
      }
    } else {
      requests.push({
        id,
        kind: eff.kind,
        payload: eff.payload,
        expects_result: false,
      })
    }
  }
  (requests, cancelled)
}

///|
fn prune_self_cancelled(
  requests : Array[EffectRequest],
  cancelled : Array[Int32],
) -> (Array[EffectRequest], Array[Int32]) {
  if cancelled.length() == 0 || requests.length() == 0 {
    return (requests, cancelled)
  }
  let req_ids : Map[Int32, Bool] = Map([])
  for r in requests {
    req_ids[r.id] = true
  }
  let cancel_ids : Map[Int32, Bool] = Map([])
  for cid in cancelled {
    cancel_ids[cid] = true
  }
  let mut has_overlap = false
  for cid in cancelled {
    if req_ids.contains(cid) {
      has_overlap = true
      break
    }
  }
  if !has_overlap {
    return (requests, cancelled)
  }
  let kept_requests : Array[EffectRequest] = []
  for r in requests {
    if !cancel_ids.contains(r.id) {
      kept_requests.push(r)
    }
  }
  let kept_cancelled : Array[Int32] = []
  for cid in cancelled {
    if !req_ids.contains(cid) {
      kept_cancelled.push(cid)
    }
  }
  (kept_requests, kept_cancelled)
}

///|
fn[Model, Event] Core::sync_subscriptions(
  self : Core[Model, Event],
) -> Array[SubOp] {
  let desired = (self.spec.subscriptions)(self.model, self.env)
  let desired_keys : Map[String, Bool] = Map([])
  let ops : Array[SubOp] = []
  for s in desired {
    desired_keys[s.key] = true
  }
  // Stop subscriptions no longer declared
  let to_stop : Array[String] = []
  for k, _ in self.active_subs {
    if !desired_keys.contains(k) {
      to_stop.push(k)
    }
  }
  to_stop.sort_by(fn(a, b) { a.lexical_compare(b) })
  for k in to_stop {
    match self.active_subs.get(k) {
      Some(existing) => {
        ops.push(Stop(id=existing.id, key=existing.key))
        self.sub_id_to_key.remove(existing.id)
        self.active_subs.remove(k)
      }
      None => ()
    }
  }
  // Start new or changed subscriptions; refresh unchanged closures in place
  for s in desired {
    let payload_str = s.payload.stringify()
    match self.active_subs.get(s.key) {
      Some(existing) =>
        if existing.kind == s.kind && existing.payload_str == payload_str {
          existing.on_event = s.on_event
        } else {
          ops.push(Stop(id=existing.id, key=existing.key))
          self.sub_id_to_key.remove(existing.id)
          let id = self.alloc_id()
          self.active_subs[s.key] = {
            id,
            key: s.key,
            kind: s.kind,
            payload: s.payload,
            payload_str,
            on_event: s.on_event,
          }
          self.sub_id_to_key[id] = s.key
          ops.push(Start(id~, key=s.key, kind=s.kind, payload=s.payload))
        }
      None => {
        let id = self.alloc_id()
        self.active_subs[s.key] = {
          id,
          key: s.key,
          kind: s.kind,
          payload: s.payload,
          payload_str,
          on_event: s.on_event,
        }
        self.sub_id_to_key[id] = s.key
        ops.push(Start(id~, key=s.key, kind=s.kind, payload=s.payload))
      }
    }
  }
  ops
}

///|
fn[Model, Event] Core::recompute_slices(
  self : Core[Model, Event],
) -> (Array[String], Map[String, Json]) {
  let slices = (self.spec.view_slices)(self.model, self.env)
  let next_slices : Map[String, String] = Map([])
  let changed : Array[String] = []
  let delta : Map[String, Json] = Map([])
  for k, v in slices {
    let v_str = v.stringify()
    next_slices[k] = v_str
    match self.last_slices.get(k) {
      Some(prev_str) =>
        if prev_str != v_str {
          changed.push(k)
          delta[k] = v
        }
      None => {
        changed.push(k)
        delta[k] = v
      }
    }
  }
  for k, _ in self.last_slices {
    if !next_slices.contains(k) {
      changed.push(k)
      delta[k] = Json::null()
    }
  }
  self.last_slices = next_slices
  changed.sort_by(fn(a, b) { a.lexical_compare(b) })
  (changed, delta)
}

///|
fn[Model, Event] Core::recompute_vm(
  self : Core[Model, Event],
) -> (Bool, Array[String], Map[String, Json]) {
  let vm = (self.spec.view_model)(self.model, self.env)
  let vm_str = vm.stringify()
  let (changed_slices, slice_deltas) = self.recompute_slices()
  let changed = vm_str != self.last_vm_str || changed_slices.length() > 0
  if changed {
    self.last_vm = vm
    self.last_vm_str = vm_str
    self.rev = self.rev + 1
  }
  (changed, changed_slices, slice_deltas)
}

///|
fn[Model, Event] Core::current_step(
  self : Core[Model, Event],
  changed : Bool,
  effects : Array[EffectRequest],
  sub_ops : Array[SubOp],
  changed_slices : Array[String],
  slices : Map[String, Json],
  cancelled_effects : Array[Int32],
) -> StepResult {
  {
    rev: self.rev,
    changed,
    view_model: self.last_vm,
    effects,
    pending_effects: self.pending.length(),
    sub_ops,
    active_subscriptions: self.active_subs.length(),
    changed_slices,
    slices,
    cancelled_effects,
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
/// Return the initial snapshot and emit `init()` effects + initial subscriptions
/// on the first call. Subsequent calls are idempotent (`changed: false`).
pub fn[Model, Event] Core::snapshot(self : Core[Model, Event]) -> StepResult {
  if !self.started {
    self.started = true
    let vm = (self.spec.view_model)(self.model, self.env)
    self.last_vm = vm
    self.last_vm_str = vm.stringify()
    let (changed_slices, slice_deltas) = self.recompute_slices()
    if self.rev == 0 {
      self.rev = 1
    }
    let queued = self.startup_effects
    self.startup_effects = []
    let (requests, cancelled) = self.materialize_effects(queued)
    let sub_ops = self.sync_subscriptions()
    return self.current_step(
      true, requests, sub_ops, changed_slices, slice_deltas, cancelled,
    )
  }
  self.current_step(false, [], [], [], Map([]), [])
}

///|
fn[Model, Event] Core::ensure_started(
  self : Core[Model, Event],
) -> (Array[EffectRequest], Array[Int32], Array[SubOp]) {
  if self.started {
    return ([], [], [])
  }
  self.started = true
  if self.rev == 0 {
    self.rev = 1
  }
  ignore(self.recompute_slices())
  let queued = self.startup_effects
  self.startup_effects = []
  let (effects, cancelled) = self.materialize_effects(queued)
  let sub_ops = self.sync_subscriptions()
  (effects, cancelled, sub_ops)
}

///|
fn append_effects(
  dst : Array[EffectRequest],
  src : Array[EffectRequest],
) -> Array[EffectRequest] {
  if dst.length() == 0 {
    return src
  }
  for eff in src {
    dst.push(eff)
  }
  dst
}

///|
fn append_ids(dst : Array[Int32], src : Array[Int32]) -> Array[Int32] {
  if dst.length() == 0 {
    return src
  }
  for id in src {
    dst.push(id)
  }
  dst
}

///|
fn append_sub_ops(dst : Array[SubOp], src : Array[SubOp]) -> Array[SubOp] {
  if dst.length() == 0 {
    return src
  }
  for op in src {
    dst.push(op)
  }
  dst
}

///|
/// Apply a typed application event and return the resulting ViewModel step.
pub fn[Model, Event] Core::dispatch(
  self : Core[Model, Event],
  event : Event,
) -> StepResult {
  let (pre_effects, pre_cancelled, pre_subs) = self.ensure_started()
  self.dispatch_count = self.dispatch_count + 1
  let res = (self.spec.update)(event, self.model)
  self.model = res.model
  let (new_effects, new_cancelled) = self.materialize_effects(res.effects)
  let raw_effects = append_effects(pre_effects, new_effects)
  let raw_cancelled = append_ids(pre_cancelled, new_cancelled)
  let (effects, cancelled) = prune_self_cancelled(raw_effects, raw_cancelled)
  let sub_ops = append_sub_ops(pre_subs, self.sync_subscriptions())
  let (changed, changed_slices, slice_deltas) = self.recompute_vm()
  self.current_step(
    changed, effects, sub_ops, changed_slices, slice_deltas, cancelled,
  )
}

///|
/// Atomically apply a batch of events, materializing effects/cancellations in
/// order and recomputing subscriptions, `view_model`, and `slices` only once.
pub fn[Model, Event] Core::dispatch_batch(
  self : Core[Model, Event],
  events : Array[Event],
) -> StepResult {
  let (pre_effects, pre_cancelled, pre_subs) = self.ensure_started()
  let mut effects = pre_effects
  let mut cancelled = pre_cancelled
  for ev in events {
    self.dispatch_count = self.dispatch_count + 1
    let res = (self.spec.update)(ev, self.model)
    self.model = res.model
    let (new_effects, new_cancelled) = self.materialize_effects(res.effects)
    effects = append_effects(effects, new_effects)
    cancelled = append_ids(cancelled, new_cancelled)
  }
  let (pruned_effects, pruned_cancelled) = prune_self_cancelled(
    effects, cancelled,
  )
  let sub_ops = append_sub_ops(pre_subs, self.sync_subscriptions())
  let (changed, changed_slices, slice_deltas) = self.recompute_vm()
  self.current_step(
    changed, pruned_effects, sub_ops, changed_slices, slice_deltas, pruned_cancelled,
  )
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
  if parsed is Array(items) {
    let decoded : Array[Event] = []
    for i, item in items {
      match (self.spec.decode_event)(item) {
        Ok(ev) => decoded.push(ev)
        Err(msg) => return Err("batch[\{i}]: " + msg)
      }
    }
    let step = self.dispatch_batch(decoded)
    self.record_trace(TraceDispatch(parsed))
    return Ok(step)
  }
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
/// Resolve either a pending one-shot effect OR deliver a stream event to an
/// active subscription by `effect_id`. Stale or stopped IDs are safe no-ops.
pub fn[Model, Event] Core::resolve(
  self : Core[Model, Event],
  effect_id : Int32,
  result_json : String,
) -> StepResult {
  let parsed = parse_result_payload(result_json)
  self.resolve_json_value(effect_id, parsed)
}

///|
fn[Model, Event] Core::apply_resolved_event(
  self : Core[Model, Event],
  ev : Event,
) -> (
  Bool,
  Array[EffectRequest],
  Array[SubOp],
  Array[String],
  Map[String, Json],
  Array[Int32],
) {
  let res = (self.spec.update)(ev, self.model)
  self.model = res.model
  let (effects, cancelled) = self.materialize_effects(res.effects)
  let sub_ops = self.sync_subscriptions()
  let (changed, changed_slices, slice_deltas) = self.recompute_vm()
  (changed, effects, sub_ops, changed_slices, slice_deltas, cancelled)
}

///|
fn[Model, Event] Core::resolve_json_value(
  self : Core[Model, Event],
  effect_id : Int32,
  parsed : Json,
) -> StepResult {
  match self.pending.get(effect_id) {
    Some(entry) => {
      self.pending.remove(effect_id)
      match entry.cancel_key {
        Some(key) =>
          if self.pending_key_to_id.get(key) == Some(effect_id) {
            self.pending_key_to_id.remove(key)
          }
        None => ()
      }
      let auto_cancelled : Array[Int32] = []
      match entry.linked_timeout_id {
        Some(tid) =>
          for cid in self.cancel_pending_id(tid) {
            auto_cancelled.push(cid)
          }
        None => ()
      }
      match entry.linked_parent_id {
        Some(pid) =>
          for cid in self.cancel_pending_id(pid) {
            auto_cancelled.push(cid)
          }
        None => ()
      }
      self.resolve_count = self.resolve_count + 1
      let (changed, effects1, sub_ops, changed_slices, slice_deltas, cancelled1) = match
        (entry.on_result)(parsed) {
        Some(ev) => self.apply_resolved_event(ev)
        None => (false, [], [], [], Map([]), [])
      }
      let mut out_effects = effects1
      let mut out_cancelled = append_ids(auto_cancelled, cancelled1)
      match entry.next_effect {
        Some(make_next) =>
          match make_next(parsed) {
            Some(follow_up) => {
              let (effects2, cancelled2) = self.materialize_effects([follow_up])
              out_effects = append_effects(out_effects, effects2)
              out_cancelled = append_ids(out_cancelled, cancelled2)
            }
            None => ()
          }
        None => ()
      }
      let (final_effects, final_cancelled) = prune_self_cancelled(
        out_effects, out_cancelled,
      )
      self.record_trace(TraceResolve(effect_id, parsed))
      self.current_step(
        changed, final_effects, sub_ops, changed_slices, slice_deltas, final_cancelled,
      )
    }
    None =>
      match self.sub_id_to_key.get(effect_id) {
        Some(key) =>
          match self.active_subs.get(key) {
            Some(sub_entry) => {
              self.resolve_count = self.resolve_count + 1
              let (
                changed,
                effects,
                sub_ops,
                changed_slices,
                slice_deltas,
                cancelled,
              ) = match (sub_entry.on_event)(parsed) {
                Some(ev) => self.apply_resolved_event(ev)
                None => (false, [], [], [], Map([]), [])
              }
              self.record_trace(TraceResolve(effect_id, parsed))
              self.current_step(
                changed, effects, sub_ops, changed_slices, slice_deltas, cancelled,
              )
            }
            None => self.current_step(false, [], [], [], Map([]), [])
          }
        None => self.current_step(false, [], [], [], Map([]), [])
      }
  }
}

///|
/// Update typed platform environment facts, reconcile subscriptions, and
/// recompute ViewModel + slices.
pub fn[Model, Event] Core::set_env(
  self : Core[Model, Event],
  env : Environment,
) -> StepResult {
  let (pre_effects, pre_cancelled, pre_subs) = self.ensure_started()
  if env == self.env &&
    pre_effects.length() == 0 &&
    pre_subs.length() == 0 &&
    pre_cancelled.length() == 0 {
    return self.current_step(false, [], [], [], Map([]), [])
  }
  self.env = env
  let sub_ops = append_sub_ops(pre_subs, self.sync_subscriptions())
  let (changed, changed_slices, slice_deltas) = self.recompute_vm()
  self.current_step(
    changed, pre_effects, sub_ops, changed_slices, slice_deltas, pre_cancelled,
  )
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
pub fn[Model, Event] Core::active_subscriptions(
  self : Core[Model, Event],
) -> Array[ActiveSubInfo] {
  let out : Array[ActiveSubInfo] = []
  for _, entry in self.active_subs {
    out.push({
      id: entry.id,
      key: entry.key,
      kind: entry.kind,
      payload: entry.payload,
    })
  }
  out.sort_by(fn(a, b) { a.id.compare(b.id) })
  out
}

///|
pub fn[Model, Event] Core::is_settled(self : Core[Model, Event]) -> Bool {
  self.pending.length() == 0
}
