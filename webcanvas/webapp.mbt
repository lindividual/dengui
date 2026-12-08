///|
/// The web canvas app: framework-owned wiring between a CanvasApp and
/// the host shell (dengui.js). Mirrors the native shell's architecture —
/// the shell is a dumb painter that forwards events and pulls frames
/// when dirty; everything semantic lives in MoonBit.
///
/// Entries (one per app) own the FFI export surface and the policy:
/// what a key means, whether there is a tick. This package owns the
/// mechanism: render, hit testing, dirty tracking.
pub(all) struct WebApp[Model, Msg] {
  app : @core.CanvasApp[Model, Msg]
  mut dirty : Bool
}

///|
pub fn[Model, Msg] WebApp::new(
  model : Model,
  update : (Msg, Model) -> Model,
  view : (Model) -> Array[@core.Node[Msg]],
) -> WebApp[Model, Msg] {
  { app: @core.CanvasApp::new(model, update, view), dirty: true, }
}

///|
/// Mark the frame stale. Called after every mutation — the shell's
/// only correct design is pulling when dirty.
pub fn[Model, Msg] WebApp::invalidate(self : WebApp[Model, Msg]) -> Unit {
  self.dirty = true
}

///|
pub fn[Model, Msg] WebApp::is_dirty(self : WebApp[Model, Msg]) -> Int32 {
  if self.dirty {
    1
  } else {
    0
  }
}

///|
/// Produce the frame JSON at the given size and clear the dirty flag.
pub fn[Model, Msg] WebApp::frame(
  self : WebApp[Model, Msg],
  width : Double,
  height : Double,
) -> String {
  self.dirty = false
  let frame = self.app.render(width, measure, height~)
  if self.app.drain_viewport_events() {
    self.invalidate()
  }
  @core.frame_json(frame)
}

///|
/// Hit test and dispatch. Invalidates only when a handler consumed
/// the tap — a tap on dead space changes nothing.
pub fn[Model, Msg] WebApp::tap(
  self : WebApp[Model, Msg],
  x : Double,
  y : Double,
) -> Unit {
  if self.app.tap(x, y) {
    self.invalidate()
  }
}

///|
pub fn[Model, Msg] WebApp::wheel(
  self : WebApp[Model, Msg],
  x : Double,
  y : Double,
  delta_x : Double,
  delta_y : Double,
) -> Unit {
  if self.app.wheel_xy(x, y, delta_x, delta_y) {
    self.invalidate()
  }
}

///|
/// Pointer motion for hover gestures. Returns FFI-friendly 1/0 so the
/// JavaScript shell can avoid a frame pull for movement over dead space.
pub fn[Model, Msg] WebApp::pointer_move(
  self : WebApp[Model, Msg],
  x : Double,
  y : Double,
) -> Int32 {
  if self.app.pointer_move(x, y) {
    self.invalidate()
    1
  } else {
    0
  }
}

///|
/// Direct message dispatch for entry-owned events (keys, ticks,
/// overlay input). Always invalidates: the entry dispatched because
/// it believes something changed.
pub fn[Model, Msg] WebApp::dispatch(
  self : WebApp[Model, Msg],
  msg : Msg,
) -> Unit {
  self.app.dispatch(msg)
  self.invalidate()
}

///|
/// Programmatic scroll control, forwarded — entries use it for
/// stick-to-bottom chat semantics.
pub fn[Model, Msg] WebApp::scroll_to_bottom(
  self : WebApp[Model, Msg],
  key : String,
) -> Unit {
  self.app.scroll_to_bottom(key)
}

///|
pub fn[Model, Msg] WebApp::get_model(self : WebApp[Model, Msg]) -> Model {
  self.app.get_model()
}
