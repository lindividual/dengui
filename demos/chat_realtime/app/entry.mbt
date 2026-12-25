///|
#export_name("deng_setup")
pub fn deng_setup() -> Unit {
  @entry.configure(fn() { @chat_realtime.register() })
}

///|
#export_name("deng_snapshot")
pub fn deng_snapshot() -> String {
  @entry.snapshot()
}

///|
#export_name("deng_dispatch")
pub fn deng_dispatch(event_json : String) -> String {
  @entry.dispatch(event_json)
}

///|
#export_name("deng_resolve")
pub fn deng_resolve(effect_id : Int32, result_json : String) -> String {
  @entry.resolve(effect_id, result_json)
}

///|
#export_name("deng_set_env")
pub fn deng_set_env(env_json : String) -> String {
  @entry.set_env(env_json)
}

///|
#export_name("deng_debug")
pub fn deng_debug(command_json : String) -> String {
  @entry.debug(command_json)
}
