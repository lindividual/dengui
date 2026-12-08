///|
/// Music: an Apple-Music-shaped player demo. It exercises a master-detail
/// playlist, transport controls, a position-driven progress bar, and
/// time-synced lyrics — the framework's first tick-driven semantic demo.

///|
pub(all) struct Lyric {
  t : Double
  text : String
}

///|
pub(all) struct Track {
  id : Int32
  title : String
  artist : String
  duration : Double
  hue : UInt32
  lyrics : Array[Lyric]
}

///|
pub(all) struct MusicModel {
  tracks : Array[Track]
  current_id : Int32
  playing : Bool
  position : Double
  position_revision : Int32
  playlist_scroll_offset : Double
  playlist_viewport_height : Double
}

///|
pub(all) enum MusicMsg {
  TogglePlay
  NextTrack
  PrevTrack
  SelectTrack(Int32)
  PositionMirrored(Double)
  Tick
  SyncLibrary(Array[Track])
  PlaylistScrolled(Double)
  PlaylistViewportChanged(Double)
}

///|
fn lyric(t : Double, text : String) -> Lyric {
  { t, text, }
}

///|
pub fn MusicModel::new() -> MusicModel {
  let tracks = [
    {
      id: 1,
      title: "Neon Skyline",
      artist: "Midnight Arcade",
      duration: 30.0,
      hue: 0xff5e5ce6,
      lyrics: [
        lyric(0.0, "City lights are waking up"),
        lyric(6.0, "Neon rivers down the boulevard"),
        lyric(12.0, "We drive until the signs dissolve"),
        lyric(18.0, "Every heartbeat synchronized"),
        lyric(24.0, "The skyline hums in violet blue"),
      ],
    },
    {
      id: 2,
      title: "Paper Boats",
      artist: "Elin Marr",
      duration: 24.0,
      hue: 0xff30b0c7,
      lyrics: [
        lyric(0.0, "Fold the map into a sail"),
        lyric(6.0, "Rivers know where paper goes"),
        lyric(12.0, "If the current turns too fast"),
        lyric(18.0, "I will meet you downstream, love"),
      ],
    },
    {
      id: 3,
      title: "Gravity Wells",
      artist: "Kepler Union",
      duration: 36.0,
      hue: 0xffff9f0a,
      lyrics: [
        lyric(0.0, "Orbiting a hollow sun"),
        lyric(9.0, "Gravity is just a habit"),
        lyric(18.0, "Let the ellipse carry you"),
        lyric(27.0, "Falling is a kind of flight"),
      ],
    },
  ]
  let title_words = [
    "Midnight Rain", "Golden Hour", "Violet Static", "Northern Lights", "Silver Tide",
    "Echo Boulevard", "Amber Waves", "Velvet Horizon", "Lucid Motion", "Solar Bloom",
    "Cassette Sky", "Velour Sunset",
  ]
  let artists = [
    "Midnight Arcade", "Elin Marr", "Kepler Union", "Aster Vale", "The Night Lines",
    "Cassia Blue", "Mono Harbor", "Iris Canyon",
  ]
  let hues = [
    0xff5e5ce6U, 0xff30b0c7U, 0xffff9f0aU, 0xffff375fU, 0xff0a84ffU, 0xff30d158U,
    0xffbf5af2U, 0xffff6482U,
  ]
  for i in 0..<117 {
    let title_index = i % title_words.length()
    let volume = i / title_words.length() + 1
    let title = title_words[title_index] + " " + volume.to_string()
    tracks.push({
      id: i + 4,
      title,
      artist: artists[(i * 3 + 1) % artists.length()],
      duration: 24.0 + (i * 7 % 25).to_double(),
      hue: hues[i % hues.length()],
      lyrics: [
        lyric(0.0, title + " begins"),
        lyric(6.0, "A steady pulse beneath the melody"),
        lyric(12.0, "The chorus opens into color"),
        lyric(18.0, "Echoes carry the final line"),
      ],
    })
  }
  {
    tracks,
    current_id: 1,
    playing: false,
    position: 0.0,
    position_revision: 0,
    playlist_scroll_offset: 0.0,
    playlist_viewport_height: 480.0,
  }
}

///|
fn track_index_for_id(tracks : Array[Track], id : Int32) -> Int32 {
  for i, track in tracks {
    if track.id == id {
      return i
    }
  }
  0
}

///|
fn track_id_exists(tracks : Array[Track], id : Int32) -> Bool {
  for track in tracks {
    if track.id == id {
      return true
    }
  }
  false
}

