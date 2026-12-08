///|
test "environment parses flat web platform facts" {
  let env = @core.parse_environment(
    "{\"version\":1,\"os\":\"web\",\"backend\":\"semantic\",\"host\":\"webdom\",\"viewport_width\":640,\"viewport_height\":500,\"scale\":2,\"lifecycle\":\"hidden\",\"reduce_motion\":true,\"safe_area_top\":0,\"safe_area_bottom\":0,\"safe_area_leading\":0,\"safe_area_trailing\":0}",
  )
  assert_eq(env.viewport_width, 640.0)
  assert_eq(env.viewport_height, 500.0)
  assert_eq(env.scale, 2.0)
  assert_eq(env.lifecycle, "hidden")
  assert_true(env.reduce_motion)
  assert_eq(env.safe_area_top, 0.0)
  assert_eq(env.safe_area_bottom, 0.0)
  assert_eq(env.os, "web")
  assert_eq(env.backend, "semantic")
  assert_eq(env.host, "webdom")
}

///|
test "omitted web facts keep conservative typed defaults" {
  let env = @core.parse_environment(
    "{\"version\":1,\"os\":\"web\",\"backend\":\"semantic\",\"host\":\"webdom\",\"viewport_width\":640,\"viewport_height\":500,\"scale\":1,\"lifecycle\":\"visible\",\"reduce_motion\":false}",
  )
  assert_eq(env.keyboard_visible, false)
  assert_eq(env.keyboard_bottom_inset, 0.0)
  assert_eq(env.font_scale, 1.0)
  assert_eq(env.content_size_category, "")
  assert_eq(env.horizontal_size_class, "")
  assert_eq(env.vertical_size_class, "")
  assert_eq(env.safe_width(), 640.0)
  assert_eq(env.safe_height(), 500.0)
}
