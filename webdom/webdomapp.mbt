///|
/// The web DOM backend's MoonBit half: a semantic shell for the JS target.
///
/// Parallel to shell/semantic.mbt on native, but dependency-free so it
/// compiles to JS: the app owns model and effects, this wrapper reconciles
/// the pure view tree into the shared op protocol at pull time, and routes
/// backend events (handler id + payload) back into typed messages. The
/// browser shell (dengui-dom.js) is a dumb mirror: it applies ops to DOM
/// nodes and forwards events — all semantics live here.
pub(all) struct WebDomApp[Model, Msg] {
  mut model : Model
  update : (Msg, Model) -> Model
  view : (Model) -> Array[@core.Node[Msg]]
  reconciler : @core.Reconciler[Msg]
  mut dirty : Bool
  mut seq : Int64
  mut input_seq : Int64
  priv mut environment_revision : Int64
}

///|
pub fn[Model, Msg] WebDomApp::new(
  model : Model,
  update : (Msg, Model) -> Model,
  view : (Model) -> Array[@core.Node[Msg]],
) -> WebDomApp[Model, Msg] {
  {
    model,
    update,
    view,
    reconciler: @core.Reconciler::new(),
    dirty: true,
    seq: 0L,
    input_seq: 0L,
    environment_revision: platform_environment_revision.val,
  }
}

///|
fn[Model, Msg] sync_platform_facts(app : WebDomApp[Model, Msg]) -> Unit {
  if app.environment_revision != platform_environment_revision.val {
    app.environment_revision = platform_environment_revision.val
    app.invalidate()
  }
}

///|
pub fn[Model, Msg] WebDomApp::invalidate(self : WebDomApp[Model, Msg]) -> Unit {
  self.dirty = true
}

///|
pub fn[Model, Msg] WebDomApp::is_dirty(self : WebDomApp[Model, Msg]) -> Int32 {
  sync_platform_facts(self)
  if self.dirty {
    1
  } else {
    0
  }
}

///|
/// Pull the current op batch: re-render the pure tree, diff it against the
/// retained instances, consume the dirty bit. Handler ids are resolved
/// against this same tree, so rendering at pull time is what keeps the
/// event round-trip truthful.
pub fn[Model, Msg] WebDomApp::ops(self : WebDomApp[Model, Msg]) -> String {
  sync_platform_facts(self)
  self.dirty = false
  self.seq = self.seq + 1L
  let ops : Array[@core.Op] = []
  self.reconciler.render((self.view)(self.model), 0, ops)
  @core.ops_document_json_with_input_seq(ops, self.seq, self.input_seq)
}

///|
/// Resolve one backend event to its typed message and commit it through
/// the app's update function. Stale handler ids are ignored.
pub fn[Model, Msg] WebDomApp::event(
  self : WebDomApp[Model, Msg],
  handler_id : Int32,
  payload : String,
) -> Unit {
  let is_input = match self.reconciler.handler_event(handler_id) {
    Some(@core.Event::Input) => true
    _ => false
  }
  let msg = match self.reconciler.handler(handler_id) {
    Some(@core.Handler::Simple(m)) => Some(m)
    Some(@core.Handler::Text(f)) => Some(f(payload))
    Some(@core.Handler::Bool(f)) =>
      Some(f(payload == "true" || payload == "1"))
    Some(@core.Handler::Number(f)) =>
      Some(f(@core.event_number_payload(payload)))
    None => None
  }
  match msg {
    Some(m) => {
      if is_input {
        self.input_seq = self.input_seq + 1L
      }
      self.model = (self.update)(m, self.model)
      self.invalidate()
    }
    None => ()
  }
}

///|
/// Direct dispatch for entry-owned events (keyboard shortcuts, ticks).
pub fn[Model, Msg] WebDomApp::dispatch(
  self : WebDomApp[Model, Msg],
  msg : Msg,
) -> Unit {
  self.model = (self.update)(msg, self.model)
  self.invalidate()
}

///|
/// Observation helper for tests and debugging: the current model.
pub fn[Model, Msg] WebDomApp::get_model(self : WebDomApp[Model, Msg]) -> Model {
  self.model
}
