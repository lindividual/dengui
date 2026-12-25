///|
let ready : Ref[Bool] = { val: false, }

///|
#export_name("configureRows")
pub fn configure_rows(count : Int32) -> Unit {
  configure_feed(count, false, false)
}

///|
#export_name("configureFeed")
pub fn configure_feed(count : Int32, paged : Bool, open_feed : Bool) -> Unit {
  if !ready.val {
    @bridge.register_core(@dashboard.runtime(count, paged~, open_feed~))
    ready.val = true
  }
}

///|
#export_name("deng_rows")
pub fn rows(
  key : String,
  offset : Int32,
  limit : Int32,
  generation : Int32,
) -> String {
  setup()
  @bridge.read_rows(key, offset, limit, generation)
}

///|
#export_name("deng_setup")
pub fn setup() -> Unit {
  configure_rows(30)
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
#export_name("deng_debug")
pub fn debug(raw : String) -> String {
  setup()
  @bridge.debug(raw)
}
