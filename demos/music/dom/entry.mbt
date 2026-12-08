///|
/// The music demo's DOM backend entry: semantic ops over the shared protocol,
/// mirrored into real DOM nodes by dengui-dom.js. The state export is a small
/// validation surface for browser-driven geometry/input evidence; automation
/// remains free to use the product test ids rather than this debug export.

///|
let app : @webdom.WebDomApp[@music.MusicModel, @music.MusicMsg] = @webdom.WebDomApp::new(
  @music.MusicModel::new(),
  @music.music_update,
  @music.music_view,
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

///|
#export_name("deng_state")
pub fn deng_state() -> String {
  let model = app.get_model()
  @json.Json::object({
    "demo": "music",
    "backend": "webdom",
    "tracks": model.tracks.length(),
    "current_id": model.current_id,
    "playing": model.playing,
    "position": model.position,
    "playlist_scroll_offset": model.playlist_scroll_offset,
    "playlist_viewport_height": model.playlist_viewport_height,
  }).stringify()
}
