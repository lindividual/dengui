///|
/// Shared foreign-library entrypoint for MoonBit apps. An app installs its
/// initializer once through `deng_setup`; the remaining bridge exports stay
/// identical across apps.
let ready : Ref[Bool] = { val: false }

///|
let initializer : Ref[(() -> Unit)?] = { val: None }

///|
pub fn configure(init : () -> Unit) -> Unit {
  if ready.val {
    return
  }
  initializer.val = Some(init)
  init()
  ready.val = true
}

///|
pub fn ensure_ready() -> Unit {
  guard !ready.val else { return }
  match initializer.val {
    Some(init) => {
      init()
      ready.val = true
    }
    None => ()
  }
}

///|
pub fn snapshot() -> String {
  ensure_ready()
  @bridge.snapshot()
}

///|
pub fn dispatch(event_json : String) -> String {
  ensure_ready()
  @bridge.dispatch(event_json)
}

///|
pub fn resolve(effect_id : Int32, result_json : String) -> String {
  ensure_ready()
  @bridge.resolve(effect_id, result_json)
}

///|
pub fn set_env(env_json : String) -> String {
  ensure_ready()
  @bridge.set_env(env_json)
}

///|
pub fn debug(command_json : String) -> String {
  ensure_ready()
  @bridge.debug(command_json)
}

///|
pub fn rows(
  key : String,
  offset : Int32,
  limit : Int32,
  generation : Int32,
) -> String {
  ensure_ready()
  @bridge.read_rows(key, offset, limit, generation)
}

///|
pub fn snapshot_bin() -> Bytes {
  ensure_ready()
  @bridge.snapshot_bin()
}

///|
pub fn dispatch_bin(raw : Bytes) -> Bytes {
  ensure_ready()
  @bridge.dispatch_bin(raw)
}

///|
pub fn resolve_bin(id : Int32, raw : Bytes) -> Bytes {
  ensure_ready()
  @bridge.resolve_bin(id, raw)
}

///|
pub fn set_env_bin(raw : Bytes) -> Bytes {
  ensure_ready()
  @bridge.set_env_bin(raw)
}

///|
pub fn rows_bin(
  key : String,
  offset : Int32,
  limit : Int32,
  generation : Int32,
) -> Bytes {
  ensure_ready()
  @bridge.read_rows_bin(key, offset, limit, generation)
}
