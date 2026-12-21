///|
let ready : Ref[Bool] = { val: false, }

///|
#export_name("deng_setup")
pub fn setup() -> Unit {
  if !ready.val {
    @bridge.register_core(@wallet.runtime())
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
#export_name("deng_debug")
pub fn debug(raw : String) -> String {
  setup()
  @bridge.debug(raw)
}

///|
#export_name("wallet_validate")
pub fn validate(base : String, message : String) -> String {
  @wallet.validate(base, message)
}
