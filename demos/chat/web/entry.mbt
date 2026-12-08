///|
/// The chat demo's web entry: the composition root. Framework provides
/// mechanism (WebApp wiring), this file owns policy — which model, what
/// submit means, when to pin the scrollback to the bottom.

///|
let app : @webcanvas.WebApp[@chat.ChatModel, @chat.ChatMsg] = @webcanvas.WebApp::new(
  @chat.ChatModel::new(),
  @chat.chat_update,
  @chat.chat_view,
)

///|
#export_name("deng_frame")
pub fn deng_frame(width : Double, height : Double) -> String {
  app.frame(width, height)
}

///|
#export_name("deng_dirty")
pub fn deng_dirty() -> Int32 {
  app.is_dirty()
}

///|
#export_name("deng_tap")
pub fn deng_tap(x : Double, y : Double) -> Unit {
  app.tap(x, y)
}

///|
#export_name("deng_wheel")
pub fn deng_wheel(x : Double, y : Double, delta_y : Double) -> Unit {
  app.wheel(x, y, 0.0, delta_y)
}

///|
#export_name("deng_wheel_xy")
pub fn deng_wheel_xy(
  x : Double,
  y : Double,
  delta_x : Double,
  delta_y : Double,
) -> Unit {
  app.wheel(x, y, delta_x, delta_y)
}

///|
#export_name("deng_pointer_move")
pub fn deng_pointer_move(x : Double, y : Double) -> Int32 {
  app.pointer_move(x, y)
}

///|
#export_name("deng_input")
pub fn deng_input(text : String) -> Unit {
  app.dispatch(@chat.ChatMsg::EditDraft(text))
}

///|
/// Sending a message pins the scrollback to the bottom — the sender
/// always wants to see what they just sent.
#export_name("deng_submit")
pub fn deng_submit() -> Unit {
  app.dispatch(@chat.ChatMsg::Send)
  app.scroll_to_bottom("messages")
}
