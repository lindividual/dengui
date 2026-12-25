///|
test "Apple Music V3 player passes headless audit, playback, search, queue, and Env switch" {
  let session = @v3.Session::start(@music_player.music_app())
  assert_true(session.has_text("Midnight Over Shibuya"))
  assert_true(session.audit().ok())

  // Play/Pause toggle and Next track (consumes Up Next queue first).
  assert_true(session.click("toggle_play") is Ok(_))
  assert_true(session.has_text("Pause"))
  assert_true(session.click("next") is Ok(_))
  assert_true(session.has_text("Rain on Omotesando"))
  assert_true(session.find_by_test_id("music-toast") is Some(_))
  assert_true(session.click("dismiss_toast") is Ok(_))
  assert_true(session.find_by_test_id("music-toast") is None)

  // Search filters catalog purely in MoonBit.
  assert_true(session.click("tab:search") is Ok(_))
  assert_true(session.type_text("search_query", "velvet") is Ok(_))
  assert_true(session.has_text("Velvet Espresso"))
  assert_false(session.has_text("Plastic Horizon"))

  // Queue tab renders Listening Activity chart + Up Next queue.
  assert_true(session.click("enqueue:t3") is Ok(_))
  assert_true(session.click("tab:queue") is Ok(_))
  assert_true(session.find_by_test_id("listening-chart") is Some(_))
  assert_true(session.has_text("1. Velvet Espresso"))

  // Now Playing modal mounts Lyrics + CustomSlot audio_waveform.
  assert_true(session.click("open_now_playing") is Ok(_))
  assert_true(session.find_by_test_id("waveform-slot") is Some(_))

  // Responsive Env switch updates shell from Wide to Compact cleanly.
  let compact_frame = session.set_viewport(375.0, 812.0)
  assert_true(compact_frame.ops.length() > 0)
  assert_true(session.has_text("Music · Compact"))
  assert_true(session.audit().ok())
}
