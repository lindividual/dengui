///|
pub(all) enum MusicTab {
  ListenNow
  Library
  Search
  Queue
}

///|
pub(all) enum RepeatMode {
  Off
  All
  One
}

///|
pub(all) struct Track {
  id : String
  title : String
  artist : String
  album : String
  duration_sec : Int32
  badge : String
  accent : String
  accent_end : String
  lyric : String
}

///|
pub(all) struct MusicModel {
  tab : MusicTab
  tracks : Array[Track]
  current_id : String
  playing : Bool
  elapsed_sec : Int32
  shuffle : Bool
  repeat_mode : RepeatMode
  favorites : Array[String]
  queue : Array[String]
  search_query : String
  now_playing_open : Bool
  toast : String?
}

///|
pub(all) enum MusicEvent {
  SelectTab(MusicTab)
  PlayTrack(String)
  TogglePlay
  NextTrack
  PrevTrack
  SeekForward
  SeekBackward
  SeekTo(Int32)
  ToggleShuffle
  CycleRepeat
  ToggleFavorite(String)
  EnqueueTrack(String)
  RemoveFromQueue(String)
  SetSearchQuery(String)
  SetNowPlayingOpen(Bool)
  DismissToast
}

///|
fn default_tracks() -> Array[Track] {
  [
    {
      id: "t1",
      title: "Midnight Over Shibuya",
      artist: "Haruka Sato",
      album: "Tokyo Afterglow",
      duration_sec: 214,
      badge: "Lossless",
      accent: "#FA233B",
      accent_end: "#9333EA",
      lyric: "Neon reflections fade across the crossing lights.",
    },
    {
      id: "t2",
      title: "Rain on Omotesando",
      artist: "Kaito Mori",
      album: "Tokyo Afterglow",
      duration_sec: 188,
      badge: "Dolby Atmos",
      accent: "#EC4899",
      accent_end: "#F97316",
      lyric: "Soft footsteps echo beneath the glass canopy.",
    },
    {
      id: "t3",
      title: "Velvet Espresso",
      artist: "Blue Note Quartet",
      album: "Late Session",
      duration_sec: 246,
      badge: "Hi-Res Lossless",
      accent: "#D97706",
      accent_end: "#78350F",
      lyric: "Warm upright bass drifting through midnight steam.",
    },
    {
      id: "t4",
      title: "Plastic Horizon",
      artist: "Neon Cassette",
      album: "1984 FM",
      duration_sec: 202,
      badge: "Lossless",
      accent: "#6366F1",
      accent_end: "#06B6D4",
      lyric: "Analog synths shimmer along the bay expressway.",
    },
    {
      id: "t5",
      title: "Morning Cedar",
      artist: "Sora Takahashi",
      album: "Quiet Rooms",
      duration_sec: 175,
      badge: "Dolby Atmos",
      accent: "#059669",
      accent_end: "#0F766E",
      lyric: "Sunlight filters slowly through cypress leaves.",
    },
    {
      id: "t6",
      title: "Harbor Lights",
      artist: "Coastal Echo",
      album: "Pacific Drive",
      duration_sec: 231,
      badge: "Lossless",
      accent: "#0284C7",
      accent_end: "#1E3A8A",
      lyric: "Distant ferries hum across calm midnight water.",
    },
  ]
}

///|
fn find_track(tracks : Array[Track], id : String) -> Track {
  for t in tracks {
    if t.id == id {
      return t
    }
  }
  tracks[0]
}

///|
fn track_index(tracks : Array[Track], id : String) -> Int32 {
  for i, t in tracks {
    if t.id == id {
      return i
    }
  }
  0
}

///|
fn format_time(sec : Int32) -> String {
  let clamped = if sec < 0 { 0 } else { sec }
  let mins = clamped / 60
  let rem = clamped % 60
  let sec_str = if rem < 10 { "0\{rem}" } else { "\{rem}" }
  "\{mins}:\{sec_str}"
}

///|
fn parse_seconds(raw : String) -> Int32 {
  let trimmed = raw.trim().to_owned()
  let mut acc : Int32 = 0
  let mut seen = false
  for ch in trimmed {
    let code = ch.to_int()
    if code >= 48 && code <= 57 {
      acc = acc * 10 + (code - 48)
      seen = true
    } else if ch == '.' || ch == ' ' {
      break
    } else if !seen && ch == '-' {
      return 0
    } else {
      break
    }
  }
  if seen {
    acc
  } else {
    0
  }
}

///|
fn contains_id(items : Array[String], target : String) -> Bool {
  for id in items {
    if id == target {
      return true
    }
  }
  false
}

///|
fn repeat_label(mode : RepeatMode) -> String {
  match mode {
    Off => "Repeat: Off"
    All => "Repeat: All"
    One => "Repeat: One"
  }
}

///|
fn tab_id(tab : MusicTab) -> String {
  match tab {
    ListenNow => "listen_now"
    Library => "library"
    Search => "search"
    Queue => "queue"
  }
}

