///|
/// The musics demo's macOS entry: composition root for the native shell.
/// Framework owns mechanism (the shell package's registry, dirty
/// tracking, measure injection); this file owns policy — what keys
/// mean, how fast the game ticks.

///|
priv struct MusicShellApp {
  canvas : @core.CanvasApp[@music.MusicModel, @music.MusicMsg]
}

///|
fn MusicShellApp::new() -> MusicShellApp {
  {
    canvas: @core.CanvasApp::new(
      @music.MusicModel::new(),
      @music.music_update,
      @music.music_view,
    ),
  }
}

///|
impl @shell.ShellApp for MusicShellApp with fn tap(self, x, y) {
  ignore(self.canvas.tap(x, y))
}

///|
impl @shell.ShellApp for MusicShellApp with fn wheel(
  self,
  x,
  y,
  delta_x,
  delta_y,
) {
  ignore(self.canvas.wheel_xy(x, y, delta_x, delta_y))
}

///|
impl @shell.ShellApp for MusicShellApp with fn pointer_move(self, x, y) {
  self.canvas.pointer_move(x, y)
}

///|
impl @shell.ShellApp for MusicShellApp with fn input(_self, text) {
  ignore(text)
}

///|
impl @shell.ShellApp for MusicShellApp with fn submit(_self) {

}

///|
impl @shell.ShellApp for MusicShellApp with fn key(_self, _name) {

}

///|
impl @shell.ShellApp for MusicShellApp with fn input_focused(_self) {

}

///|
impl @shell.ShellApp for MusicShellApp with fn render(
  self,
  width,
  height,
  measure,
) {
  @shell.render_canvas_frame(self.canvas, width, height, measure)
}

///|
// the instance the tick path shares with the registered app
let the_app : MusicShellApp = MusicShellApp::new()

///|
#export_name("deng_setup")
pub fn deng_setup() -> Unit {
  @shell.register(the_app)
  @shell.register_state_provider(fn() {
    let m = the_app.canvas.get_model()
    let t = @music.current_track(m)
    "{\"version\":1,\"demo\":\"music\",\"track\":" +
    m.current_id.to_string() +
    ",\"playing\":" +
    (if m.playing { "true" } else { "false" }) +
    ",\"position\":" +
    m.position.to_string() +
    ",\"tracks\":" +
    m.tracks.length().to_string() +
    ",\"playlist_scroll_offset\":" +
    m.playlist_scroll_offset.to_string() +
    ",\"playlist_viewport_height\":" +
    m.playlist_viewport_height.to_string() +
    ",\"title\":\"" +
    t.title +
    "\"}"
  })
  ignore(
    @shell.register_semantic_app(
      fn() { @music.music_view(the_app.canvas.get_model()) },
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
#export_name("deng_host_event")
pub fn deng_host_event(payload : String) -> Unit {
  @shell.host_event(payload)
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
  the_app.canvas.dispatch(@music.MusicMsg::Tick)
  @shell.invalidate()
}

///|
// Host-owned audio contract: the host reads the desired transport and
// pushes authoritative positions back. Hosts with a real audio service
// (web/macOS/iOS/Android) suppress the tick fallback above; the contract
// positions are continuous rather than half-second steps.
#export_name("deng_audio_intent")
pub fn deng_audio_intent() -> String {
  @music.music_audio_intent(the_app.canvas.get_model())
}

///|
#export_name("deng_audio_position")
pub fn deng_audio_position(position : Double) -> Unit {
  the_app.canvas.dispatch(@music.MusicMsg::PositionMirrored(position))
  @shell.invalidate()
}

///|
#export_name("deng_tick_interval_ms")
pub fn deng_tick_interval_ms() -> Int32 {
  500
}
