///|
test "Studio V3 faithfully replicates legacy v2-demo sections, shader slice, Kanban, reorder, and overlays" {
  let session = @v3.Session::start(@studio.studio_app())
  assert_true(session.audit().ok())

  // 1. Shader hero custom_slot + slice
  assert_true(session.find_by_test_id("shader-hero") is Some(_))
  assert_true(session.last_frame().slices.contains("shader_hero"))
  assert_true(session.click("tap_hero") is Ok(_))
  assert_true(session.click("cycle_shader") is Ok(_))
  assert_true(session.click("toggle_webgl") is Ok(_))
  assert_true(session.last_frame().slices.contains("shader_hero"))

  // 2. HostVar 3 interactive cards
  assert_true(session.find_by_test_id("card-hover") is Some(_))
  assert_true(session.find_by_test_id("card-press") is Some(_))
  assert_true(session.find_by_test_id("card-tilt") is Some(_))

  // 3. Kanban Drag & Drop (Todo / Done) + toggle / delete
  assert_true(session.has_text("待办 (2)"))
  assert_true(session.has_text("已完成 (1)"))
  assert_true(session.drop_on("move_task:done", "task_shader") is Ok(_))
  assert_true(session.has_text("待办 (1)"))
  assert_true(session.has_text("已完成 (2)"))
  assert_true(session.click("toggle_task:task_shader") is Ok(_))
  assert_true(session.has_text("待办 (2)"))
  assert_true(session.click("delete_task:task_dgw2") is Ok(_))
  assert_true(session.has_text("已完成 (0)"))

  // 4. Priority queue reorder (button + drag-and-drop)
  assert_true(session.find_by_test_id("prio-prio_nav") is Some(_))
  assert_true(session.click("prio_down:prio_nav") is Ok(_))
  assert_true(session.drop_on("reorder_prio:prio_nav", "prio_reorder") is Ok(_))

  // 5. Overlays: Sheet, Fullscreen, Popover, NavigationStack
  assert_true(session.click("open_sheet:modal") is Ok(_))
  assert_true(session.has_text("Sheet Inspector"))
  assert_true(session.click("close_sheet") is Ok(_))

  assert_true(session.click("open_sheet:fullscreen") is Ok(_))
  assert_true(session.has_text("Fullscreen Modal"))
  assert_true(session.click("close_sheet") is Ok(_))

  assert_true(session.click("open_popover") is Ok(_))
  assert_true(session.has_text("Anchored Popover"))
  assert_true(session.click("close_popover") is Ok(_))

  assert_true(session.click("nav_push") is Ok(_))
  assert_true(session.has_text("Navigation Level 1"))
  assert_true(session.click("nav_push") is Ok(_))
  assert_true(session.has_text("Navigation Level 2"))
  assert_true(session.click("nav_pop") is Ok(_))
  assert_true(session.has_text("Navigation Level 1"))
  assert_true(session.click("nav_pop") is Ok(_))

  // 6. Responsive compact viewport + final audit
  let compact_frame = session.set_viewport(375.0, 812.0)
  assert_true(compact_frame.ops.length() > 0)
  assert_true(session.audit().ok())
}
