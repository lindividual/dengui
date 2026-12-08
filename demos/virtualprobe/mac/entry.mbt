///|
/// Native composition root for the virtualization probe. The same shared
/// view/model serve the canvas shell and the semantic mirror registration.

///|
priv struct VirtualProbeShellApp {
  canvas : @core.CanvasApp[@virtualprobe.VirtualProbeModel, @virtualprobe.VirtualProbeMsg]
}

///|
fn VirtualProbeShellApp::new() -> VirtualProbeShellApp {
  {
    canvas: @core.CanvasApp::new(
      @virtualprobe.VirtualProbeModel::new(),
      @virtualprobe.virtualprobe_update,
      @virtualprobe.virtualprobe_view,
    ),
  }
}

///|
impl @shell.ShellApp for VirtualProbeShellApp with fn tap(self, x, y) {
  ignore(self.canvas.tap(x, y))
}

///|
impl @shell.ShellApp for VirtualProbeShellApp with fn wheel(self, x, y, delta_x, delta_y) {
  ignore(self.canvas.wheel_xy(x, y, delta_x, delta_y))
}

///|
impl @shell.ShellApp for VirtualProbeShellApp with fn pointer_move(self, x, y) {
  self.canvas.pointer_move(x, y)
}

///|
impl @shell.ShellApp for VirtualProbeShellApp with fn input(_self, _text) {

}

///|
impl @shell.ShellApp for VirtualProbeShellApp with fn submit(_self) {

}

///|
impl @shell.ShellApp for VirtualProbeShellApp with fn key(_self, _name) {

}

///|
impl @shell.ShellApp for VirtualProbeShellApp with fn input_focused(_self) {

}

///|
impl @shell.ShellApp for VirtualProbeShellApp with fn render(
  self,
  width,
  height,
  measure,
) {
  @shell.render_canvas_frame(self.canvas, width, height, measure)
}

///|
let the_app : VirtualProbeShellApp = VirtualProbeShellApp::new()

///|
#export_name("deng_setup")
pub fn deng_setup() -> Unit {
  @shell.register(the_app)
  @shell.register_state_provider(fn() {
    @virtualprobe.virtualprobe_state_json(the_app.canvas.get_model())
  })
  ignore(
    @shell.register_semantic_app(
      fn() { @virtualprobe.virtualprobe_view(the_app.canvas.get_model()) },
      fn(msg) { the_app.canvas.dispatch(msg) },
    ),
  )
  @shell.register_canvas_automation(the_app.canvas)
}

///|
#export_name("deng_ops")
pub fn deng_ops() -> String {
  @shell.semantic_ops_json()
}

///|
#export_name("deng_ui_event")
pub fn deng_ui_event(handler_id : Int32, payload : String) -> Unit {
  @shell.semantic_event(handler_id, payload)
}

///|
#export_name("deng_semantic_key")
pub fn deng_semantic_key(name : String) -> Unit {
  @shell.semantic_key(name)
}

///|
#export_name("deng_semantic_input_focused")
pub fn deng_semantic_input_focused() -> Unit {
  @shell.semantic_input_focused()
}

///|
#export_name("deng_draw_ack")
pub fn deng_draw_ack(seq : Int64) -> Unit {
  @shell.draw_ack(seq)
}

///|
#export_name("deng_output_ack")
pub fn deng_output_ack(seq : Int64, stage : Int32) -> Unit {
  @shell.output_ack_stage(seq, stage)
}

///|
#export_name("deng_host_event")
pub fn deng_host_event(payload : String) -> Unit {
  @shell.host_event(payload)
}

///|
#export_name("deng_geometry_flush")
pub fn deng_geometry_flush(output_seq : Int64, revision : Int64) -> Unit {
  @shell.note_native_geometry_flush(output_seq, revision)
}

///|
#export_name("deng_debug_command")
pub fn deng_debug_command(line : String) -> String {
  @shell.handle_debug_command(line)
}

///|
#export_name("deng_platform_info")
pub fn deng_platform_info(json : String) -> Unit {
  @shell.set_platform_info(json)
}

///|
#export_name("deng_frame")
pub fn deng_frame(width : Double, height : Double) -> String {
  @shell.handle_frame(width, height)
}

///|
#export_name("deng_dirty")
pub fn deng_dirty() -> Int32 {
  @shell.is_dirty()
}

///|
#export_name("deng_tap")
pub fn deng_tap(x : Double, y : Double) -> Unit {
  @shell.handle_tap(x, y)
}

///|
#export_name("deng_pointer_move")
pub fn deng_pointer_move(x : Double, y : Double) -> Int32 {
  if @shell.handle_pointer_move(x, y) {
    1
  } else {
    0
  }
}

///|
#export_name("deng_wheel")
pub fn deng_wheel(x : Double, y : Double, delta_y : Double) -> Unit {
  @shell.handle_wheel(x, y, 0.0, delta_y)
}

///|
#export_name("deng_wheel_xy")
pub fn deng_wheel_xy(
  x : Double,
  y : Double,
  delta_x : Double,
  delta_y : Double,
) -> Unit {
  @shell.handle_wheel(x, y, delta_x, delta_y)
}

///|
#export_name("deng_input")
pub fn deng_input(text : String) -> Unit {
  @shell.handle_input(text)
}

///|
#export_name("deng_submit")
pub fn deng_submit() -> Unit {
  @shell.handle_submit()
}

///|
#export_name("deng_key")
pub fn deng_key(name : String) -> Unit {
  @shell.handle_key(name)
}

///|
#export_name("deng_input_focused")
pub fn deng_input_focused() -> Unit {
  @shell.handle_input_focused()
}

///|
#export_name("deng_tick")
pub fn deng_tick() -> Unit {

}

///|
#export_name("deng_tick_interval_ms")
pub fn deng_tick_interval_ms() -> Int32 {
  0
}

///|
#export_name("deng_audio_intent")
pub fn deng_audio_intent() -> String {
  ""
}

///|
#export_name("deng_audio_position")
pub fn deng_audio_position(_position : Double) -> Unit {

}
