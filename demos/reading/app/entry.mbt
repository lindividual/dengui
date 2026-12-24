///|
#export_name("deng_setup")
pub fn setup() -> Unit { @entry.configure(fn() { @bridge.register_core(@reading.runtime()) }) }

///|
#export_name("deng_snapshot")
pub fn snapshot() -> String { @entry.snapshot() }

///|
#export_name("deng_dispatch")
pub fn dispatch(raw : String) -> String { @entry.dispatch(raw) }

///|
#export_name("deng_resolve")
pub fn resolve(id : Int32, raw : String) -> String { @entry.resolve(id, raw) }

///|
#export_name("deng_set_env")
pub fn set_env(raw : String) -> String { @entry.set_env(raw) }

///|
#export_name("deng_rows")
pub fn rows(key : String, offset : Int32, limit : Int32, generation : Int32) -> String { @entry.rows(key, offset, limit, generation) }

///|
#export_name("deng_debug")
pub fn debug(raw : String) -> String { @entry.debug(raw) }

///|
#export_name("deng_snapshot_bin")
pub fn snapshot_bin() -> Bytes { @entry.snapshot_bin() }

///|
#export_name("deng_dispatch_bin")
pub fn dispatch_bin(raw : Bytes) -> Bytes { @entry.dispatch_bin(raw) }

///|
#export_name("deng_resolve_bin")
pub fn resolve_bin(id : Int32, raw : Bytes) -> Bytes { @entry.resolve_bin(id, raw) }

///|
#export_name("deng_set_env_bin")
pub fn set_env_bin(raw : Bytes) -> Bytes { @entry.set_env_bin(raw) }

///|
#export_name("deng_rows_bin")
pub fn rows_bin(key : String, offset : Int32, limit : Int32, generation : Int32) -> Bytes { @entry.rows_bin(key, offset, limit, generation) }
