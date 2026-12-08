///|
test "environment parses flat Apple platform facts" {
  let env = @shell.parse_environment(
    "{\"os\":\"ios\",\"backend\":\"semantic\",\"host\":\"swiftui-uikit\",\"viewport_width\":393,\"viewport_height\":852,\"scale\":3,\"safe_area_top\":59,\"safe_area_bottom\":34,\"safe_area_leading\":0,\"safe_area_trailing\":0,\"keyboard_visible\":true,\"keyboard_bottom_inset\":280,\"lifecycle\":\"active\",\"reduce_motion\":true,\"horizontal_size_class\":\"compact\",\"vertical_size_class\":\"regular\"}",
  )
  assert_eq(env.viewport_width, 393.0)
  assert_eq(env.viewport_height, 852.0)
  assert_eq(env.scale, 3.0)
  assert_eq(env.safe_area_top, 59.0)
  assert_eq(env.safe_area_bottom, 34.0)
  assert_eq(env.lifecycle, "active")
  assert_true(env.keyboard_visible)
  assert_eq(env.keyboard_bottom_inset, 280.0)
  assert_true(env.reduce_motion)
  assert_eq(env.horizontal_size_class, "compact")
  assert_eq(env.vertical_size_class, "regular")
  assert_eq(env.safe_height(), 759.0)
}

///|
test "environment parses nested Android platform facts" {
  let env = @shell.parse_environment(
    "{\"version\":1,\"os\":\"android\",\"backend\":\"semantic\",\"host\":\"android-compose\",\"scene_phase\":\"active\",\"screen\":{\"width\":411.4,\"height\":891.2,\"scale\":2.6},\"safe_area\":{\"top\":24,\"right\":0,\"bottom\":16,\"left\":0},\"keyboard\":{\"visible\":true,\"bottom_inset\":301},\"font_scale\":1.15}",
  )
  assert_eq(env.viewport_width, 411.4)
  assert_eq(env.viewport_height, 891.2)
  assert_eq(env.scale, 2.6)
  assert_eq(env.safe_area_top, 24.0)
  assert_eq(env.safe_area_bottom, 16.0)
  assert_true(env.keyboard_visible)
  assert_eq(env.keyboard_bottom_inset, 301.0)
  assert_eq(env.font_scale, 1.15)
  assert_eq(env.lifecycle, "active")
  assert_eq(env.safe_height(), 851.2)
  assert_eq(env.safe_height_avoiding_keyboard(), 550.2)
}

///|
test "malformed environment facts fall back to defaults" {
  let env = @shell.parse_environment("not json")
  assert_eq(env.viewport_width, 0.0)
  assert_eq(env.viewport_height, 0.0)
  assert_eq(env.scale, 1.0)
  assert_eq(env.font_scale, 1.0)
  assert_true(!env.keyboard_visible)
}

///|
test "host platform facts update the typed application environment" {
  @shell.set_platform_info(
    "{\"os\":\"ios\",\"backend\":\"semantic\",\"viewport_width\":390,\"viewport_height\":844,\"safe_area_top\":47,\"safe_area_bottom\":34,\"keyboard_visible\":true,\"keyboard_bottom_inset\":260}",
  )
  let env = @shell.environment()
  assert_eq(env.viewport_width, 390.0)
  assert_eq(env.viewport_height, 844.0)
  assert_eq(env.safe_area_top, 47.0)
  assert_eq(env.safe_area_bottom, 34.0)
  assert_true(env.keyboard_visible)
  assert_eq(env.keyboard_bottom_inset, 260.0)
  assert_eq(env.safe_height_avoiding_keyboard(), 503.0)
}
