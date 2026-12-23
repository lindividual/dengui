///|
let ready : Ref[Bool] = { val: false }

///|
#export_name("deng_setup")
pub fn setup() -> Unit {
  if !ready.val {
    @bridge.register_core(@reading.runtime())
    ready.val = true
  }
}

///|
#export_name("deng_snapshot")
pub fn snapshot() -> String {
  setup()
  @bridge.snapshot()
}

///|
#export_name("deng_dispatch")
pub fn dispatch(raw : String) -> String {
  setup()
  @bridge.dispatch(raw)
}

///|
#export_name("deng_resolve")
pub fn resolve(id : Int32, raw : String) -> String {
  setup()
  @bridge.resolve(id, raw)
}

///|
#export_name("deng_set_env")
pub fn set_env(raw : String) -> String {
  setup()
  @bridge.set_env(raw)
}

///|
#export_name("deng_rows")
pub fn rows(key : String, offset : Int32, limit : Int32, generation : Int32) -> String {
  setup()
  @bridge.read_rows(key, offset, limit, generation)
}

///|
#export_name("deng_debug")
pub fn debug(raw : String) -> String {
  setup()
  @bridge.debug(raw)
}

///|
#export_name("deng_snapshot_bin")
pub fn snapshot_bin() -> Bytes {
  setup()
  @bridge.snapshot_bin()
}

///|
#export_name("deng_dispatch_bin")
pub fn dispatch_bin(raw : Bytes) -> Bytes {
  setup()
  @bridge.dispatch_bin(raw)
}

///|
#export_name("deng_resolve_bin")
pub fn resolve_bin(id : Int32, raw : Bytes) -> Bytes {
  setup()
  @bridge.resolve_bin(id, raw)
}

///|
#export_name("deng_set_env_bin")
pub fn set_env_bin(raw : Bytes) -> Bytes {
  setup()
  @bridge.set_env_bin(raw)
}

///|
#export_name("deng_rows_bin")
pub fn rows_bin(key : String, offset : Int32, limit : Int32, generation : Int32) -> Bytes {
  setup()
  @bridge.read_rows_bin(key, offset, limit, generation)
}
