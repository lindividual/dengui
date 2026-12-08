///|
/// Focused web platform-facts fixture. It is intentionally small: the browser
/// validation checks the typed shell state export while the rendered text
/// proves that platform-info updates invalidate and re-render the real tree.

///|
fn webenv_update(_msg : Unit, model : Int) -> Int {
  model
}

///|
fn webenv_view(_model : Int) -> Array[@core.Node[Unit]] {
  let env = @webdom.environment()
  [
    @core.column(
      [
        @core.text(
          "viewport=\{env.viewport_width}x\{env.viewport_height} scale=\{env.scale} lifecycle=\{env.lifecycle} reduce_motion=\{env.reduce_motion}",
        ).test_id("webenvfacts.summary"),
      ],
      props=[@core.Width(@core.Size::Fill), @core.Height(@core.Size::Fill)],
    ),
  ]
}

///|
let app : @webdom.WebDomApp[Int, Unit] = @webdom.WebDomApp::new(
  0,
  webenv_update,
  webenv_view,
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
  let env = @webdom.environment()
  @json.Json::object({
    "demo": "webenvfacts",
    "backend": "webdom",
    "viewport_width": env.viewport_width,
    "viewport_height": env.viewport_height,
    "scale": env.scale,
    "safe_area_top": env.safe_area_top,
    "safe_area_bottom": env.safe_area_bottom,
    "safe_area_leading": env.safe_area_leading,
    "safe_area_trailing": env.safe_area_trailing,
    "keyboard_visible": env.keyboard_visible,
    "keyboard_bottom_inset": env.keyboard_bottom_inset,
    "font_scale": env.font_scale,
    "content_size_category": env.content_size_category,
    "reduce_motion": env.reduce_motion,
    "horizontal_size_class": env.horizontal_size_class,
    "vertical_size_class": env.vertical_size_class,
    "lifecycle": env.lifecycle,
    "os": env.os,
    "shell_backend": env.backend,
    "host": env.host,
    "platform_json": @webdom.platform_info(),
  }).stringify()
}