///|
fn artwork_tile(
  track : Track,
  size : Double,
  radius : Double,
  matched_id? : String,
) -> @wire_v3.Node {
  let mods : Array[@wire_v3.Modifier] = [
    @wire_v3.Modifier::Width(size),
    @wire_v3.Modifier::Height(size),
    @wire_v3.Modifier::AspectRatio(1.0),
    @wire_v3.Modifier::CornerRadius(radius),
    @wire_v3.Modifier::Gradient(135.0, [track.accent, track.accent_end]),
    @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
    @wire_v3.Modifier::JustifyContent(@wire_v3.Justify::Center),
    @wire_v3.Modifier::Shadow(1),
  ]
  match matched_id {
    Some(id) => mods.push(@wire_v3.Modifier::MatchedId(id))
    None => ()
  }
  @wire_v3.column(
    modifiers=mods,
    children=[@v3.icon_music_note(size=size * 0.48, color="#FFFFFF")],
  )
}

///|
fn tab_button(
  label : String,
  target : MusicTab,
  active : MusicTab,
  theme : @v3.Theme,
) -> @wire_v3.Node {
  let is_active = tab_id(target) == tab_id(active)
  let mods : Array[@wire_v3.Modifier] = [
    @wire_v3.Modifier::Padding(8.0, 12.0, 8.0, 12.0),
    @wire_v3.Modifier::CornerRadius(10.0),
    @wire_v3.Modifier::Background(
      if is_active {
        theme.accent
      } else {
        theme.surface_subtle
      },
    ),
    @wire_v3.Modifier::Foreground(
      if is_active {
        "#FFFFFF"
      } else {
        theme.text_primary
      },
    ),
    @wire_v3.Modifier::FontWeight(
      if is_active {
        @wire_v3.FontWeight::Semibold
      } else {
        @wire_v3.FontWeight::Regular
      },
    ),
    @wire_v3.Modifier::HoverStyle(
      if is_active {
        None
      } else {
        Some("#E5E7EB")
      },
      Some(1.02),
      None,
      None,
    ),
    @wire_v3.Modifier::TestId("tab-\{tab_id(target)}"),
    @wire_v3.Modifier::A11y(
      @wire_v3.Semantics::new(
        role=@wire_v3.SemanticRole::Button,
        label~,
        value=if is_active { "selected" } else { "unselected" },
      ),
    ),
  ]
  if is_active {
    mods.push(@wire_v3.Modifier::Shadow(1))
  }
  @wire_v3.button(
    label,
    action="tab:\{tab_id(target)}",
    key="tab:\{tab_id(target)}",
    modifiers=mods,
  )
}

///|
fn track_row(
  track : Track,
  is_current : Bool,
  is_playing : Bool,
  is_fav : Bool,
  theme : @v3.Theme,
) -> @wire_v3.Node {
  let row_mods : Array[@wire_v3.Modifier] = [
    @wire_v3.Modifier::Padding(10.0, 12.0, 10.0, 12.0),
    @wire_v3.Modifier::Gap(10.0),
    @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
    @wire_v3.Modifier::Background(
      if is_current {
        theme.surface_active
      } else {
        theme.surface
      },
    ),
    @wire_v3.Modifier::CornerRadius(theme.radius_md),
    @wire_v3.Modifier::Border(
      1.0,
      if is_current {
        theme.border_active
      } else {
        theme.border
      },
    ),
    @wire_v3.Modifier::OnTap("play:\{track.id}"),
    @wire_v3.Modifier::HoverStyle(
      Some(theme.surface_active),
      Some(1.005),
      None,
      None,
    ),
    @wire_v3.Modifier::TestId("track-row-\{track.id}"),
    @wire_v3.Modifier::A11y(
      @wire_v3.Semantics::new(
        role=@wire_v3.SemanticRole::ListItem,
        label="\{track.title} by \{track.artist}",
      ),
    ),
  ]
  if is_current {
    row_mods.push(@wire_v3.Modifier::Shadow(1))
  }
  let play_btn = @wire_v3.row(
    modifiers=[
      @wire_v3.Modifier::Width(30.0),
      @wire_v3.Modifier::Height(30.0),
      @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
      @wire_v3.Modifier::JustifyContent(@wire_v3.Justify::Center),
      @wire_v3.Modifier::ClipCircle,
      @wire_v3.Modifier::Background(track.accent),
      @wire_v3.Modifier::OnTap("play:\{track.id}"),
      @wire_v3.Modifier::HoverStyle(None, Some(1.06), None, None),
      @wire_v3.Modifier::TestId("play-\{track.id}"),
      @wire_v3.Modifier::A11y(
        @wire_v3.Semantics::new(
          role=@wire_v3.SemanticRole::Button,
          label="Play \{track.title}",
        ),
      ),
    ],
    children=[
      if is_current && is_playing {
        @v3.icon_pause(size=13.0, color="#FFFFFF")
      } else {
        @v3.icon_play(size=13.0, color="#FFFFFF")
      },
    ],
  )
  let fav_btn = @wire_v3.row(
    modifiers=[
      @wire_v3.Modifier::Width(30.0),
      @wire_v3.Modifier::Height(30.0),
      @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
      @wire_v3.Modifier::JustifyContent(@wire_v3.Justify::Center),
      @wire_v3.Modifier::ClipCircle,
      @wire_v3.Modifier::Background("#F9FAFB"),
      @wire_v3.Modifier::OnTap("fav:\{track.id}"),
      @wire_v3.Modifier::HoverStyle(Some("#FFE4E6"), Some(1.06), None, None),
      @wire_v3.Modifier::TestId("fav-\{track.id}"),
      @wire_v3.Modifier::A11y(
        @wire_v3.Semantics::new(
          role=@wire_v3.SemanticRole::Button,
          label="Favorite \{track.title}",
        ),
      ),
    ],
    children=[
      if is_fav {
        @v3.icon_heart(size=15.0, color="#FA233B")
      } else {
        @v3.icon_heart_outline(size=15.0, color="#6B7280")
      },
    ],
  )
  @wire_v3.row(key="track:\{track.id}", modifiers=row_mods, children=[
    artwork_tile(track, 40.0, 10.0),
    play_btn,
    @wire_v3.column(
      modifiers=[@wire_v3.Modifier::Flex(1.0), @wire_v3.Modifier::Gap(2.0)],
      children=[
        @wire_v3.text(track.title, modifiers=[
          @wire_v3.Modifier::FontSize(14.0),
          @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Semibold),
          @wire_v3.Modifier::MaxLines(1),
          @wire_v3.Modifier::Foreground(
            if is_current {
              theme.accent_text
            } else {
              theme.text_primary
            },
          ),
        ]),
        @wire_v3.text("\{track.artist} · \{track.album} · \{track.badge}", modifiers=[
          @wire_v3.Modifier::FontSize(12.0),
          @wire_v3.Modifier::MaxLines(1),
          @wire_v3.Modifier::Foreground(theme.text_secondary),
        ]),
      ],
    ),
    @wire_v3.text(format_time(track.duration_sec), modifiers=[
      @wire_v3.Modifier::FontSize(12.0),
      @wire_v3.Modifier::Foreground(theme.text_secondary),
    ]),
    fav_btn,
    @wire_v3.button("+Q", action="enqueue:\{track.id}", modifiers=[
      @wire_v3.Modifier::Padding(6.0, 8.0, 6.0, 8.0),
      @wire_v3.Modifier::CornerRadius(8.0),
      @wire_v3.Modifier::Background("#F3F4F6"),
      @wire_v3.Modifier::Foreground("#111827"),
      @wire_v3.Modifier::HoverStyle(Some("#E5E7EB"), Some(1.04), None, None),
      @wire_v3.Modifier::TestId("enqueue-\{track.id}"),
      @wire_v3.Modifier::A11y(
        @wire_v3.Semantics::new(
          role=@wire_v3.SemanticRole::Button,
          label="Add \{track.title} to queue",
        ),
      ),
    ]),
  ])
}

