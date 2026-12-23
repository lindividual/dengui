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
  read_rows : (String, Int32, Int32, Int32) -> Json
  snapshot_bin : () -> Bytes
  dispatch_bin : (Bytes) -> Bytes
  resolve_bin : (Int32, Bytes) -> Bytes
  set_env_bin : (Bytes) -> Bytes
  read_rows_bin : (String, Int32, Int32, Int32) -> Bytes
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
/// Register an application specification as the active process runtime.
/// Returns the typed `@core.Core` handle for tests and embedders.
pub fn[Model, Event] register(
  spec : @core.AppSpec[Model, Event],
) -> @core.Core[Model, Event] {
  let core = @core.Core::new(spec)
  register_core(core)
  core
}

fn unregistered_bin() -> Bytes {
  @core.encode_binary_error("no dengui app registered")
}

///|
fn decode_bridge_utf8(bytes : Bytes) -> Result[String, Bytes] {
  let text = @utf8.decode(bytes) catch {
    _ => return Err(@core.encode_binary_error("invalid UTF-8 bridge input"))
  }
  Ok(text)
}

///|
/// Bind a fresh runtime before its first snapshot. For example, call
/// `@bridge.register_core(@core.Core::with_slices(spec, selectors))`
/// to use dependency-tracked projections through the same six exports.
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
    snapshot_bin: () => core.host_step_binary(Snapshot),
    dispatch_bin: fn(input) {
      match decode_bridge_utf8(input) {
        Ok(text) => core.host_step_binary(Dispatch(text))
        Err(err) => err
      }
    },
    resolve_bin: fn(id, result) {
      match decode_bridge_utf8(result) {
        Ok(text) => core.host_step_binary(Resolve(id, text))
        Err(err) => err
      }
    },
    set_env_bin: fn(env) {
      match decode_bridge_utf8(env) {
        Ok(text) => core.host_step_binary(SetEnvironment(text))
        Err(err) => err
      }
    },
    read_rows_bin: fn(key, offset, limit, generation) {
      core.read_rows_binary(key, offset~, limit~, generation~)
    },
  })
}

///|
/// Optional host binding for on-demand slices. Copy the generation from the
/// current descriptor, for example `@bridge.read_rows("feed", 0, 10, 1)`.
pub fn read_rows(
  key : String,
  offset : Int32,
  limit : Int32,
  generation : Int32,
) -> String {
  read_rows_value(key, offset, limit, generation).stringify()
}

///|
/// Same validated page for in-process renderers. Treat the result as
/// immutable. Copy it at the boundary to another runtime.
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

///|
/// Compact `DGW1` UTF-8/TLV binary production bridge functions.
pub fn snapshot_bin() -> Bytes {
  match current.val {
    Some(b) => (b.snapshot_bin)()
    None => unregistered_bin()
  }
}

///|
pub fn dispatch_bin(event_utf8 : Bytes) -> Bytes {
  match current.val {
    Some(b) => (b.dispatch_bin)(event_utf8)
    None => unregistered_bin()
  }
}

///|
pub fn resolve_bin(effect_id : Int32, result_utf8 : Bytes) -> Bytes {
  match current.val {
    Some(b) => (b.resolve_bin)(effect_id, result_utf8)
    None => unregistered_bin()
  }
}

///|
pub fn set_env_bin(env_utf8 : Bytes) -> Bytes {
  match current.val {
    Some(b) => (b.set_env_bin)(env_utf8)
    None => unregistered_bin()
  }
}

///|
pub fn read_rows_bin(
  key : String,
  offset : Int32,
  limit : Int32,
  generation : Int32,
) -> Bytes {
  match current.val {
    Some(b) => (b.read_rows_bin)(key, offset, limit, generation)
    None => unregistered_bin()
  }
}