///|
pub fn current_track(model : MusicModel) -> Track {
  model.tracks[track_index_for_id(model.tracks, model.current_id)]
}

///|
pub fn music_update(msg : MusicMsg, model : MusicModel) -> MusicModel {
  match msg {
    TogglePlay =>
      if model.playing {
        { ..model, playing: false, }
      } else {
        let track = current_track(model)
        let restarting = model.position >= track.duration
        let position = if restarting { 0.0 } else { model.position }
        let position_revision = if restarting {
          model.position_revision + 1
        } else {
          model.position_revision
        }
        { ..model, playing: true, position, position_revision, }
      }
    NextTrack => {
      let current = track_index_for_id(model.tracks, model.current_id)
      let next = (current + 1) % model.tracks.length()
      {
        ..model,
        current_id: model.tracks[next].id,
        position: 0.0,
        position_revision: model.position_revision + 1,
      }
    }
    PrevTrack => {
      let n = model.tracks.length()
      let current = track_index_for_id(model.tracks, model.current_id)
      let prev = if model.position > 3.0 {
        current
      } else {
        (current + n - 1) % n
      }
      {
        ..model,
        current_id: model.tracks[prev].id,
        position: 0.0,
        position_revision: model.position_revision + 1,
      }
    }
    SelectTrack(id) =>
      if !track_id_exists(model.tracks, id) {
        model
      } else {
        {
          ..model,
          current_id: id,
          position: 0.0,
          playing: true,
          position_revision: model.position_revision + 1,
        }
      }
    PositionMirrored(position) => {
      let track = current_track(model)
      let clamped = if position < 0.0 {
        0.0
      } else if position > track.duration {
        track.duration
      } else {
        position
      }
      if clamped >= track.duration {
        { ..model, position: track.duration, playing: false, }
      } else {
        { ..model, position: clamped, }
      }
    }
    Tick => {
      if !model.playing {
        return model
      }
      let track = current_track(model)
      let next = model.position + 0.5
      if next >= track.duration {
        { ..model, position: track.duration, playing: false, }
      } else {
        { ..model, position: next, }
      }
    }
    SyncLibrary(tracks) =>
      if tracks.length() == 0 {
        model
      } else if track_id_exists(tracks, model.current_id) {
        { ..model, tracks, }
      } else {
        {
          ..model,
          tracks,
          current_id: tracks[0].id,
          playing: false,
          position: 0.0,
          position_revision: model.position_revision + 1,
        }
      }
    PlaylistScrolled(offset) => { ..model, playlist_scroll_offset: offset, }
    PlaylistViewportChanged(height) =>
      { ..model, playlist_viewport_height: height, }
  }
}

///|
/// The transport intent a host audio service reconciles against. The host
/// owns the real clock; the model only mirrors positions it is handed.
pub fn music_audio_intent(model : MusicModel) -> String {
  let track = current_track(model)
  @json.Json::object({
    "version": 1,
    "track": track.id,
    "playing": model.playing,
    "position": model.position,
    "position_revision": model.position_revision,
    "duration": track.duration,
  }).stringify()
}

///|
/// Index of the lyric line active at the track position: the last line
/// whose timestamp is not ahead of the playback head.
pub fn active_lyric(track : Track, position : Double) -> Int32 {
  let mut active = 0
  for i, line in track.lyrics {
    if line.t <= position {
      active = i
    }
  }
  active
}

///|
fn fmt_time(secs : Double) -> String {
  let total = secs.to_int()
  let m = total / 60
  let s = total % 60
  m.to_string() + ":" + (if s < 10 { "0" } else { "" }) + s.to_string()
}

///|
let ink : UInt32 = 0xff1d1b20

///|
let dim : UInt32 = 0xff6f6a75

///|
let faint : UInt32 = 0xffa09a89

///|
let sidebar_bg : UInt32 = 0xfff5f2ea

///|
fn circle_button_node(
  inner : @core.Node[MusicMsg],
  size : Double,
  msg : MusicMsg,
  test_id : String,
  bg~ : UInt32 = 0xffe8e4da,
) -> @core.Node[MusicMsg] {
  @core.zstack([inner], alignment=@core.Alignment::Center, props=[
    @core.Width(@core.Size::Px(size)),
    @core.Height(@core.Size::Px(size)),
    @core.CornerRadius(size / 2.0),
    @core.Background(bg),
  ])
  .on_click(msg)
  .test_id(test_id)
}

