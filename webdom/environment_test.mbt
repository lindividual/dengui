///|
fn idle_update(_msg : Unit, model : Int) -> Int {
  model
}

///|
fn empty_view(_model : Int) -> Array[@core.Node[Unit]] {
  []
}

///|
test "web platform facts update typed environment and invalidate app" {
  let app = @webdom.WebDomApp::new(0, idle_update, empty_view)
  ignore(app.ops())
  assert_eq(app.is_dirty(), 0)

  @webdom.set_platform_info(
    "{\"version\":1,\"os\":\"web\",\"backend\":\"semantic\",\"host\":\"webdom\",\"viewport_width\":520,\"viewport_height\":720,\"scale\":1,\"lifecycle\":\"visible\",\"reduce_motion\":false,\"safe_area_top\":0,\"safe_area_bottom\":0,\"safe_area_leading\":0,\"safe_area_trailing\":0}",
  )
  assert_eq(app.is_dirty(), 1)
  let env = @webdom.environment()
  assert_eq(env.viewport_width, 520.0)
  assert_eq(env.viewport_height, 720.0)
  assert_eq(env.scale, 1.0)
  assert_eq(env.lifecycle, "visible")
  assert_true(!env.reduce_motion)
  assert_eq(env.host, "webdom")

  ignore(app.ops())
  @webdom.set_platform_info(
    "{\"version\":1,\"os\":\"web\",\"backend\":\"semantic\",\"host\":\"webdom\",\"viewport_width\":520,\"viewport_height\":720,\"scale\":1,\"lifecycle\":\"visible\",\"reduce_motion\":false,\"safe_area_top\":0,\"safe_area_bottom\":0,\"safe_area_leading\":0,\"safe_area_trailing\":0}",
  )
  assert_eq(app.is_dirty(), 0)

  @webdom.set_platform_info(
    "{\"version\":1,\"os\":\"web\",\"backend\":\"semantic\",\"host\":\"webdom\",\"viewport_width\":640,\"viewport_height\":500,\"scale\":2,\"lifecycle\":\"hidden\",\"reduce_motion\":true,\"safe_area_top\":0,\"safe_area_bottom\":0,\"safe_area_leading\":0,\"safe_area_trailing\":0}",
  )
  assert_eq(app.is_dirty(), 1)
  let updated = @webdom.environment()
  assert_eq(updated.viewport_width, 640.0)
  assert_eq(updated.viewport_height, 500.0)
  assert_eq(updated.scale, 2.0)
  assert_eq(updated.lifecycle, "hidden")
  assert_true(updated.reduce_motion)
}
