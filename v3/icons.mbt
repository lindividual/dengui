///|
/// Native platform icon helper backed by the `@wire_v3.image` primitive using
/// the `icon://<name>` URI scheme (zero new primitives, zero schema changes).
/// - Apple (SwiftUI): renders native SF Symbols (`Image(systemName:)`).
/// - Android (Compose): renders native Material Icons (`Icons.Rounded.*`).
/// - Web: renders optically centered 24x24 SVG vector icons.
pub fn icon(
  name : String,
  alt~ : String = "",
  size~ : Double = 20.0,
  color~ : String = "#FFFFFF",
  key? : String,
) -> @wire_v3.Node {
  let effective_alt = if alt == "" { name } else { alt }
  @wire_v3.image("icon://\{name}", alt=effective_alt, key?, modifiers=[
    @wire_v3.Modifier::Width(size),
    @wire_v3.Modifier::Height(size),
    @wire_v3.Modifier::Foreground(color),
  ])
}

///|
/// Native music note icon (`icon://music.note`).
pub fn icon_music_note(
  size~ : Double = 20.0,
  color~ : String = "#FFFFFF",
  key? : String,
) -> @wire_v3.Node {
  icon("music.note", alt="Music", size~, color~, key?)
}

///|
/// Native filled play icon (`icon://play`).
pub fn icon_play(
  size~ : Double = 16.0,
  color~ : String = "#FFFFFF",
  key? : String,
) -> @wire_v3.Node {
  icon("play", alt="Play", size~, color~, key?)
}

///|
/// Native filled pause icon (`icon://pause`).
pub fn icon_pause(
  size~ : Double = 16.0,
  color~ : String = "#FFFFFF",
  key? : String,
) -> @wire_v3.Node {
  icon("pause", alt="Pause", size~, color~, key?)
}

///|
/// Native filled heart icon (`icon://heart.fill`).
pub fn icon_heart(
  size~ : Double = 16.0,
  color~ : String = "#FA233B",
  key? : String,
) -> @wire_v3.Node {
  icon("heart.fill", alt="Favorite", size~, color~, key?)
}

///|
/// Native outline heart icon (`icon://heart`).
pub fn icon_heart_outline(
  size~ : Double = 16.0,
  color~ : String = "#6B7280",
  key? : String,
) -> @wire_v3.Node {
  icon("heart", alt="Not favorite", size~, color~, key?)
}

///|
/// Native queue-list icon (`icon://queue`).
pub fn icon_queue(
  size~ : Double = 16.0,
  color~ : String = "#111827",
  key? : String,
) -> @wire_v3.Node {
  icon("queue", alt="Queue", size~, color~, key?)
}

///|
/// Native previous-track icon (`icon://prev`).
pub fn icon_prev(
  size~ : Double = 16.0,
  color~ : String = "#111827",
  key? : String,
) -> @wire_v3.Node {
  icon("prev", alt="Previous", size~, color~, key?)
}

///|
/// Native next-track icon (`icon://next`).
pub fn icon_next(
  size~ : Double = 16.0,
  color~ : String = "#111827",
  key? : String,
) -> @wire_v3.Node {
  icon("next", alt="Next", size~, color~, key?)
}

///|
/// Native search icon (`icon://search`).
pub fn icon_search(
  size~ : Double = 16.0,
  color~ : String = "#6B7280",
  key? : String,
) -> @wire_v3.Node {
  icon("search", alt="Search", size~, color~, key?)
}