///|
fn render_stage(
  model : MusicModel,
  compact : Bool,
  theme : @v3.Theme,
) -> @wire_v3.Node {
  let current = find_track(model.tracks, model.current_id)
  match model.tab {
    ListenNow => {
      let picks : Array[@wire_v3.Node] = []
      for t in model.tracks {
        picks.push(
          track_row(
            t,
            t.id == current.id,
            model.playing,
            contains_id(model.favorites, t.id),
            theme,
          ),
        )
      }
      let hero = @wire_v3.column(
        key="listen-now-hero",
        modifiers=[
          @wire_v3.Modifier::Padding(16.0, 18.0, 16.0, 18.0),
          @wire_v3.Modifier::Gap(10.0),
          @wire_v3.Modifier::CornerRadius(theme.radius_lg),
          @wire_v3.Modifier::Gradient(135.0, ["#FA233B", "#C026D3", "#4F46E5"]),
          @wire_v3.Modifier::Shadow(2),
          @wire_v3.Modifier::TestId("listen-now-hero"),
        ],
        children=[
          @wire_v3.text("Listen Now", modifiers=[
            @wire_v3.Modifier::FontSize(20.0),
            @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Bold),
            @wire_v3.Modifier::Foreground("#FFFFFF"),
          ]),
          @wire_v3.text("Spatial Audio & Lossless picks curated for tonight", modifiers=[
            @wire_v3.Modifier::FontSize(13.0),
            @wire_v3.Modifier::Foreground("#FCE7F3"),
          ]),
          @wire_v3.wrap(modifiers=[@wire_v3.Modifier::Gap(8.0)], children=[
            @v3.metric(
              "Favorites",
              "\{model.favorites.length()}",
              delta="Saved",
            ),
            @v3.metric("Up Next", "\{model.queue.length()}", delta="In Queue"),
            @v3.metric("Quality", current.badge, delta="24-bit/96kHz"),
          ]),
        ],
      )
      @wire_v3.column(
        key="stage:listen_now",
        modifiers=[@wire_v3.Modifier::Gap(12.0), @wire_v3.Modifier::Flex(1.0)],
        children=[
          hero,
          @wire_v3.column(
            key="top-picks-list",
            modifiers=[
              @wire_v3.Modifier::Gap(8.0),
              @wire_v3.Modifier::A11y(
                @wire_v3.Semantics::new(
                  role=@wire_v3.SemanticRole::List,
                  label="Top Picks",
                ),
              ),
            ],
            children=picks,
          ),
        ],
      )
    }
    Library => {
      let fav_rows : Array[@wire_v3.Node] = []
      for t in model.tracks {
        if contains_id(model.favorites, t.id) {
          fav_rows.push(
            track_row(t, t.id == current.id, model.playing, true, theme),
          )
        }
      }
      let body = if fav_rows.is_empty() {
        @v3.empty_state(
          "No Favorite Songs Yet",
          body="Tap ♡ on any track to build your personal Apple Music library.",
          action_label="Explore Listen Now",
          action="tab:listen_now",
        )
      } else {
        @wire_v3.column(
          modifiers=[@wire_v3.Modifier::Gap(8.0)],
          children=fav_rows,
        )
      }
      @wire_v3.column(
        key="stage:library",
        modifiers=[@wire_v3.Modifier::Gap(12.0), @wire_v3.Modifier::Flex(1.0)],
        children=[
          @v3.card(
            "Library · Favorites",
            subtitle="\{fav_rows.length()} saved track(s)",
            test_id="library-card",
            children=[body],
          ),
        ],
      )
    }
    Search => {
      let q = model.search_query.trim().to_owned().to_lower()
      let matched : Array[@wire_v3.Node] = []
      for t in model.tracks {
        let hit = q == "" ||
          t.title.to_lower().contains(q) ||
          t.artist.to_lower().contains(q) ||
          t.album.to_lower().contains(q)
        if hit {
          matched.push(
            track_row(
              t,
              t.id == current.id,
              model.playing,
              contains_id(model.favorites, t.id),
              theme,
            ),
          )
        }
      }
      let results_node = if matched.is_empty() {
        @v3.empty_state(
          "No Matches for \"\{model.search_query}\"",
          body="Try searching by artist, album, or song title.",
        )
      } else {
        @wire_v3.column(
          key="search-results",
          modifiers=[@wire_v3.Modifier::Gap(8.0)],
          children=matched,
        )
      }
      @wire_v3.column(
        key="stage:search",
        modifiers=[@wire_v3.Modifier::Gap(12.0), @wire_v3.Modifier::Flex(1.0)],
        children=[
          @v3.card(
            "Search Apple Music",
            subtitle="Artists, Songs, Albums & Spatial Audio",
            test_id="search-card",
            children=[
              @wire_v3.input(
                model.search_query,
                action="search_query",
                placeholder="Search songs, artists, or albums...",
                input_kind=@wire_v3.InputKind::Search,
                key="music-search-input",
                modifiers=[
                  @wire_v3.Modifier::Padding(10.0, 12.0, 10.0, 12.0),
                  @wire_v3.Modifier::CornerRadius(10.0),
                  @wire_v3.Modifier::Border(1.0, "#D1D5DB"),
                  @wire_v3.Modifier::TestId("search-input"),
                  @wire_v3.Modifier::A11y(
                    @wire_v3.Semantics::new(
                      role=@wire_v3.SemanticRole::TextField,
                      label="Search music catalog",
                    ),
                  ),
                ],
              ),
              results_node,
            ],
          ),
        ],
      )
    }
    Queue => {
      let q_nodes : Array[@wire_v3.Node] = []
      for i, qid in model.queue {
        let t = find_track(model.tracks, qid)
        q_nodes.push(
          @wire_v3.row(
            key="q:\{i}:\{qid}",
            modifiers=[
              @wire_v3.Modifier::Padding(8.0, 12.0, 8.0, 12.0),
              @wire_v3.Modifier::Gap(10.0),
              @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
              @wire_v3.Modifier::Background(theme.surface),
              @wire_v3.Modifier::CornerRadius(10.0),
              @wire_v3.Modifier::Border(1.0, theme.border),
            ],
            children=[
              artwork_tile(t, 32.0, 8.0),
              @wire_v3.text("\{i + 1}. \{t.title} — \{t.artist}", modifiers=[
                @wire_v3.Modifier::Flex(1.0),
                @wire_v3.Modifier::FontSize(13.0),
                @wire_v3.Modifier::MaxLines(1),
                @wire_v3.Modifier::Foreground(theme.text_primary),
              ]),
              @wire_v3.button("Remove", action="dequeue:\{qid}"),
            ],
          ),
        )
      }
      let list_body = if q_nodes.is_empty() {
        @v3.empty_state(
          "Playing Next is Empty",
          body="Tap +Q on any track to line it up next.",
          action_label="Browse Songs",
          action="tab:listen_now",
        )
      } else {
        @wire_v3.column(
          modifiers=[@wire_v3.Modifier::Gap(6.0)],
          children=q_nodes,
        )
      }
      let chart_w = if compact { 210.0 } else { 280.0 }
      @wire_v3.column(
        key="stage:queue",
        modifiers=[@wire_v3.Modifier::Gap(12.0), @wire_v3.Modifier::Flex(1.0)],
        children=[
          @v3.card(
            "Playing Next",
            subtitle="\{model.queue.length()} track(s) queued",
            test_id="queue-card",
            children=[list_body],
          ),
          @v3.chart(
            "Weekly Listening (min)",
            [
              @v3.ChartPoint::new("Mon", 42.0),
              @v3.ChartPoint::new("Tue", 65.0),
              @v3.ChartPoint::new("Wed", 54.0),
              @v3.ChartPoint::new("Thu", 88.0),
              @v3.ChartPoint::new("Fri", 76.0),
            ],
            color="#FA233B",
            width=chart_w,
            height=64.0,
            key="listening-chart",
            test_id="listening-chart",
          ).with_memo(1L),
        ],
      )
    }
  }
}

