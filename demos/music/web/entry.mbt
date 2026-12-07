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
  app.wheel(x, y, delta_y)
}

///|


///|
#export_name("deng_tick")
pub fn deng_tick() -> Unit {
  app.dispatch(@music.MusicMsg::Tick)
}

///|
#export_name("deng_tick_interval_ms")
pub fn deng_tick_interval_ms() -> Int32 {
  500
}
