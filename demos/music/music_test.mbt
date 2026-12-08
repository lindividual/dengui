///|
test "tick advances position only while playing" {
  let m0 = @music.MusicModel::new()
  let paused = @music.music_update(@music.MusicMsg::Tick, m0)
  assert_eq(paused.position, 0.0)
  let playing = @music.music_update(@music.MusicMsg::TogglePlay, m0)
  let ticked = @music.music_update(@music.MusicMsg::Tick, playing)
  assert_eq(ticked.position, 0.5)
}

///|
test "playback clamps at track end and stops" {
  let m0 = { ..@music.MusicModel::new(), playing: true, position: 29.8, }
  let end = @music.music_update(@music.MusicMsg::Tick, m0)
  assert_eq(end.position, 30.0)
  assert_eq(end.playing, false)
}

///|
test "mirrored position replaces the model position" {
  let m0 = { ..@music.MusicModel::new(), playing: true, position: 1.0, }
  let m1 = @music.music_update(@music.MusicMsg::PositionMirrored(2.25), m0)
  assert_eq(m1.position, 2.25)
  assert_eq(m1.playing, true)
}

///|
test "mirrored position clamps and ends playback" {
  let m0 = { ..@music.MusicModel::new(), playing: true, position: 29.0, }
  let end = @music.music_update(@music.MusicMsg::PositionMirrored(30.1), m0)
  assert_eq(end.position, 30.0)
  assert_eq(end.playing, false)
  let negative = @music.music_update(
    @music.MusicMsg::PositionMirrored(-1.0),
    m0,
  )
  assert_eq(negative.position, 0.0)
}

///|
test "play after track end restarts the track" {
  let m0 = { ..@music.MusicModel::new(), playing: false, position: 30.0, }
  let replay = @music.music_update(@music.MusicMsg::TogglePlay, m0)
  assert_eq(replay.playing, true)
  assert_eq(replay.position, 0.0)
}

///|
test "audio intent exposes the transport contract" {
  let model = { ..@music.MusicModel::new(), playing: true, position: 2.5, }
  let parsed = @json.parse(@music.music_audio_intent(model)) catch {
    _ => fail("bad audio intent json")
  }
  guard parsed is Object(obj) else { fail("audio intent is not an object") }
  match obj.get("track") {
    Some(Number(n, ..)) => assert_eq(n, 1.0)
    _ => fail("audio intent missing track")
  }
  match obj.get("playing") {
    Some(True) => ()
    _ => fail("audio intent missing playing")
  }
  match obj.get("position") {
    Some(Number(n, ..)) => assert_eq(n, 2.5)
    _ => fail("audio intent missing position")
  }
  match obj.get("position_revision") {
    Some(Number(n, ..)) => assert_eq(n, 0.0)
    _ => fail("audio intent missing position revision")
  }
  match obj.get("duration") {
    Some(Number(n, ..)) => assert_eq(n, 30.0)
    _ => fail("audio intent missing duration")
  }
}

///|
test "only explicit position resets advance the position revision" {
  let m0 = @music.MusicModel::new()
  let mirrored = @music.music_update(@music.MusicMsg::PositionMirrored(2.0), m0)
  assert_eq(mirrored.position_revision, 0)
  let paused = @music.music_update(@music.MusicMsg::TogglePlay, {
    ..mirrored,
    playing: true,
  })
  assert_eq(paused.position_revision, 0)
  let next = @music.music_update(@music.MusicMsg::NextTrack, paused)
  assert_eq(next.position_revision, 1)
  let replay = @music.music_update(@music.MusicMsg::TogglePlay, {
    ..paused,
    position: 30.0,
  })
  assert_eq(replay.position_revision, 1)
}

///|
test "active lyric follows the playback head" {
  let track = @music.MusicModel::new().tracks[0]
  assert_eq(@music.active_lyric(track, 0.0), 0)
  assert_eq(@music.active_lyric(track, 5.9), 0)
  assert_eq(@music.active_lyric(track, 6.0), 1)
  assert_eq(@music.active_lyric(track, 25.0), 4)
}

///|
test "next and prev move within the playlist by stable track identity" {
  let m0 = @music.MusicModel::new()
  let m1 = @music.music_update(@music.MusicMsg::NextTrack, m0)
  assert_eq(m1.current_id, 2)
  assert_eq(m1.position, 0.0)
  let m2 = @music.music_update(@music.MusicMsg::PrevTrack, m1)
  assert_eq(m2.current_id, 1)
  let last_id = m0.tracks[m0.tracks.length() - 1].id
  let wrapped = @music.music_update(@music.MusicMsg::NextTrack, {
    ..m0,
    current_id: last_id,
  })
  assert_eq(wrapped.current_id, 1)
}

