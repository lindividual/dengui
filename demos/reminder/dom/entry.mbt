///|
/// The reminder demo's DOM backend entry: semantic ops over the shared
/// protocol, mirrored into real DOM nodes by dengui-dom.js. Composition
/// root only — the shell owns nothing semantic.

///|
let app : @webdom.WebDomApp[@reminder.ReminderModel, @reminder.ReminderMsg] = @webdom.WebDomApp::new(
  @reminder.ReminderModel::new(),
  @reminder.reminder_update,
  @reminder.reminder_view,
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
