///|
/// Shared foreign-library entrypoint for Madolumo Chat Realtime vertical slice
/// across iOS (`DenguiCore.xcframework`) and Web JS ESM (`dist/web/chat`).
let initialized : Ref[Bool] = { val: false, }

///|
fn ensure_init() -> Unit {
  if !initialized.val {
    initialized.val = true
    @chat_realtime.register()
  }
}

///|
#export_name("deng_setup")
pub fn deng_setup() -> Unit {
  ensure_init()
}

///|
#export_name("deng_snapshot")
pub fn deng_snapshot() -> String {
  ensure_init()
  @bridge.snapshot()
}

///|
#export_name("deng_dispatch")
pub fn deng_dispatch(event_json : String) -> String {
  ensure_init()
  @bridge.dispatch(event_json)
}

///|
#export_name("deng_resolve")
pub fn deng_resolve(effect_id : Int32, result_json : String) -> String {
  ensure_init()
  @bridge.resolve(effect_id, result_json)
}

///|
#export_name("deng_set_env")
pub fn deng_set_env(env_json : String) -> String {
  ensure_init()
  @bridge.set_env(env_json)
}

///|
#export_name("deng_debug")
pub fn deng_debug(command_json : String) -> String {
  ensure_init()
  @bridge.debug(command_json)
}
