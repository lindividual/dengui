///|
/// The Madolumo demo's web entry: the composition root. Framework provides
/// mechanism (WebApp wiring), this file owns policy — which model, what
/// submit means, when to pin the scrollback to the bottom.

///|
let app : @webcanvas.WebApp[@madolumo.MadolumoModel, @madolumo.MadolumoMsg] = @webcanvas.WebApp::new(
  @madolumo.MadolumoModel::new(),
  @madolumo.madolumo_update,
  @madolumo.madolumo_view,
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
  app.wheel(x, y, delta_y)
}

///|
#export_name("deng_input")
pub fn deng_input(text : String) -> Unit {
  app.dispatch(@madolumo.MadolumoMsg::EditDraft(text))
}

///|
/// Sending a message pins the scrollback to the bottom — the sender
/// always wants to see what they just sent.
#export_name("deng_submit")
pub fn deng_submit() -> Unit {
  app.dispatch(@madolumo.MadolumoMsg::Send)
  app.scroll_to_bottom("messages")
}