///|
/// Transport icons as vector shapes (Material icon paths, 24 viewport).
/// Font glyphs were the portability bug: coverage varies by platform and
/// U+23F8 is emoji-presentation by default, so Android painted a color
/// emoji tile. Vector paths render identically everywhere.
fn icon(path : String, size : Double, fg : UInt32) -> @core.Node[MusicMsg] {
  @core.shape(path, props=[
    @core.Width(@core.Size::Px(size)),
    @core.Height(@core.Size::Px(size)),
    @core.Color(fg),
  ])
}

///|
let icon_play = "M8 5v14l11-7z"

///|
let icon_pause = "M6 19h4V5H6v14zm8-14v14h4V5h-4z"

///|
let icon_prev = "M6 6h2v12H6zm3.5 6l8.5 6V6z"

///|
let icon_next = "M6 18l8.5-6L6 6v12zM16 6v12h2V6h-2z"

///|
fn icon_button(
  path : String,
  icon_size : Double,
  size : Double,
  msg : MusicMsg,
  test_id : String,
  bg~ : UInt32 = 0xffe8e4da,
  fg~ : UInt32 = 0xff1d1b20,
) -> @core.Node[MusicMsg] {
  circle_button_node(icon(path, icon_size, fg), size, msg, test_id, bg~)
}

///|
fn track_row(
  model : MusicModel,
  track : Track,
  index : Int32,
) -> @core.Node[MusicMsg] {
  let selected = track.id == model.current_id
  @core.hstack(
    alignment=@core.VerticalAlignment::Center,
    [
      @core.vstack(
        alignment=@core.HorizontalAlignment::Leading,
        [
          @core.text(track.title, props=[
            @core.FontSize(13.0),
            @core.Color(ink),
            @core.Width(@core.Size::Fill),
            @core.FrameAlignment(@core.Alignment::Leading),
          ]),
          @core.text(track.artist, props=[
            @core.FontSize(11.0),
            @core.Color(dim),
            @core.Width(@core.Size::Fill),
            @core.FrameAlignment(@core.Alignment::Leading),
          ]),
        ],
        props=[@core.Gap(1.0), @core.Width(@core.Size::Fill)],
      ),
      @core.text(fmt_time(track.duration), props=[
        @core.FontSize(11.0),
        @core.Color(faint),
      ]),
    ],
    spacing=8.0,
    props=[
      @core.Width(@core.Size::Fill),
      @core.Height(@core.Size::Px(48.0)),
      @core.Padding(8.0),
      @core.CornerRadius(6.0),
      @core.Background(if selected { 0x1a000000 } else { 0x00000000 }),
    ],
  )
  .on_click(SelectTrack(track.id))
  .test_id("music.track." + index.to_string())
}

///|
let playlist_row_pitch = 50.0

///|
fn playlist_slot(model : MusicModel, index : Int32) -> @core.Node[MusicMsg] {
  let track = model.tracks[index]
  @core.Node::new(
    @core.Kind::Column,
    key="music.track.key." + track.id.to_string(),
    props=[
      @core.Width(@core.Size::Fill),
      @core.Height(@core.Size::Px(playlist_row_pitch)),
    ],
    children=[track_row(model, track, index)],
  )
}