///|
fn render_now_playing_bar(model : MusicModel) -> @wire_v3.Node {
  let current = find_track(model.tracks, model.current_id)
  let play_text = if model.playing { "Pause" } else { "Play" }
  @wire_v3.column(
    key="now-playing-bar",
    modifiers=[
      @wire_v3.Modifier::Padding(14.0, 16.0, 14.0, 16.0),
      @wire_v3.Modifier::Gap(10.0),
      @wire_v3.Modifier::Material(@wire_v3.MaterialStyle::Regular),
      @wire_v3.Modifier::Foreground("#FFFFFF"),
      @wire_v3.Modifier::CornerRadius(16.0),
      @wire_v3.Modifier::Border(1.0, "#374151"),
      @wire_v3.Modifier::Shadow(3),
      @wire_v3.Modifier::TestId("now-playing-bar"),
    ],
    children=[
      @wire_v3.row(
        modifiers=[
          @wire_v3.Modifier::Gap(10.0),
          @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
          @wire_v3.Modifier::JustifyContent(@wire_v3.Justify::SpaceBetween),
        ],
        children=[
          artwork_tile(current, 42.0, 10.0, matched_id="now-playing-artwork"),
          @wire_v3.column(
            modifiers=[
              @wire_v3.Modifier::Flex(1.0),
              @wire_v3.Modifier::Gap(2.0),
            ],
            children=[
              @wire_v3.text(current.title, modifiers=[
                @wire_v3.Modifier::FontSize(15.0),
                @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Semibold),
                @wire_v3.Modifier::MaxLines(1),
                @wire_v3.Modifier::Foreground("#FFFFFF"),
                @wire_v3.Modifier::TestId("now-playing-title"),
              ]),
              @wire_v3.text("\{current.artist} · \{current.album}", modifiers=[
                @wire_v3.Modifier::FontSize(12.0),
                @wire_v3.Modifier::MaxLines(1),
                @wire_v3.Modifier::Foreground("#D1D5DB"),
              ]),
            ],
          ),
          @wire_v3.button(
            if model.now_playing_open {
              "Close Lyrics"
            } else {
              "Lyrics & Viz"
            },
            action=if model.now_playing_open {
              "close_now_playing"
            } else {
              "open_now_playing"
            },
            modifiers=[
              @wire_v3.Modifier::Padding(6.0, 12.0, 6.0, 12.0),
              @wire_v3.Modifier::CornerRadius(10.0),
              @wire_v3.Modifier::Background("#374151"),
              @wire_v3.Modifier::Foreground("#FFFFFF"),
              @wire_v3.Modifier::HoverStyle(Some("#4B5563"), Some(1.03), None, None),
              @wire_v3.Modifier::TestId("toggle-lyrics-btn"),
            ],
          ),
        ],
      ),
      @wire_v3.row(
        key="playback-scrubber",
        modifiers=[
          @wire_v3.Modifier::Gap(10.0),
          @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
        ],
        children=[
          @wire_v3.text(format_time(model.elapsed_sec), modifiers=[
            @wire_v3.Modifier::FontSize(11.0),
            @wire_v3.Modifier::Foreground("#D1D5DB"),
          ]),
          @wire_v3.slider(
            model.elapsed_sec.to_double(),
            min=0.0,
            max=current.duration_sec.to_double(),
            action="seek_to",
            key="playback-slider",
            modifiers=[
              @wire_v3.Modifier::Flex(1.0),
              @wire_v3.Modifier::TestId("playback-slider"),
              @wire_v3.Modifier::A11y(
                @wire_v3.Semantics::new(
                  label="Playback position",
                  value="\{format_time(model.elapsed_sec)} of \{format_time(current.duration_sec)}",
                ),
              ),
            ],
          ),
          @wire_v3.text(format_time(current.duration_sec), modifiers=[
            @wire_v3.Modifier::FontSize(11.0),
            @wire_v3.Modifier::Foreground("#D1D5DB"),
          ]),
        ],
      ),
      @wire_v3.wrap(modifiers=[@wire_v3.Modifier::Gap(8.0)], children=[
        @wire_v3.button("Prev", action="prev", modifiers=[
          @wire_v3.Modifier::TestId("prev-btn"),
        ]),
        @wire_v3.button("-15s", action="seek_back"),
        @wire_v3.button(play_text, action="toggle_play", modifiers=[
          @wire_v3.Modifier::Padding(6.0, 16.0, 6.0, 16.0),
          @wire_v3.Modifier::CornerRadius(999.0),
          @wire_v3.Modifier::Background("#FA233B"),
          @wire_v3.Modifier::Foreground("#FFFFFF"),
          @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Semibold),
          @wire_v3.Modifier::Shadow(1),
          @wire_v3.Modifier::HoverStyle(None, Some(1.05), None, None),
          @wire_v3.Modifier::TestId("play-pause-btn"),
        ]),
        @wire_v3.button("+15s", action="seek_fwd"),
        @wire_v3.button("Next", action="next", modifiers=[
          @wire_v3.Modifier::TestId("next-btn"),
        ]),
        @wire_v3.button(
          if model.shuffle {
            "Shuffle: On"
          } else {
            "Shuffle: Off"
          },
          action="toggle_shuffle",
        ),
        @wire_v3.button(repeat_label(model.repeat_mode), action="cycle_repeat"),
      ]),
    ],
  )
}

