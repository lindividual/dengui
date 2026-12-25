///|
/// Unified transaction frame emitted by a pure-functional V3 `App`.
///
/// Combines the minimal Wire v3 `TreeOp` delta with Core's `effects`,
/// `sub_ops`, `slices`, and `cancelled_effects` in a single envelope.
pub struct Frame {
  rev : Int32
  ops : Array[@wire_v3.TreeOp]
  stats : @wire_v3.CommitStats
  effects : Array[@core.EffectRequest]
  sub_ops : Array[@core.SubOp]
  slices : Map[String, @json.Json]
  cancelled_effects : Array[Int32]
}

///|
pub fn Frame::to_wire_json(self : Frame) -> @json.Json {
  let obj : Map[String, @json.Json] = Map([])
  obj["version"] = @json.Json::number(3.0)
  obj["rev"] = @json.Json::number(self.rev.to_double())
  obj["ops"] = @wire_v3.encode_tree_ops(self.ops)
  obj["effects"] = @json.Json::array(
    self.effects.map(@core.EffectRequest::to_json_value),
  )
  obj["sub_ops"] = @json.Json::array(
    self.sub_ops.map(@core.SubOp::to_json_value),
  )
  obj["slices"] = @json.Json::object(self.slices)
  obj["cancelled_effects"] = @json.Json::array(
    self.cancelled_effects.map(fn(id) { @json.Json::number(id.to_double()) }),
  )
  @json.Json::object(obj)
}

///|
/// Pure-functional V3 application runtime.
///
/// Application logic is strictly `update(event, model) -> (model, effects)`
/// and `view(model, env) -> @wire_v3.Node`. No signal graphs, subscriptions,
/// or manual disposal scopes exist in application code.
#warnings("-pub_struct_all_private")
pub struct App[Model, Event] {
  priv core : @core.Core[Model, Event]
  priv view : (Model, @core.Environment) -> @wire_v3.Node
  priv tree : @wire_v3.RetainedTree
  priv mut last_node : @wire_v3.Node?
  priv trace_log : Array[(Int32, String)]
}

///|
pub fn[Model, Event] App::new(
  init~ : () -> @core.UpdateResult[Model, Event],
  update~ : (Event, Model) -> @core.UpdateResult[Model, Event],
  view~ : (Model, @core.Environment) -> @wire_v3.Node,
  decode_event~ : (@json.Json) -> Result[Event, String],
  subscriptions? : (Model, @core.Environment) -> Array[@core.Sub[Event]],
  view_slices? : (Model, @core.Environment) -> Map[String, @json.Json],
) -> App[Model, Event] {
  let spec = @core.AppSpec::new(
    init~,
    update~,
    view_model=fn(_, _) { @json.Json::null() },
    decode_event~,
    subscriptions?,
    view_slices?,
  )
  {
    core: @core.Core::new(spec),
    view,
    tree: @wire_v3.RetainedTree::new(),
    last_node: None,
    trace_log: [],
  }
}

///|
pub fn[Model, Event] App::model(self : App[Model, Event]) -> Model {
  self.core.model()
}

///|
pub fn[Model, Event] App::environment(
  self : App[Model, Event],
) -> @core.Environment {
  self.core.environment()
}

///|
pub fn[Model, Event] App::rev(self : App[Model, Event]) -> Int32 {
  self.tree.rev()
}

///|
pub fn[Model, Event] App::node_count(self : App[Model, Event]) -> Int32 {
  self.tree.node_count()
}

///|
pub fn[Model, Event] App::current_node(
  self : App[Model, Event],
) -> @wire_v3.Node {
  match self.last_node {
    Some(node) => node
    None => (self.view)(self.core.model(), self.core.environment())
  }
}

///|
pub fn[Model, Event] App::trace(
  self : App[Model, Event],
) -> Array[(Int32, String)] {
  self.trace_log.copy()
}

///|
fn[Model, Event] App::commit_step(
  self : App[Model, Event],
  step : @core.StepResult,
  label : String,
) -> Frame {
  let node = (self.view)(self.core.model(), self.core.environment())
  let committed = self.tree.commit(node)
  self.last_node = Some(node)
  self.trace_log.push((committed.rev, label))
  {
    rev: committed.rev,
    ops: committed.ops,
    stats: committed.stats,
    effects: step.effects,
    sub_ops: step.sub_ops,
    slices: step.slices,
    cancelled_effects: step.cancelled_effects,
  }
}

///|
/// Emit the initial full mount frame and startup effects/subscriptions.
pub fn[Model, Event] App::snapshot(self : App[Model, Event]) -> Frame {
  self.commit_step(self.core.snapshot(), "snapshot")
}

///|
/// Dispatch one typed event and emit the minimal `TreeOp` delta frame.
pub fn[Model, Event] App::dispatch(
  self : App[Model, Event],
  event : Event,
) -> Frame {
  self.commit_step(self.core.dispatch(event), "dispatch")
}

///|
/// Decode and dispatch a host JSON event (`dengui.action`, `dengui.input`, etc.).
pub fn[Model, Event] App::dispatch_json(
  self : App[Model, Event],
  event_json : String,
) -> Result[Frame, String] {
  match self.core.dispatch_json(event_json) {
    Ok(step) => Ok(self.commit_step(step, event_json))
    Err(err) => Err(err)
  }
}

///|
/// Deliver an async effect or subscription result back to Core.
pub fn[Model, Event] App::resolve(
  self : App[Model, Event],
  effect_id : Int32,
  result_json : String,
) -> Frame {
  self.commit_step(
    self.core.resolve(effect_id, result_json),
    "resolve:\{effect_id}",
  )
}

///|
/// Update the platform environment (`viewport`, `color_scheme`, `reduce_motion`,
/// `now_ms`, etc.) and recompute the pure `(Model, Env)` view.
pub fn[Model, Event] App::set_env(
  self : App[Model, Event],
  env : @core.Environment,
) -> Frame {
  self.commit_step(self.core.set_env(env), "set_env")
}

///|
pub fn[Model, Event] App::set_env_json(
  self : App[Model, Event],
  env_json : String,
) -> Frame {
  self.commit_step(self.core.set_env_json(env_json), "set_env_json")
}

///|
/// Self-healing fallback: reset the retained arena and emit a single `Reset`
/// op carrying the current full declarative tree.
pub fn[Model, Event] App::reset(self : App[Model, Event]) -> Frame {
  let node = (self.view)(self.core.model(), self.core.environment())
  let committed = self.tree.reset(node)
  self.last_node = Some(node)
  self.trace_log.push((committed.rev, "reset"))
  {
    rev: committed.rev,
    ops: committed.ops,
    stats: committed.stats,
    effects: [],
    sub_ops: [],
    slices: self.core.slices_snapshot(),
    cancelled_effects: [],
  }
}

///|
/// Deterministically fork the application for speculative exploration or
/// what-if agent testing without mutating the parent instance.
pub fn[Model, Event] App::fork(self : App[Model, Event]) -> App[Model, Event] {
  let cloned_core = self.core.fork()
  let cloned_tree = @wire_v3.RetainedTree::new()
  let node = (self.view)(cloned_core.model(), cloned_core.environment())
  ignore(cloned_tree.commit(node))
  {
    core: cloned_core,
    view: self.view,
    tree: cloned_tree,
    last_node: Some(node),
    trace_log: self.trace_log.copy(),
  }
}