///|
pub fn music_view(model : MusicModel) -> Array[@core.Node[MusicMsg]] {
  let track = current_track(model)
  let accent = track.hue
  // sidebar: playlist
  let playlist = @core.virtual_list(
    model.tracks.length(),
    playlist_row_pitch,
    model.playlist_scroll_offset,
    model.playlist_viewport_height,
    fn(index) { playlist_slot(model, index) },
    overscan=100.0,
    key="music.playlist.window",
    props=[@core.Width(@core.Size::Fill)],
  ).test_id("music.playlist")
  let sidebar = @core.vstack(
    alignment=@core.HorizontalAlignment::Leading,
    [
      @core.text("Library", props=[
        @core.FontSize(20.0),
        @core.Bold(true),
        @core.Color(ink),
      ]).test_id("music.library.title"),
      @core.text("Recently Added", props=[
        @core.FontSize(11.0),
        @core.Color(faint),
      ]),
      @core.scroll(playlist, key="music.playlist.scroll", props=[
        @core.Width(@core.Size::Fill),
        @core.Height(@core.Size::Fill),
      ])
      .test_id("music.playlist.scroll")
      .on_scroll(fn(offset) { MusicMsg::PlaylistScrolled(offset) })
      .on_viewport(fn(height) { MusicMsg::PlaylistViewportChanged(height) }),
    ],
    props=[
      @core.Width(@core.Size::Px(220.0)),
      @core.Height(@core.Size::Fill),
      @core.Padding(16.0),
      @core.Gap(10.0),
      @core.Background(sidebar_bg),
    ],
  ).test_id("music.sidebar")
  // progress bar: fixed 360pt track, fill proportional to position
  let bar_width = 360.0
  let frac = if track.duration > 0.0 {
    model.position / track.duration
  } else {
    0.0
  }
  let fill_width = if frac < 0.02 { 2.0 } else { bar_width * frac }
  let progress = @core.zstack(
    alignment=@core.Alignment::Leading,
    [
      @core.Node::new(@core.Kind::Column, props=[
        @core.Width(@core.Size::Px(bar_width)),
        @core.Height(@core.Size::Px(4.0)),
        @core.CornerRadius(2.0),
        @core.Background(0xffe2ded4),
      ]),
      @core.Node::new(@core.Kind::Column, props=[
        @core.Width(@core.Size::Px(fill_width)),
        @core.Height(@core.Size::Px(4.0)),
        @core.CornerRadius(2.0),
        @core.Background(accent),
      ]).test_id("music.progress.fill"),
    ],
    props=[
      @core.Width(@core.Size::Px(bar_width)),
      @core.Height(@core.Size::Px(4.0)),
    ],
  ).test_id("music.progress")
  let times = @core.hstack(
    [
      @core.text(fmt_time(model.position), props=[
        @core.FontSize(10.0),
        @core.Color(dim),
      ]).test_id("music.position"),
      @core.spacer(),
      @core.text("-" + fmt_time(track.duration - model.position), props=[
        @core.FontSize(10.0),
        @core.Color(dim),
      ]),
    ],
    props=[@core.Width(@core.Size::Px(bar_width))],
  )
  let controls = @core.hstack(
    alignment=@core.VerticalAlignment::Center,
    [
      icon_button(icon_prev, 14.0, 32.0, PrevTrack, "music.prev"),
      if model.playing {
        circle_button_node(
          icon(icon_pause, 18.0, 0xffffffff),
          44.0,
          TogglePlay,
          "music.playpause",
          bg=accent,
        )
      } else {
        icon_button(
          icon_play,
          18.0,
          44.0,
          TogglePlay,
          "music.playpause",
          bg=accent,
          fg=0xffffffff,
        )
      },
      icon_button(icon_next, 14.0, 32.0, NextTrack, "music.next"),
    ],
    spacing=16.0,
  ).test_id("music.controls")
  // lyrics: highlight the active line
  let active = active_lyric(track, model.position)
  let lyric_nodes : Array[@core.Node[MusicMsg]] = []
  for i, line in track.lyrics {
    let is_active = i == active && model.position > 0.0
    lyric_nodes.push(
      @core.text(line.text, props=[
        @core.FontSize(if is_active { 15.0 } else { 13.0 }),
        @core.Bold(is_active),
        @core.Color(if is_active { accent } else { faint }),
        @core.Width(@core.Size::Fill),
        @core.FrameAlignment(@core.Alignment::Leading),
      ]).test_id("music.lyric." + i.to_string()),
    )
  }
  let lyrics = @core.scroll(
    @core.vstack(lyric_nodes, alignment=@core.HorizontalAlignment::Leading, props=[
      @core.Gap(8.0),
      @core.Width(@core.Size::Fill),
    ]),
    props=[@core.Width(@core.Size::Fill), @core.Height(@core.Size::Fill)],
  ).test_id("music.lyrics")
  let main = @core.vstack(
    alignment=@core.HorizontalAlignment::Leading,
    [
      // album art: hue block with a note glyph
      @core.zstack(
        [
          @core.text("♪", props=[
            @core.FontSize(56.0),
            @core.Color(0xffffffff),
          ]),
        ],
        alignment=@core.Alignment::Center,
        props=[
          @core.Width(@core.Size::Px(140.0)),
          @core.Height(@core.Size::Px(140.0)),
          @core.CornerRadius(10.0),
          @core.Background(accent),
        ],
      ).test_id("music.artwork"),
      @core.text(track.title, props=[
        @core.FontSize(20.0),
        @core.Bold(true),
        @core.Color(ink),
      ]).test_id("music.title"),
      @core.text(track.artist, props=[@core.FontSize(13.0), @core.Color(accent)]).test_id(
        "music.artist",
      ),
      progress,
      times,
      controls,
      lyrics,
    ],
    props=[
      @core.Width(@core.Size::Fill),
      @core.Height(@core.Size::Fill),
      @core.Padding(20.0),
      @core.Gap(8.0),
    ],
  ).test_id("music.main")
  [
    @core.hstack([sidebar, main], props=[
      @core.Width(@core.Size::Fill),
      @core.Height(@core.Size::Fill),
    ]).test_id("music.root"),
  ]
}
