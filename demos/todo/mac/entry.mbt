///|
/// The todo demo's macOS entry: composition root for the native shell.
/// Framework owns mechanism (the shell package's registry, dirty
/// tracking, measure injection); this file owns policy — what keys
/// mean, how fast the game ticks.

///|
priv struct TodoShellApp {
  canvas : @core.CanvasApp[@todo.TodoModel, @todo.TodoMsg]
}

///|
fn TodoShellApp::new() -> TodoShellApp {
  {
    canvas: @core.CanvasApp::new(
      @todo.TodoModel::new(),
      @todo.todo_update,
      @todo.todo_view,
    ),
  }
}

///|
impl @shell.ShellApp for TodoShellApp with fn tap(self, x, y) {
  ignore(self.canvas.tap(x, y))
}

///|
impl @shell.ShellApp for TodoShellApp with fn wheel(self, x, y, delta_x, delta_y) {
  ignore(self.canvas.wheel_xy(x, y, delta_x, delta_y))
}

///|
impl @shell.ShellApp for TodoShellApp with fn pointer_move(self, x, y) {
  self.canvas.pointer_move(x, y)
}

///|
impl @shell.ShellApp for TodoShellApp with fn input(self, text) {
  self.canvas.dispatch(@todo.TodoMsg::EditDraft(text))
}

///|
impl @shell.ShellApp for TodoShellApp with fn submit(self) {
  self.canvas.dispatch(@todo.TodoMsg::Add)
}

///|
impl @shell.ShellApp for TodoShellApp with fn key(_self, _name) {

}

///|
impl @shell.ShellApp for TodoShellApp with fn input_focused(_self) {

}

///|
impl @shell.ShellApp for TodoShellApp with fn render(
  self,
  width,
  height,
  measure,
) {
  @shell.render_canvas_frame(self.canvas, width, height, measure)
}

///|
// the instance the tick path shares with the registered app
let the_app : TodoShellApp = TodoShellApp::new()

///|
#export_name("deng_setup")
pub fn deng_setup() -> Unit {
  @shell.register(the_app)
  @shell.register_state_provider(fn() {
    let m = the_app.canvas.get_model()
    let done = m.items.filter(fn(it) { it.done }).length()
    let filter = match m.filter {
      @todo.Filter::All => "all"
      @todo.Filter::Active => "active"
      @todo.Filter::Done => "done"
    }
    "{\"version\":1,\"demo\":\"todo\",\"items\":" +
    m.items.length().to_string() +
    ",\"done\":" +
    done.to_string() +
    ",\"draft_len\":" +
    m.draft.length().to_string() +
    ",\"filter\":\"" +
    filter +
    "\"}"
  })
  ignore(
    @shell.register_semantic_app(
      fn() { @todo.todo_view(the_app.canvas.get_model()) },
      fn(msg) { the_app.canvas.dispatch(msg) },
    ),
  )
  @shell.register_canvas_automation(the_app.canvas)
  @shell.register_host_event_handler(fn(payload) {
    the_app.canvas.dispatch(@todo.TodoMsg::AddHostItem(payload))
  })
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

}

///|
#export_name("deng_tick_interval_ms")
pub fn deng_tick_interval_ms() -> Int32 {
  0
}

///|
// No audio in this demo: the empty intent disables the host audio service,
// which is the same opt-out shape as deng_tick_interval_ms returning zero.
#export_name("deng_audio_intent")
pub fn deng_audio_intent() -> String {
  ""
}

///|
#export_name("deng_audio_position")
pub fn deng_audio_position(_position : Double) -> Unit {

}
