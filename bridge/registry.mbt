///|
/// Registers a single active app instance and exposes it through the
/// minimal 6-symbol + `read_rows` foreign ABI.
priv struct Binding {
  snapshot : () -> String
  dispatch : (String) -> String
  resolve : (Int32, String) -> String
  set_env : (String) -> String
  debug : (String) -> String
  read_rows : (String, Int32, Int32, Int32) -> Json
}

///|
let current : Ref[Binding?] = { val: None, }

///|
fn unregistered() -> Json {
  Json::object({
    "version": Json::number(2.0),
    "ok": Json::boolean(false),
    "error": Json::string("no dengui app registered"),
  })
}

///|
fn unregistered_json() -> String {
  unregistered().stringify()
}

///|
pub fn[Model, Event] register(
  spec : @core.AppSpec[Model, Event],
) -> @core.Core[Model, Event] {
  let core = @core.Core::new(spec)
  register_core(core)
  core
}

///|
pub fn[Model, Event] register_core(core : @core.Core[Model, Event]) -> Unit {
  current.val = Some({
    snapshot: () => core.host_step(Snapshot),
    dispatch: input => core.host_step(Dispatch(input)),
    resolve: (id, result) => core.host_step(Resolve(id, result)),
    set_env: env => core.host_step(SetEnvironment(env)),
    debug: fn(command_json) { core.debug_command(command_json) },
    read_rows: fn(key, offset, limit, generation) {
      match core.read_rows(key, offset~, limit~, generation~) {
        Ok(page) => page.to_json_value()
        Err(message) => Json::object({ "ok": false, "error": Json(message) })
      }
    },
  })
}

///|
pub fn read_rows(
  key : String,
  offset : Int32,
  limit : Int32,
  generation : Int32,
) -> String {
  read_rows_value(key, offset, limit, generation).stringify()
}

///|
pub fn read_rows_value(
  key : String,
  offset : Int32,
  limit : Int32,
  generation : Int32,
) -> Json {
  match current.val {
    Some(b) => (b.read_rows)(key, offset, limit, generation)
    None => unregistered()
  }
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
