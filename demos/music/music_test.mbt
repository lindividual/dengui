///|
test "tick advances position only while playing" {
  let m0 = MusicModel::new()
  let paused = music_update(Tick, m0)
  assert_eq(paused.position, 0.0)
  let playing = music_update(TogglePlay, m0)
  let ticked = music_update(Tick, playing)
  assert_eq(ticked.position, 0.5)
}

///|
test "playback clamps at track end and stops" {
  let m0 = { ..MusicModel::new(), playing: true, position: 29.8 }
  let end = music_update(Tick, m0)
  assert_eq(end.position, 30.0)
  assert_eq(end.playing, false)
}

///|
test "active lyric follows the playback head" {
  let track = MusicModel::new().tracks[0]
  assert_eq(active_lyric(track, 0.0), 0)
  assert_eq(active_lyric(track, 5.9), 0)
  assert_eq(active_lyric(track, 6.0), 1)
  assert_eq(active_lyric(track, 25.0), 4)
}

///|
test "next and prev move within the playlist" {
  let m0 = MusicModel::new()
  let m1 = music_update(NextTrack, m0)
  assert_eq(m1.current, 1)
  assert_eq(m1.position, 0.0)
  let m2 = music_update(PrevTrack, m1)
  assert_eq(m2.current, 0)
  let wrapped = music_update(NextTrack, { ..m0, current: 2 })
  assert_eq(wrapped.current, 0)
}

///|
test "prev restarts the track when deep into it" {
  let m0 = { ..MusicModel::new(), current: 1, position: 10.0 }
  let m1 = music_update(PrevTrack, m0)
  assert_eq(m1.current, 1)
  assert_eq(m1.position, 0.0)
}