///|
fn render_now_playing_modal(model : MusicModel) -> @wire_v3.Node {
  let current = find_track(model.tracks, model.current_id)
  @wire_v3.modal(
    model.now_playing_open,
    on_dismiss="close_now_playing",
    key="now-playing-modal",
    modifiers=[
      @wire_v3.Modifier::Padding(16.0, 16.0, 16.0, 16.0),
      @wire_v3.Modifier::Material(@wire_v3.MaterialStyle::Thick),
      @wire_v3.Modifier::Foreground("#FFFFFF"),
      @wire_v3.Modifier::CornerRadius(16.0),
      @wire_v3.Modifier::Border(1.0, "#374151"),
      @wire_v3.Modifier::Shadow(3),
      @wire_v3.Modifier::TestId("now-playing-modal"),
    ],
    children=if model.now_playing_open {
      [
        @wire_v3.column(modifiers=[@wire_v3.Modifier::Gap(12.0)], children=[
          @wire_v3.row(
            modifiers=[
              @wire_v3.Modifier::JustifyContent(@wire_v3.Justify::SpaceBetween),
              @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
              @wire_v3.Modifier::Gap(12.0),
            ],
            children=[
              @wire_v3.row(
                modifiers=[
                  @wire_v3.Modifier::Gap(12.0),
                  @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
                ],
                children=[
                  artwork_tile(
                    current,
                    56.0,
                    12.0,
                    matched_id="now-playing-artwork",
                  ),
                  @wire_v3.column(
                    modifiers=[@wire_v3.Modifier::Gap(2.0)],
                    children=[
                      @wire_v3.text("Now Playing · \{current.badge}", modifiers=[
                        @wire_v3.Modifier::FontSize(13.0),
                        @wire_v3.Modifier::FontWeight(
                          @wire_v3.FontWeight::Semibold,
                        ),
                        @wire_v3.Modifier::Foreground("#FDA4AF"),
                      ]),
                      @wire_v3.text(current.title, modifiers=[
                        @wire_v3.Modifier::FontSize(16.0),
                        @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Bold),
                        @wire_v3.Modifier::Foreground("#FFFFFF"),
                      ]),
                    ],
                  ),
                ],
              ),
              @wire_v3.button("Done", action="close_now_playing", modifiers=[
                @wire_v3.Modifier::TestId("close-modal-btn"),
              ]),
            ],
          ),
          @wire_v3.text(current.lyric, modifiers=[
            @wire_v3.Modifier::FontSize(16.0),
            @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Medium),
            @wire_v3.Modifier::Foreground("#FFFFFF"),
          ]),
          @wire_v3.custom_slot(
            "audio_waveform",
            slice_key="audio_viz",
            key="waveform-slot",
            modifiers=[
              @wire_v3.Modifier::Height(64.0),
              @wire_v3.Modifier::CornerRadius(10.0),
              @wire_v3.Modifier::Background("#111827"),
              @wire_v3.Modifier::TestId("waveform-slot"),
            ],
          ),
        ]),
      ]
    } else {
      []
    },
  )
}

