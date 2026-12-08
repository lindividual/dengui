///|
/// The musics demo's web entry: composition root for the canvas web shell.

///|
let app : @webcanvas.WebApp[@music.MusicModel, @music.MusicMsg] = @webcanvas.WebApp::new(
  @music.MusicModel::new(),
  @music.music_update,
  @music.music_view,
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
#export_name("deng_audio_intent")
pub fn deng_audio_intent() -> String {
  @music.music_audio_intent(app.get_model())
}

///|
#export_name("deng_audio_position")
pub fn deng_audio_position(position : Double) -> Unit {
  app.dispatch(@music.MusicMsg::PositionMirrored(position))
}
