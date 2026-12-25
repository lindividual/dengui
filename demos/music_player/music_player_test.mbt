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

///|
test "Apple Music V3 covers library empty state, playback controls, seek input, and exports" {
  let session = @v3.Session::start(@music_player.music_app())

  // Library with favorites, then unfavorite both to reach empty state.
  assert_true(session.click("tab:library") is Ok(_))
  assert_true(session.has_text("2 saved track(s)"))
  assert_true(session.click("fav:t1") is Ok(_))
  assert_true(session.click("fav:t3") is Ok(_))
  assert_true(session.has_text("No Favorite Songs Yet"))
  assert_true(session.click("tab:listen_now") is Ok(_))

  // Playback controls & queue removal.
  assert_true(session.click("toggle_shuffle") is Ok(_))
  assert_true(session.click("cycle_repeat") is Ok(_))
  assert_true(session.has_text("Repeat: All"))
  assert_true(session.click("cycle_repeat") is Ok(_))
  assert_true(session.has_text("Repeat: One"))
  assert_true(session.click("cycle_repeat") is Ok(_))
  assert_true(session.has_text("Repeat: Off"))
  assert_true(session.click("seek_fwd") is Ok(_))
  assert_true(session.click("seek_back") is Ok(_))
  assert_true(session.click("prev") is Ok(_))
  assert_true(session.click("play:t4") is Ok(_))
  assert_true(session.click("tab:queue") is Ok(_))
  assert_true(session.click("dequeue:t2") is Ok(_))

  // Empty search state.
  assert_true(session.click("tab:search") is Ok(_))
  assert_true(session.type_text("search_query", "zzzz-no-match") is Ok(_))
  assert_true(session.has_text("No Matches"))

  // Open and close Now Playing modal.
  assert_true(session.click("open_now_playing") is Ok(_))
  assert_true(session.click("close_now_playing") is Ok(_))

  // Direct seek_to input decoding (including decimal, negative, and invalid).
  let app = session.app()
  assert_true(
    app.dispatch_json(
      "{\"type\":\"dengui.input\",\"action\":\"seek_to\",\"value\":\"90.5\"}",
    )
    is Ok(_),
  )
  assert_true(
    app.dispatch_json(
      "{\"type\":\"dengui.input\",\"action\":\"seek_to\",\"value\":\"-5\"}",
    )
    is Ok(_),
  )
  assert_true(
    app.dispatch_json(
      "{\"type\":\"dengui.input\",\"action\":\"seek_to\",\"value\":\"abc\"}",
    )
    is Ok(_),
  )
  assert_true(
    app.dispatch_json("{\"type\":\"dengui.action\",\"action\":\"unknown\"}")
    is Err(_),
  )
  assert_true(
    app.dispatch_json(
      "{\"type\":\"dengui.input\",\"action\":\"unknown\",\"value\":\"1\"}",
    )
    is Err(_),
  )
  assert_true(app.dispatch_json("{\"type\":\"dengui.other\"}") is Err(_))

  // Exported host bridge entry points.
  @music_player.deng_setup()
  assert_true(@music_player.deng_snapshot().contains("\"version\":3"))
  assert_true(
    @music_player.deng_dispatch(
      "{\"type\":\"dengui.action\",\"action\":\"toggle_play\"}",
    ).contains("\"rev\":"),
  )
  assert_true(
    @music_player.deng_dispatch("{\"type\":\"bad\"}").contains("\"error\":"),
  )
  assert_true(@music_player.deng_resolve(1, "{}").contains("\"version\":3"))
  assert_true(
    @music_player.deng_set_env(
      "{\"viewport_width\":390,\"viewport_height\":844,\"color_scheme\":\"dark\"}",
    ).contains("\"version\":3"),
  )
  assert_true(
    @music_player.deng_debug("{\"cmd\":\"reset\"}").contains("\"reset\""),
  )
  assert_true(
    @music_player.deng_debug("{\"cmd\":\"snapshot\"}").contains("\"version\":3"),
  )
}