///|
fn render_music_view(
  model : MusicModel,
  env : @core.Environment,
) -> @wire_v3.Node {
  let compact = env.is_compact()
  let theme = @v3.Theme::for_env(env)
  let nav_items : Array[@wire_v3.Node] = [
    tab_button("Listen Now", MusicTab::ListenNow, model.tab, theme),
    tab_button("Library", MusicTab::Library, model.tab, theme),
    tab_button("Search", MusicTab::Search, model.tab, theme),
    tab_button(
      "Queue (\{model.queue.length()})",
      MusicTab::Queue,
      model.tab,
      theme,
    ),
  ]
  let header = @wire_v3.row(
    key="brand-header",
    modifiers=[
      @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
      @wire_v3.Modifier::JustifyContent(@wire_v3.Justify::SpaceBetween),
    ],
    children=[
      @wire_v3.text(
        if compact {
          "Music · Compact"
        } else {
          "Music · Wide"
        },
        modifiers=[
          @wire_v3.Modifier::FontSize(22.0),
          @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Bold),
          @wire_v3.Modifier::Foreground(theme.accent),
          @wire_v3.Modifier::TestId("brand-title"),
          @wire_v3.Modifier::A11y(
            @wire_v3.Semantics::new(role=@wire_v3.SemanticRole::Heading),
          ),
        ],
      ),
      @wire_v3.text("DengUI V3", modifiers=[
        @wire_v3.Modifier::FontSize(12.0),
        @wire_v3.Modifier::Foreground(theme.text_secondary),
      ]),
    ],
  )

  let main_body : @wire_v3.Node = if compact {
    @wire_v3.column(
      key="layout-compact",
      modifiers=[@wire_v3.Modifier::Gap(12.0)],
      children=[
        @wire_v3.wrap(
          key="compact-nav",
          modifiers=[
            @wire_v3.Modifier::Gap(6.0),
            @wire_v3.Modifier::A11y(
              @wire_v3.Semantics::new(
                role=@wire_v3.SemanticRole::Navigation,
                label="Music navigation",
              ),
            ),
          ],
          children=nav_items,
        ),
        render_stage(model, true, theme),
      ],
    )
  } else {
    @wire_v3.row(
      key="layout-wide",
      modifiers=[
        @wire_v3.Modifier::Gap(16.0),
        @wire_v3.Modifier::AlignItems(@wire_v3.Align::Start),
      ],
      children=[
        @wire_v3.column(
          key="wide-sidebar",
          modifiers=[
            @wire_v3.Modifier::Width(190.0),
            @wire_v3.Modifier::Padding(12.0, 12.0, 12.0, 12.0),
            @wire_v3.Modifier::Gap(8.0),
            @wire_v3.Modifier::Background(theme.surface_subtle),
            @wire_v3.Modifier::CornerRadius(14.0),
            @wire_v3.Modifier::Border(1.0, theme.border),
            @wire_v3.Modifier::Shadow(1),
            @wire_v3.Modifier::A11y(
              @wire_v3.Semantics::new(
                role=@wire_v3.SemanticRole::Navigation,
                label="Music sidebar",
              ),
            ),
          ],
          children=nav_items,
        ),
        render_stage(model, false, theme),
      ],
    )
  }

  let root_children : Array[@wire_v3.Node] = [
    header,
    main_body,
    render_now_playing_modal(model),
    render_now_playing_bar(model),
  ]
  match model.toast {
    Some(msg) =>
      root_children.push(
        @v3.toast(
          msg,
          tone=@v3.Tone::Accent,
          dismiss_action="dismiss_toast",
          key="music-toast",
          test_id="music-toast",
        ),
      )
    None => ()
  }
  @wire_v3.column(
    key="music-root",
    modifiers=[
      @wire_v3.Modifier::SafeAreaInset(true, false, true, false),
      @wire_v3.Modifier::Padding(16.0, 16.0, 16.0, 16.0),
      @wire_v3.Modifier::Gap(14.0),
      @wire_v3.Modifier::Background(theme.background),
    ],
    children=root_children,
  )
}