///|
test "prev restarts the track when deep into it" {
  let m0 = { ..@music.MusicModel::new(), current_id: 2, position: 10.0, }
  let m1 = @music.music_update(@music.MusicMsg::PrevTrack, m0)
  assert_eq(m1.current_id, 2)
  assert_eq(m1.position, 0.0)
}

///|
test "library sync preserves the current track across reorder" {
  let m0 = {
    ..@music.music_update(
      @music.MusicMsg::SelectTrack(2),
      @music.MusicModel::new(),
    ),
    position: 4.0,
  }
  let reordered = m0.tracks.copy()
  let moved = reordered.remove(1)
  reordered.insert(8, moved)
  let synced = @music.music_update(@music.MusicMsg::SyncLibrary(reordered), m0)
  assert_eq(synced.current_id, 2)
  assert_eq(synced.position, 4.0)
  assert_eq(synced.playing, true)
  assert_eq(synced.position_revision, m0.position_revision)
  assert_eq(@music.current_track(synced).title, "Paper Boats")
}

///|
test "library sync resets playback when the current track is removed" {
  let m0 = {
    ..@music.music_update(
      @music.MusicMsg::SelectTrack(2),
      @music.MusicModel::new(),
    ),
    position: 4.0,
  }
  let remaining = m0.tracks.copy()
  ignore(remaining.remove(1))
  let synced = @music.music_update(@music.MusicMsg::SyncLibrary(remaining), m0)
  assert_eq(synced.current_id, 1)
  assert_eq(synced.position, 0.0)
  assert_eq(synced.playing, false)
  assert_eq(synced.position_revision, m0.position_revision + 1)
}

///|
fn collect_playlist_keys(
  node : @core.Node[@music.MusicMsg],
  out : Array[String],
) -> Unit {
  if node.key.has_prefix("music.track.key.") {
    out.push(node.key)
  }
  for child in node.children {
    collect_playlist_keys(child, out)
  }
}

///|
fn playlist_keys(model : @music.MusicModel) -> Array[String] {
  let keys : Array[String] = []
  for root in @music.music_view(model) {
    collect_playlist_keys(root, keys)
  }
  keys
}

///|
fn has_key(keys : Array[String], wanted : String) -> Bool {
  for key in keys {
    if key == wanted {
      return true
    }
  }
  false
}

///|
fn track_key(id : Int32) -> String {
  "music.track.key." + id.to_string()
}

///|
fn collect_test_ids(
  node : @core.Node[@music.MusicMsg],
  out : Array[String],
) -> Unit {
  for prop in node.props {
    if prop is @core.TestId(id) {
      out.push(id)
    }
  }
  for child in node.children {
    collect_test_ids(child, out)
  }
}

///|
test "virtualized playlist preserves stable automation surface" {
  let ids : Array[String] = []
  for root in @music.music_view(@music.MusicModel::new()) {
    collect_test_ids(root, ids)
  }
  for
    expected in [
      "music.root", "music.sidebar", "music.library.title", "music.playlist", "music.playlist.scroll",
      "music.track.0", "music.track.1", "music.track.2", "music.main", "music.title",
      "music.artist", "music.controls", "music.playpause",
    ] {
    assert_true(has_key(ids, expected))
  }
}

///|
test "large library materializes only the initial fixed-pitch window" {
  let model = @music.MusicModel::new()
  assert_eq(model.tracks.length(), 120)
  let keys = playlist_keys(model)
  assert_eq(keys.length(), 12)
  assert_eq(keys[0], track_key(1))
  assert_eq(keys[11], track_key(12))
  assert_false(has_key(keys, track_key(13)))
}

///|
test "playlist scroll readback moves the materialized keyed window" {
  let model = @music.music_update(
    @music.MusicMsg::PlaylistScrolled(300.0),
    @music.MusicModel::new(),
  )
  let keys = playlist_keys(model)
  assert_eq(keys.length(), 14)
  assert_eq(keys[0], track_key(5))
  assert_true(has_key(keys, track_key(18)))
  assert_false(has_key(keys, track_key(1)))
  assert_false(has_key(keys, track_key(19)))
}

///|
test "playlist viewport correction and resize change the materialized window" {
  let model = @music.music_update(
    @music.MusicMsg::PlaylistViewportChanged(260.0),
    @music.MusicModel::new(),
  )
  let compact_keys = playlist_keys(model)
  assert_eq(compact_keys.length(), 8)
  assert_true(has_key(compact_keys, track_key(8)))
  assert_false(has_key(compact_keys, track_key(9)))

  let resized = @music.music_update(
    @music.MusicMsg::PlaylistViewportChanged(680.0),
    model,
  )
  let expanded_keys = playlist_keys(resized)
  assert_eq(expanded_keys.length(), 16)
  assert_true(has_key(expanded_keys, track_key(16)))
  assert_false(has_key(expanded_keys, track_key(17)))
}

