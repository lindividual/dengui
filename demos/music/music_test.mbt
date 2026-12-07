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
test "next and prev move within the playlist" {
  let m0 = @music.MusicModel::new()
  let m1 = @music.music_update(@music.MusicMsg::NextTrack, m0)
  assert_eq(m1.current, 1)
  assert_eq(m1.position, 0.0)
  let m2 = @music.music_update(@music.MusicMsg::PrevTrack, m1)
  assert_eq(m2.current, 0)
  let wrapped = @music.music_update(@music.MusicMsg::NextTrack, {
    ..m0,
    current: 2,
  })
  assert_eq(wrapped.current, 0)
}

///|
test "prev restarts the track when deep into it" {
  let m0 = { ..@music.MusicModel::new(), current: 1, position: 10.0, }
  let m1 = @music.music_update(@music.MusicMsg::PrevTrack, m0)
  assert_eq(m1.current, 1)
  assert_eq(m1.position, 0.0)
}