///|
fn update_music(
  event : MusicEvent,
  model : MusicModel,
) -> @core.UpdateResult[MusicModel, MusicEvent] {
  let current = find_track(model.tracks, model.current_id)
  match event {
    SelectTab(tab) => @core.pure({ ..model, tab, })
    PlayTrack(id) =>
      if id == model.current_id {
        @core.pure({ ..model, playing: !model.playing, })
      } else {
        let next = find_track(model.tracks, id)
        @core.pure({
          ..model,
          current_id: next.id,
          playing: true,
          elapsed_sec: 0,
          toast: Some("Playing \{next.title}"),
        })
      }
    TogglePlay => @core.pure({ ..model, playing: !model.playing, })
    NextTrack => {
      if !model.queue.is_empty() {
        let next_id = model.queue[0]
        let rest : Array[String] = []
        for i = 1; i < model.queue.length(); i = i + 1 {
          rest.push(model.queue[i])
        }
        let next = find_track(model.tracks, next_id)
        return @core.pure({
          ..model,
          current_id: next.id,
          queue: rest,
          playing: true,
          elapsed_sec: 0,
          toast: Some("Up Next: \{next.title}"),
        })
      }
      let idx = track_index(model.tracks, model.current_id)
      let next_idx = (idx + 1) % model.tracks.length()
      let next = model.tracks[next_idx]
      @core.pure({
        ..model,
        current_id: next.id,
        playing: true,
        elapsed_sec: 0,
      })
    }
    PrevTrack => {
      let idx = track_index(model.tracks, model.current_id)
      let prev_idx = (idx - 1 + model.tracks.length()) % model.tracks.length()
      let prev = model.tracks[prev_idx]
      @core.pure({
        ..model,
        current_id: prev.id,
        playing: true,
        elapsed_sec: 0,
      })
    }
    SeekForward => {
      let next_sec = (model.elapsed_sec + 15).min(current.duration_sec)
      @core.pure({ ..model, elapsed_sec: next_sec, })
    }
    SeekBackward => {
      let next_sec = (model.elapsed_sec - 15).max(0)
      @core.pure({ ..model, elapsed_sec: next_sec, })
    }
    SeekTo(sec) => {
      let clamped = sec.max(0).min(current.duration_sec)
      @core.pure({ ..model, elapsed_sec: clamped, })
    }
    ToggleShuffle =>
      @core.pure({
        ..model,
        shuffle: !model.shuffle,
        toast: Some(
          if !model.shuffle {
            "Shuffle enabled"
          } else {
            "Shuffle off"
          },
        ),
      })
    CycleRepeat => {
      let next_mode = match model.repeat_mode {
        Off => RepeatMode::All
        All => RepeatMode::One
        One => RepeatMode::Off
      }
      @core.pure({
        ..model,
        repeat_mode: next_mode,
        toast: Some(repeat_label(next_mode)),
      })
    }
    ToggleFavorite(id) => {
      let track = find_track(model.tracks, id)
      if contains_id(model.favorites, id) {
        let next_favs = model.favorites.filter(fn(x) { x != id })
        @core.pure({
          ..model,
          favorites: next_favs,
          toast: Some("Removed \{track.title} from Favorites"),
        })
      } else {
        let next_favs = model.favorites.copy()
        next_favs.push(id)
        @core.pure({
          ..model,
          favorites: next_favs,
          toast: Some("Added \{track.title} to Favorites"),
        })
      }
    }
    EnqueueTrack(id) => {
      let track = find_track(model.tracks, id)
      let next_q = model.queue.copy()
      next_q.push(id)
      @core.pure({
        ..model,
        queue: next_q,
        toast: Some("Added \{track.title} to Playing Next"),
      })
    }
    RemoveFromQueue(id) => {
      let next_q : Array[String] = []
      let mut removed = false
      for qid in model.queue {
        if !removed && qid == id {
          removed = true
        } else {
          next_q.push(qid)
        }
      }
      @core.pure({ ..model, queue: next_q, })
    }
    SetSearchQuery(q) => @core.pure({ ..model, search_query: q, })
    SetNowPlayingOpen(open) => @core.pure({ ..model, now_playing_open: open, })
    DismissToast => @core.pure({ ..model, toast: None, })
  }
}