///|
fn music_measure(
  text : String,
  size : Double,
  _bold : Bool,
  _max_w : Double,
) -> (Double, Double) {
  (text.length().to_double() * size * 0.5, size * 1.4)
}

///|
test "canvas wheel readback and viewport correction drive the product playlist" {
  let app = @core.CanvasApp::new(
    @music.MusicModel::new(),
    @music.music_update,
    @music.music_view,
  )
  ignore(app.render(700.0, music_measure, height=600.0))
  assert_true(app.drain_viewport_events())
  assert_true(app.get_model().playlist_viewport_height != 480.0)
  assert_false(app.drain_viewport_events())
  let tall_viewport = app.get_model().playlist_viewport_height
  ignore(app.render(700.0, music_measure, height=400.0))
  assert_true(app.drain_viewport_events())
  let compact_viewport = app.get_model().playlist_viewport_height
  assert_true(compact_viewport < tall_viewport)
  ignore(app.render(700.0, music_measure, height=400.0))

  assert_true(app.wheel_xy(100.0, 300.0, 0.0, 500.0))
  assert_true(app.get_model().playlist_scroll_offset > 0.0)
  assert_eq(
    app.scroll_offset("music.playlist.scroll"),
    app.get_model().playlist_scroll_offset,
  )
  ignore(app.render(700.0, music_measure, height=400.0))
  let keys = playlist_keys(app.get_model())
  assert_true(keys.length() < 30)
  assert_false(has_key(keys, track_key(1)))
}

///|
test "tapping a reordered playlist row selects its stable track identity" {
  let before = @music.MusicModel::new()
  let tracks = before.tracks.copy()
  let moved = tracks.remove(0)
  tracks.insert(5, moved)
  let app = @core.CanvasApp::new(before, @music.music_update, @music.music_view)
  app.dispatch(@music.MusicMsg::SyncLibrary(tracks))
  ignore(app.render(700.0, music_measure, height=600.0))
  assert_true(app.tap(100.0, 204.0))
  assert_eq(app.get_model().current_id, 4)
  assert_eq(app.get_model().playing, true)
}

///|
fn reconcile_ops(
  before : @music.MusicModel,
  after : @music.MusicModel,
) -> Array[@core.Op] {
  let reconciler : @core.Reconciler[@music.MusicMsg] = @core.Reconciler::new()
  let initial_ops : Array[@core.Op] = []
  reconciler.render(@music.music_view(before), 0, initial_ops)
  let ops : Array[@core.Op] = []
  reconciler.render(@music.music_view(after), 0, ops)
  ops
}

///|
fn virtual_row_op_counts(ops : Array[@core.Op]) -> (Int32, Int32, Int32) {
  let mut creates = 0
  let mut removes = 0
  let mut moves = 0
  for op in ops {
    match op {
      @core.Create(key~, ..) =>
        if key.has_prefix("music.track.key.") {
          creates = creates + 1
        }
      @core.Remove(..) => removes = removes + 1
      @core.Move(..) => moves = moves + 1
      _ => ()
    }
  }
  (creates, removes, moves)
}

///|
test "keyed playlist insertion reuses overlapping visible rows" {
  let before = @music.MusicModel::new()
  let inserted = { ..before.tracks[0], id: 999, title: "Inserted Signal", }
  let tracks = [inserted]
  for track in before.tracks {
    tracks.push(track)
  }
  let after = @music.music_update(@music.MusicMsg::SyncLibrary(tracks), before)
  assert_eq(after.tracks.length(), 121)
  let (creates, removes, _moves) = virtual_row_op_counts(
    reconcile_ops(before, after),
  )
  assert_eq(creates, 1)
  assert_eq(removes, 1)
}

///|
test "keyed playlist removal replaces only the window-boundary row" {
  let before = @music.MusicModel::new()
  let tracks = before.tracks.copy()
  ignore(tracks.remove(1))
  let after = @music.music_update(@music.MusicMsg::SyncLibrary(tracks), before)
  assert_eq(after.tracks.length(), 119)
  let (creates, removes, _moves) = virtual_row_op_counts(
    reconcile_ops(before, after),
  )
  assert_eq(creates, 1)
  assert_eq(removes, 1)
}

///|
test "keyed playlist reorder is one move without row replacement" {
  let before = @music.MusicModel::new()
  let tracks = before.tracks.copy()
  let moved = tracks.remove(0)
  tracks.insert(5, moved)
  let after = @music.music_update(@music.MusicMsg::SyncLibrary(tracks), before)
  let keys = playlist_keys(after)
  assert_eq(keys[0], track_key(2))
  assert_eq(keys[5], track_key(1))
  let (creates, removes, moves) = virtual_row_op_counts(
    reconcile_ops(before, after),
  )
  assert_eq(creates, 0)
  assert_eq(removes, 0)
  assert_eq(moves, 1)
}
