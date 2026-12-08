///|
/// Virtualization probe web canvas entry.

///|
let app : @webcanvas.WebApp[@virtualprobe.VirtualProbeModel, @virtualprobe.VirtualProbeMsg] = @webcanvas.WebApp::new(
  @virtualprobe.VirtualProbeModel::new(),
  @virtualprobe.virtualprobe_update,
  @virtualprobe.virtualprobe_view,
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
pub fn deng_input(_text : String) -> Unit {

}

///|
#export_name("deng_submit")
pub fn deng_submit() -> Unit {

}

///|
#export_name("deng_state")
pub fn deng_state() -> String {
  @virtualprobe.virtualprobe_state_json(app.get_model())
}