///|
fn decode_music_event(raw : @json.Json) -> Result[MusicEvent, String] {
  guard raw is Object(obj) else { return Err("expected JSON object") }
  match obj.get("type") {
    Some(String("dengui.action")) =>
      match obj.get("action") {
        Some(String("tab:listen_now")) => Ok(SelectTab(MusicTab::ListenNow))
        Some(String("tab:library")) => Ok(SelectTab(MusicTab::Library))
        Some(String("tab:search")) => Ok(SelectTab(MusicTab::Search))
        Some(String("tab:queue")) => Ok(SelectTab(MusicTab::Queue))
        Some(String("toggle_play")) => Ok(TogglePlay)
        Some(String("next")) => Ok(NextTrack)
        Some(String("prev")) => Ok(PrevTrack)
        Some(String("seek_fwd")) => Ok(SeekForward)
        Some(String("seek_back")) => Ok(SeekBackward)
        Some(String("toggle_shuffle")) => Ok(ToggleShuffle)
        Some(String("cycle_repeat")) => Ok(CycleRepeat)
        Some(String("open_now_playing")) => Ok(SetNowPlayingOpen(true))
        Some(String("close_now_playing")) => Ok(SetNowPlayingOpen(false))
        Some(String("dismiss_toast")) => Ok(DismissToast)
        Some(String(act)) if act.has_prefix("play:") =>
          Ok(PlayTrack(act[5:].to_owned()))
        Some(String(act)) if act.has_prefix("fav:") =>
          Ok(ToggleFavorite(act[4:].to_owned()))
        Some(String(act)) if act.has_prefix("enqueue:") =>
          Ok(EnqueueTrack(act[8:].to_owned()))
        Some(String(act)) if act.has_prefix("dequeue:") =>
          Ok(RemoveFromQueue(act[8:].to_owned()))
        _ => Err("unknown action")
      }
    Some(String("dengui.input")) =>
      match (obj.get("action"), obj.get("value")) {
        (Some(String("search_query")), Some(String(val))) =>
          Ok(SetSearchQuery(val))
        (Some(String("seek_to")), Some(String(val))) =>
          Ok(SeekTo(parse_seconds(val)))
        _ => Err("unknown input")
      }
    _ => Err("unknown event type")
  }
}

///|
/// Construct a fresh pure-functional V3 Apple Music-inspired player app.
pub fn music_app() -> @v3.App[MusicModel, MusicEvent] {
  @v3.App::new(
    init=fn() {
      @core.pure({
        tab: MusicTab::ListenNow,
        tracks: default_tracks(),
        current_id: "t1",
        playing: false,
        elapsed_sec: 42,
        shuffle: false,
        repeat_mode: RepeatMode::Off,
        favorites: ["t1", "t3"],
        queue: ["t2"],
        search_query: "",
        now_playing_open: false,
        toast: None,
      })
    },
    update=update_music,
    view=render_music_view,
    decode_event=decode_music_event,
  )
}

///|
let shared_app : Ref[@v3.App[MusicModel, MusicEvent]?] = Ref(None)

///|
fn app_instance() -> @v3.App[MusicModel, MusicEvent] {
  match shared_app.val {
    Some(existing) => existing
    None => {
      let created = music_app()
      shared_app.val = Some(created)
      created
    }
  }
}

///|
#export_name("v3_snapshot")
pub fn v3_snapshot() -> String {
  app_instance().snapshot().to_wire_json().stringify()
}

///|
#export_name("v3_dispatch")
pub fn v3_dispatch(event_json : String) -> String {
  match app_instance().dispatch_json(event_json) {
    Ok(frame) => frame.to_wire_json().stringify()
    Err(msg) =>
      @json.Json::object({ "error": @json.Json::string(msg) }).stringify()
  }
}

///|
#export_name("v3_resolve")
pub fn v3_resolve(effect_id : Int32, result_json : String) -> String {
  app_instance().resolve(effect_id, result_json).to_wire_json().stringify()
}

///|
#export_name("v3_set_env")
pub fn v3_set_env(env_json : String) -> String {
  app_instance().set_env_json(env_json).to_wire_json().stringify()
}

///|
#export_name("v3_reset")
pub fn v3_reset() -> String {
  app_instance().reset().to_wire_json().stringify()
}

///|
#export_name("deng_setup")
pub fn deng_setup() -> Unit {
  ignore(app_instance())
}

///|
#export_name("deng_snapshot")
pub fn deng_snapshot() -> String {
  v3_snapshot()
}

///|
#export_name("deng_dispatch")
pub fn deng_dispatch(event_json : String) -> String {
  v3_dispatch(event_json)
}

///|
#export_name("deng_resolve")
pub fn deng_resolve(effect_id : Int32, result_json : String) -> String {
  v3_resolve(effect_id, result_json)
}

///|
#export_name("deng_set_env")
pub fn deng_set_env(env_json : String) -> String {
  v3_set_env(env_json)
}

///|
#export_name("deng_debug")
pub fn deng_debug(command_json : String) -> String {
  let parsed : Result[@json.Json, @json.ParseError] = Ok(
    @json.parse(command_json),
  ) catch {
    e => Err(e)
  }
  match parsed {
    Ok(Object(obj)) =>
      match obj.get("cmd") {
        Some(String("reset")) => v3_reset()
        _ => v3_snapshot()
      }
    _ => v3_snapshot()
  }
}
