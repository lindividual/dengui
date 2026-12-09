///|
/// Process-level type-erased registry connecting any `@core.AppSpec[Model, Event]`
/// to the 6-function foreign ABI (`snapshot`, `dispatch`, `resolve`, `set_env`,
/// `debug`, plus app-supplied `setup`). Target-independent: compiles identically
/// for native C-ABI and JS ESM.
priv struct Binding {
  snapshot : () -> String
  dispatch : (String) -> String
  resolve : (Int32, String) -> String
  set_env : (String) -> String
  debug : (String) -> String
}

///|
let current : Ref[Binding?] = { val: None, }

///|
fn unregistered_json() -> String {
  Json::object({
    "version": Json::number(2.0),
    "ok": Json::boolean(false),
    "error": Json::string("no dengui app registered"),
  }).stringify()
}

///|
/// Register an application specification as the active process runtime.
/// Returns the typed `@core.Core` handle for tests and embedders.
pub fn[Model, Event] register(
  spec : @core.AppSpec[Model, Event],
) -> @core.Core[Model, Event] {
  let core = @core.Core::new(spec)
  current.val = Some({
    snapshot: fn() { core.snapshot().to_json_string() },
    dispatch: fn(event_json) {
      match core.dispatch_json(event_json) {
        Ok(step) => step.to_json_string()
        Err(msg) =>
          Json::object({
            "version": Json::number(2.0),
            "ok": Json::boolean(false),
            "error": Json::string(msg),
          }).stringify()
      }
    },
    resolve: fn(effect_id, result_json) {
      core.resolve(effect_id, result_json).to_json_string()
    },
    set_env: fn(env_json) { core.set_env_json(env_json).to_json_string() },
    debug: fn(command_json) { core.debug_command(command_json) },
  })
  core
}

///|
pub fn snapshot() -> String {
  match current.val {
    Some(b) => (b.snapshot)()
    None => unregistered_json()
  }
}

///|
pub fn dispatch(event_json : String) -> String {
  match current.val {
    Some(b) => (b.dispatch)(event_json)
    None => unregistered_json()
  }
}

///|
pub fn resolve(effect_id : Int32, result_json : String) -> String {
  match current.val {
    Some(b) => (b.resolve)(effect_id, result_json)
    None => unregistered_json()
  }
}

///|
pub fn set_env(env_json : String) -> String {
  match current.val {
    Some(b) => (b.set_env)(env_json)
    None => unregistered_json()
  }
}

///|
pub fn debug(command_json : String) -> String {
  match current.val {
    Some(b) => (b.debug)(command_json)
    None => unregistered_json()
  }
}
