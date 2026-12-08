///|
/// Virtualization probe DOM entry: semantic ops plus a tiny state export
/// used by browser-driven real-input validation.

///|
let app : @webdom.WebDomApp[@virtualprobe.VirtualProbeModel, @virtualprobe.VirtualProbeMsg] = @webdom.WebDomApp::new(
  @virtualprobe.VirtualProbeModel::new(),
  @virtualprobe.virtualprobe_update,
  @virtualprobe.virtualprobe_view,
)

///|
#export_name("deng_ops")
pub fn deng_ops() -> String {
  app.ops()
}

///|
#export_name("deng_dirty")
pub fn deng_dirty() -> Int32 {
  app.is_dirty()
}

///|
#export_name("deng_ui_event")
pub fn deng_ui_event(handler_id : Int32, payload : String) -> Unit {
  app.event(handler_id, payload)
}

///|
#export_name("deng_platform_info")
pub fn deng_platform_info(json : String) -> Unit {
  @webdom.set_platform_info(json)
}

///|
#export_name("deng_state")
pub fn deng_state() -> String {
  @virtualprobe.virtualprobe_state_json(app.get_model())
}
