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
  mut on_event : (Json) -> Event?
}

///|
priv enum TraceKind[Event] {
  TraceSnapshot
  TraceDispatch(Json)
  TraceTyped(Event)
  TraceBatch(Array[Event])
  TraceResolve(Int32, Json)
  TraceSetEnv(Json)
  TraceLocalEnv(Environment)
}

///|
priv struct TraceEntry[Event] {
  seq : Int32
  kind : TraceKind[Event]
  rev_after : Int32
}

///|
fn[Event] TraceEntry::to_json_value(self : TraceEntry[Event]) -> Json {
  let obj : Map[String, Json] = {
    "seq": Json::number(self.seq.to_double()),
    "rev_after": Json::number(self.rev_after.to_double()),
  }
  match self.kind {
    TraceSnapshot => obj["op"] = Json::string("snapshot")
    TraceTyped(_) | TraceBatch(_) => obj["op"] = Json::string("typed_dispatch")
    TraceDispatch(event_json) => {
      obj["op"] = Json::string("dispatch")
      obj["event"] = event_json
    }
    TraceResolve(id, result_json) => {
      obj["op"] = Json::string("resolve")
      obj["id"] = Json::number(id.to_double())
      obj["result"] = result_json
    }
    TraceLocalEnv(_) => obj["op"] = Json::string("typed_environment")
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
  slice_state : Map[String, Slice[Model]]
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
  priv step_wire : Map[String, String]
  priv selectors : Map[String, Slice[Model]]
  priv slice_state : Map[String, Slice[Model]]
  priv mirror : Bool
  priv mut wire_only : Bool
  priv mut slice_hits : Int32
  priv mut slice_misses : Int32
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
  priv trace : Array[TraceEntry[Event]]
  priv mut trace_seq : Int32
  priv mut trace_checkpoint : TraceCheckpoint[Model, Event]?
  priv mut trace_outcome : Map[String, Json]?
  priv mut trace_start_rev : Int32
  priv mut trace_from_initial : Bool
  priv mut last_diff_vm : Json?
  // One decoded array for an ongoing debug read. Excluded from traces.
  priv mut page_cache : (String, String, Array[Json])?
}

///|
pub fn[Model, Event] Core::new(
  spec : AppSpec[Model, Event],
) -> Core[Model, Event] {
  Core::create(spec, Map([]), false)
}

///|
fn[Model, Event] Core::create(
  spec : AppSpec[Model, Event],
  selectors : Map[String, Slice[Model]],
  mirror : Bool,
) -> Core[Model, Event] {
  let initial = (spec.init)()
  let env = Environment::default()
  let vm = if mirror {
    Json::null()
  } else {
    (spec.view_model)(initial.model, env)
  }
  {
    spec,
    selectors,
    slice_state: selectors.copy(),
    mirror,
    wire_only: false,
    slice_hits: 0,
    slice_misses: 0,
    model: initial.model,
    env,
    rev: 0,
    started: false,
    last_vm: vm,
    last_vm_str: if mirror {
      ""
    } else {
      vm.stringify()
    },
    last_slices: Map([]),
    step_wire: Map([]),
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
    trace_outcome: None,
    trace_start_rev: 0,
    trace_from_initial: true,
    last_diff_vm: None,
    page_cache: None,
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
    slice_state: self.slice_state.copy(),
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
  self : Core[Model, Event],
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
    spec: self.spec,
    selectors: self.selectors,
    slice_state: cp.slice_state.copy(),
    mirror: self.mirror,
    wire_only: false,
    slice_hits: 0,
    slice_misses: 0,
    model: cp.model,
    env: cp.env,
    rev: cp.rev,
    started: cp.started,
    last_vm: cp.last_vm,
    last_vm_str: cp.last_vm_str,
    last_slices,
    step_wire: Map([]),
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
    trace_outcome: None,
    trace_start_rev: 0,
    trace_from_initial: true,
    last_diff_vm: None,
    page_cache: None,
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
          let timer_payload = Json::object({
            "ms": Json::number(ms.to_double()),
          })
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
  if desired.is_empty() && self.active_subs.is_empty() {
    return []
  }
  // Resolve duplicate keys before sending anything to a host. Only the
  // final declaration can own a key, including its latest callback.
  let indices : Map[String, Int32] = Map([])
  for i, sub in desired {
    indices[sub.key] = i
  }
  let ops : Array[SubOp] = []
  let to_stop : Array[String] = []
  for key, _ in self.active_subs {
    if !indices.contains(key) {
      to_stop.push(key)
    }
  }
  to_stop.sort_by(fn(a, b) { a.lexical_compare(b) })
  for key in to_stop {
    let current = self.active_subs[key]
    ops.push(Stop(id=current.id, key~))
    self.sub_id_to_key.remove(current.id)
    self.active_subs.remove(key)
  }
  for i, sub in desired {
    if indices[sub.key] != i {
      continue
    }
    if self.active_subs.get(sub.key) is Some(current) {
      // Payloads are immutable JSON. Object field order does not change
      // subscription identity or require a new serialized copy.
      if current.kind == sub.kind && current.payload == sub.payload {
        current.on_event = sub.on_event
        continue
      }
      ops.push(Stop(id=current.id, key=current.key))
      self.sub_id_to_key.remove(current.id)
    }
    let id = self.alloc_id()
    self.active_subs[sub.key] = {
      id,
      key: sub.key,
      kind: sub.kind,
      payload: sub.payload,
      on_event: sub.on_event,
    }
    self.sub_id_to_key[id] = sub.key
    ops.push(Start(id~, key=sub.key, kind=sub.kind, payload=sub.payload))
  }
  ops
}

///|
fn[Model, Event] Core::recompute_slices(
  self : Core[Model, Event],
) -> (Array[String], Map[String, Json]) {
  self.step_wire.clear()
  let slices = (self.spec.view_slices)(self.model, self.env)
  // A fixed set of selectors can keep its encoded values in place. A
  // dynamic slice can disappear, including when its last key is removed.
  // Rebuild the map on those steps to retain removal and ordering semantics.
  let fixed = slices.is_empty() &&
    self.last_slices.length() <= self.selectors.length()
  let next_slices = if fixed { self.last_slices } else { Map([]) }
  let changed : Array[String] = []
  let delta : Map[String, Json] = Map([])
  // Only replace values. The selector keys never change during iteration.
  for name, state in self.slice_state {
    if state.evaluate_patch is Some(eval_patch) {
      match eval_patch(self.model, self.env, self.wire_only) {
        None => {
          self.slice_hits += 1
          if !fixed {
            next_slices[name] = self.last_slices[name]
          }
        }
        Some((next, Unchanged)) => {
          self.slice_misses += 1
          self.slice_state[name] = next
          if !fixed {
            next_slices[name] = self.last_slices[name]
          }
        }
        Some((next, Patch(patch_json, patch_wire))) => {
          self.slice_misses += 1
          self.slice_state[name] = next
          changed.push(name)
          self.step_wire[name] = patch_wire
          delta[name] = if self.wire_only { Json::null() } else { patch_json }
          next_slices[name] = ""
        }
        Some((next, Full(full_json, full_wire))) => {
          self.slice_misses += 1
          self.slice_state[name] = next
          if self.last_slices.get(name) != Some(full_wire) {
            changed.push(name)
            self.step_wire[name] = full_wire
            delta[name] = if self.wire_only { Json::null() } else { full_json }
          }
          next_slices[name] = full_wire
        }
      }
    } else if self.wire_only && state.evaluate_wire is Some(eval_wire) {
      match eval_wire(self.model, self.env) {
        None => {
          self.slice_hits += 1
          if !fixed {
            next_slices[name] = self.last_slices[name]
          }
        }
        Some((next, encoded)) => {
          self.slice_misses += 1
          self.slice_state[name] = next
          if self.last_slices.get(name) != Some(encoded) {
            changed.push(name)
            self.step_wire[name] = encoded
            delta[name] = Json::null()
          }
          next_slices[name] = encoded
        }
      }
    } else {
      match (state.evaluate)(self.model, self.env) {
        None => {
          self.slice_hits += 1
          if !fixed {
            next_slices[name] = self.last_slices[name]
          }
        }
        Some((next, value)) => {
          self.slice_misses += 1
          self.slice_state[name] = next
          let encoded = value.stringify()
          if self.last_slices.get(name) != Some(encoded) {
            changed.push(name)
            delta[name] = value
          }
          next_slices[name] = encoded
        }
      }
    }
  }
  for k, v in slices {
    if self.selectors.contains(k) {
      continue
    }
    let v_str = v.stringify()
    next_slices[k] = v_str
    if self.last_slices.get(k) != Some(v_str) {
      changed.push(k)
      delta[k] = v
    }
  }
  if !fixed {
    for k, _ in self.last_slices {
      if !next_slices.contains(k) {
        changed.push(k)
        delta[k] = Json::null()
      }
    }
    self.last_slices = next_slices
  }
  if self.page_cache is Some((key, _, _)) && delta.contains(key) {
    self.page_cache = None
  }
  if self.mirror && (changed.length() > 0 || self.last_vm is Null) {
    let vm = match self.last_vm {
      Object(previous) => previous.copy()
      _ => Map([])
    }
    for name, value in delta {
      if next_slices.contains(name) {
        if self.last_slices.get(name) == Some("") &&
          self.materialize_slice(name) is Some(full_wire) {
          let parsed = @json.parse(full_wire) catch { _ => value }
          vm[name] = parsed
        } else {
          vm[name] = value
        }
      } else {
        vm.remove(name)
      }
    }
    self.last_vm = Json::object(vm)
  }
  if changed.length() > 1 {
    changed.sort_by(fn(a, b) { a.lexical_compare(b) })
  }
  (changed, delta)
}

///|
fn[Model, Event] Core::recompute_vm(
  self : Core[Model, Event],
) -> (Bool, Array[String], Map[String, Json]) {
  let (changed_slices, slice_deltas) = self.recompute_slices()
  if self.mirror {
    let changed = !changed_slices.is_empty()
    if changed {
      self.rev += 1
    }
    return (changed, changed_slices, slice_deltas)
  }
  let vm = (self.spec.view_model)(self.model, self.env)
  let vm_str = vm.stringify()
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
  // All emission paths, including startup and subscriptions, converge here.
  let (effects, cancelled_effects) = prune_self_cancelled(
    effects, cancelled_effects,
  )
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
  kind : TraceKind[Event],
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
    let (changed_slices, slice_deltas) = if self.mirror &&
      self.last_vm is Object(vm) {
      let names = vm.keys().to_array()
      names.sort_by(fn(a, b) { a.lexical_compare(b) })
      (names, vm.copy())
    } else {
      self.recompute_slices()
    }
    if self.rev == 0 {
      self.rev = 1
    }
    let queued = self.startup_effects
    self.startup_effects = []
    let (requests, cancelled) = self.materialize_effects(queued)
    let sub_ops = self.sync_subscriptions()
    self.record_trace(TraceSnapshot)
    return self.current_step(
      true, requests, sub_ops, changed_slices, slice_deltas, cancelled,
    )
  }
  self.current_step(false, [], [], [], Map([]), [])
}

///|
// Materialize init effects before the first reducer call so it can cancel
// or replace them. Defer rendering and subscriptions until the final model
// and environment are known. The host never observes a temporary mount.
fn[Model, Event] Core::begin_update(
  self : Core[Model, Event],
) -> (Array[EffectRequest], Array[Int32])? {
  if self.started {
    return None
  }
  self.started = true
  let queued = self.startup_effects
  self.startup_effects = []
  Some(self.materialize_effects(queued))
}

///|
fn[Model, Event] Core::finish_update(
  self : Core[Model, Event],
  startup : (Array[EffectRequest], Array[Int32])?,
  effects : Array[EffectRequest],
  cancelled : Array[Int32],
) -> StepResult {
  let sub_ops = self.sync_subscriptions()
  let (changed, keys, delta) = self.recompute_vm()
  guard startup is Some((initial, stopped)) else {
    return self.current_step(changed, effects, sub_ops, keys, delta, cancelled)
  }
  // Mirrored slices may have been read before the first host request.
  // Include unchanged survivors too and omit any removed initial values.
  let (names, all) = if self.mirror && self.last_vm is Object(vm) {
    // The first host reply has no base against which to apply a patch.
    self.step_wire.clear()
    let names = vm.keys().to_array()
    names.sort_by(fn(a, b) { a.lexical_compare(b) })
    (names, vm.copy())
  } else {
    (keys, delta)
  }
  self.rev = 1
  self.current_step(
    true,
    append_effects(initial, effects),
    sub_ops,
    names,
    all,
    append_ids(stopped, cancelled),
  )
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
/// Apply a typed application event and return the resulting ViewModel step.
pub fn[Model, Event] Core::dispatch(
  self : Core[Model, Event],
  event : Event,
) -> StepResult {
  let step = self.apply_event(event)
  if self.tracing {
    self.record_trace(TraceTyped(event))
  }
  step
}

///|
fn[Model, Event] Core::apply_event(
  self : Core[Model, Event],
  event : Event,
) -> StepResult {
  let startup = self.begin_update()
  self.dispatch_count = self.dispatch_count + 1
  let res = (self.spec.update)(event, self.model)
  self.model = res.model
  let (effects, cancelled) = self.materialize_effects(res.effects)
  self.finish_update(startup, effects, cancelled)
}

///|
/// Atomically apply a batch of events, materializing effects/cancellations in
/// order and recomputing subscriptions, `view_model`, and `slices` only once.
pub fn[Model, Event] Core::dispatch_batch(
  self : Core[Model, Event],
  events : Array[Event],
) -> StepResult {
  let step = self.apply_batch(events)
  if self.tracing {
    self.record_trace(TraceBatch(events.copy()))
  }
  step
}

///|
fn[Model, Event] Core::apply_batch(
  self : Core[Model, Event],
  events : Array[Event],
) -> StepResult {
  let startup = self.begin_update()
  let mut effects = []
  let mut cancelled = []
  for ev in events {
    self.dispatch_count = self.dispatch_count + 1
    let res = (self.spec.update)(ev, self.model)
    self.model = res.model
    let (new_effects, new_cancelled) = self.materialize_effects(res.effects)
    effects = append_effects(effects, new_effects)
    cancelled = append_ids(cancelled, new_cancelled)
  }
  self.finish_update(startup, effects, cancelled)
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
      if item is { "$dengui_row": _, .. } {
        return Err("row actions require individual dispatch")
      }
      match (self.spec.decode_event)(item) {
        Ok(ev) => decoded.push(ev)
        Err(msg) => return Err("batch[\{i}]: " + msg)
      }
    }
    let step = self.apply_batch(decoded)
    self.record_trace(TraceDispatch(parsed))
    return Ok(step)
  }
  let input = if parsed is Object(obj) &&
    obj.get("$dengui_row") is Some(address) {
    guard obj.length() == 1 else { return Err("ambiguous row reference") }
    match self.resolve_row_event(address) {
      Err(message) => return Err(message)
      Ok(event) => event
    }
  } else {
    parsed
  }
  match (self.spec.decode_event)(input) {
    Ok(ev) => {
      let step = self.apply_event(ev)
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
/// Deliver an immutable result only to the identified live operation.
/// Useful for typed hosts and deterministic tests. A mismatched kind or
/// a cancelled, completed or unknown ID leaves the state and trace intact.
/// Subscriptions can receive more than one result under the same ID.
pub fn[Model, Event] Core::resolve_checked(
  self : Core[Model, Event],
  id : Int32,
  kind~ : String,
  result : Json,
) -> Result[StepResult, String] {
  let actual = match self.pending.get(id) {
    Some(effect) => effect.kind
    None => {
      guard self.sub_id_to_key.get(id) is Some(key) &&
        self.active_subs.get(key) is Some(sub) &&
        sub.id == id else {
        return Err("stale or unknown request ID")
      }
      sub.kind
    }
  }
  guard actual == kind else { return Err("request kind mismatch") }
  Ok(self.resolve_json_value(id, result))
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
      self.record_trace(TraceResolve(effect_id, parsed))
      self.current_step(
        changed, out_effects, sub_ops, changed_slices, slice_deltas, out_cancelled,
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
  let has_bindings = self.tracing &&
    (!env.values.bindings.is_empty() || !self.env.values.bindings.is_empty())
  let step = self.apply_env(env)
  if self.tracing {
    self.record_trace(
      if has_bindings {
        TraceLocalEnv(env)
      } else {
        TraceSetEnv(env.to_json_value())
      },
    )
  }
  step
}

///|
fn[Model, Event] Core::apply_env(
  self : Core[Model, Event],
  env : Environment,
) -> StepResult {
  if env == self.env {
    return self.snapshot()
  }
  let startup = self.begin_update()
  self.env = env
  self.finish_update(startup, [], [])
}

///|
/// Parse and apply platform environment JSON.
pub fn[Model, Event] Core::set_env_json(
  self : Core[Model, Event],
  env_json : String,
) -> StepResult {
  let parsed = @json.parse(env_json) catch { _ => Json::null() }
  self.apply_env_json(parsed)
}

///|
fn[Model, Event] Core::apply_env_json(
  self : Core[Model, Event],
  parsed : Json,
) -> StepResult {
  // Platform updates cannot create, replace or clear application keys.
  let step = self.apply_env({
    ..environment_from_json(parsed),
    values: self.env.values,
  })
  self.record_trace(TraceSetEnv(parsed))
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

///|
/// Fork an independent runtime copy from the current state for read-only
/// exploration without mutating the active runtime.
pub fn[Model, Event] Core::fork(
  self : Core[Model, Event],
) -> Core[Model, Event] {
  self.from_checkpoint(self.capture_checkpoint())
}

///|
/// Return the linked timeout timer ID for a pending effect, if present.
pub fn[Model, Event] Core::request_timeout_id(
  self : Core[Model, Event],
  id : Int32,
) -> Int32? {
  self.pending.get(id).bind(fn(e) { e.linked_timeout_id })
}

///|
/// Return the linked parent effect ID for a pending timeout timer, if present.
pub fn[Model, Event] Core::request_parent_id(
  self : Core[Model, Event],
  id : Int32,
) -> Int32? {
  self.pending.get(id).bind(fn(e) { e.linked_parent_id })
}

///|
fn[Model, Event] Core::materialize_slice(
  self : Core[Model, Event],
  key : String,
) -> String? {
  match self.last_slices.get(key) {
    Some("") =>
      match self.slice_state.get(key) {
        Some({ materialize_wire: Some(render_wire), .. }) => {
          let encoded = render_wire()
          self.last_slices[key] = encoded
          Some(encoded)
        }
        _ => None
      }
    other => other
  }
}

///|
/// Read the cached raw encoded JSON for a slice key without advancing diffs.
pub fn[Model, Event] Core::slice_raw(
  self : Core[Model, Event],
  key : String,
) -> String? {
  self.materialize_slice(key)
}
