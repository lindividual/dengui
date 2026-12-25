///|

///|
pub fn hero(
  id : String,
  title : UiText,
  subtitle? : UiText,
  mono_detail? : String,
  primary_action? : UiButton,
  secondary_action? : UiButton,
) -> UiNode {
  let children : Array[UiNode] = [
    text(
      id,
      title,
      size=24,
      weight=700,
      line_height=1.2,
      color=paint(0x152d2a, dark=0xf1f5ee),
      heading=2,
    ),
  ]
  if subtitle is Some(sub) {
    children.push(
      text(
        id + "-subtitle",
        sub,
        size=15,
        line_height=1.4,
        color=paint(0x596967, dark=0xb3c4c1),
      ),
    )
  }
  if mono_detail is Some(detail) {
    children.push(
      text(
        id + "-detail",
        Literal(detail),
        size=13,
        weight=500,
        color=paint(0x146253, dark=0x91e5cd),
      ),
    )
  }
  let actions : Array[UiNode] = []
  if primary_action is Some(btn) {
    actions.push(item(Button(btn)).grow())
  }
  if secondary_action is Some(btn) {
    actions.push(item(Button(btn)).grow())
  }
  if !actions.is_empty() {
    children.push(row(actions, gap=10, align=Stretch, collapse_below=240))
  }
  column(children, gap=8)
  .padding(x=15, y=18)
  .background(paint(0xffffff, dark=0x1b2827))
  .border(paint(0xd7e1dd, dark=0x2a3d3a))
  .radius(18)
  .elevation(1)
}

///|
pub fn metric_strip(id : String, items : Array[UiMetric]) -> UiNode {
  let cells : Array[UiNode] = []
  for i, metric in items {
    cells.push(
      column(
        [
          text(
            id + "-label-" + i.to_string(),
            metric.label,
            size=12,
            weight=500,
            color=paint(0x596967, dark=0xb3c4c1),
          ),
          text(
            id + "-value-" + i.to_string(),
            metric.value,
            size=20,
            weight=700,
            line_height=1.2,
            color=paint(0x152d2a, dark=0xf1f5ee),
          ),
        ],
        gap=4,
        align=Start,
      )
      .padding(x=8, y=10)
      .background(paint(0xf3f2ed, dark=0x14201f))
      .radius(12)
      .grow(),
    )
  }
  row(cells, gap=8, align=Stretch, collapse_below=80 * cells.length())
}

///|
pub fn empty_state(
  id : String,
  title : UiText,
  body : UiText,
  action? : UiButton,
) -> UiNode {
  let children : Array[UiNode] = [
    text(
      id,
      title,
      size=18,
      weight=600,
      color=paint(0x152d2a, dark=0xf1f5ee),
      heading=3,
    ),
    text(
      id + "-body",
      body,
      size=14,
      line_height=1.45,
      color=paint(0x596967, dark=0xb3c4c1),
    ),
  ]
  if action is Some(btn) {
    children.push(item(Button(btn)))
  }
  column(children, gap=10, align=Center)
  .padding(x=24, y=28)
  .background(paint(0xf3f2ed, dark=0x14201f))
  .radius(16)
}

///|
fn pattern_tone_fg(tone : UiTone, style : UiStyle) -> UiPaint {
  match tone {
    Accent => paint(style.light.accent, dark=style.dark.accent)
    Positive => paint(0x166534, dark=0x86efac)
    Warning => paint(0x92400e, dark=0xfcd34d)
    Destructive => paint(0x991b1b, dark=0xfca5a5)
    Secondary => paint(style.light.muted, dark=style.dark.muted)
    Default => paint(style.light.ink, dark=style.dark.ink)
  }
}

///|
fn pattern_tone_bg(tone : UiTone, style : UiStyle) -> UiPaint {
  match tone {
    Accent => paint(style.light.accent, dark=style.dark.accent, opacity=14)
    Positive => paint(0x16a34a, dark=0x22c55e, opacity=16)
    Warning => paint(0xd97706, dark=0xf59e0b, opacity=16)
    Destructive => paint(0xdc2626, dark=0xef4444, opacity=16)
    Secondary => paint(style.light.muted, dark=style.dark.muted, opacity=14)
    Default => paint(style.light.surface, dark=style.dark.surface)
  }
}

///|
pub fn card(
  child : UiNode,
  style? : UiStyle,
  padding_x~ : Int32 = 16,
  padding_y~ : Int32 = 16,
  radius? : Int32,
  elevation~ : Int32 = 1,
) -> UiNode {
  let theme = style.unwrap_or(UiStyle::default())
  let r = radius.unwrap_or(theme.radius)
  child
  .padding(x=padding_x, y=padding_y)
  .background(paint(theme.light.surface, dark=theme.dark.surface))
  .border(paint(theme.light.muted, dark=theme.dark.muted, opacity=22), radius=r)
  .radius(r)
  .elevation(elevation)
}

///|
pub fn badge(
  id : String,
  label : UiText,
  tone~ : UiTone = Accent,
  style? : UiStyle,
) -> UiNode {
  let theme = style.unwrap_or(UiStyle::default())
  text(
    id,
    label,
    size=12,
    weight=600,
    line_height=1.2,
    color=pattern_tone_fg(tone, theme),
  )
  .padding(x=8, y=4)
  .background(pattern_tone_bg(tone, theme))
  .radius(999)
}

///|
pub fn stat_card(
  id : String,
  label : UiText,
  value : UiText,
  delta? : UiText,
  tone~ : UiTone = Default,
  style? : UiStyle,
) -> UiNode {
  let theme = style.unwrap_or(UiStyle::default())
  let children : Array[UiNode] = [
    text(
      id + "-label",
      label,
      size=12,
      weight=500,
      line_height=1.2,
      color=paint(theme.light.muted, dark=theme.dark.muted),
    ),
    text(
      id + "-value",
      value,
      size=24,
      weight=700,
      line_height=1.15,
      color=pattern_tone_fg(tone, theme),
    ),
  ]
  if delta is Some(d) {
    children.push(badge(id + "-delta", d, tone~, style=theme))
  }
  card(
    column(children, gap=6, align=Start),
    style=theme,
    padding_x=14,
    padding_y=12,
  )
}

///|
pub fn callout(
  id : String,
  title : UiText,
  body : UiText,
  tone~ : UiTone = Accent,
  action? : UiButton,
  style? : UiStyle,
) -> UiNode {
  let theme = style.unwrap_or(UiStyle::default())
  let fg = pattern_tone_fg(tone, theme)
  let children : Array[UiNode] = [
    text(id + "-title", title, size=15, weight=600, line_height=1.25, color=fg),
    text(
      id + "-body",
      body,
      size=14,
      line_height=1.4,
      color=paint(theme.light.ink, dark=theme.dark.ink),
    ),
  ]
  if action is Some(btn) {
    children.push(item(Button(btn)))
  }
  column(children, gap=6, align=Start)
  .padding(x=14, y=12)
  .background(pattern_tone_bg(tone, theme))
  .border(fg, width=1, radius=theme.radius)
  .radius(theme.radius)
}

///|
pub fn avatar(
  id : String,
  initials : String,
  size~ : Int32 = 40,
  tone~ : UiTone = Accent,
  style? : UiStyle,
) -> UiNode {
  let theme = style.unwrap_or(UiStyle::default())
  let clamped = size.clamp(min=20, max=160)
  let font_size = (clamped * 2 / 5).clamp(min=10, max=48)
  overlay(
    [
      text(
        id,
        Literal(initials),
        size=font_size,
        weight=700,
        line_height=1.0,
        color=pattern_tone_fg(tone, theme),
      ),
    ],
    align=Center,
  )
  .size(width=clamped, height=clamped)
  .background(pattern_tone_bg(tone, theme))
  .clip_circle()
}

///|
pub fn key_value_row(
  id : String,
  label : UiText,
  value : UiText,
  tone~ : UiTone = Default,
) -> UiNode {
  let theme = UiStyle::default()
  row(
    [
      text(
        id + "-label",
        label,
        size=14,
        weight=500,
        color=paint(theme.light.muted, dark=theme.dark.muted),
      ),
      spacer(),
      text(
        id + "-value",
        value,
        size=14,
        weight=600,
        color=pattern_tone_fg(tone, theme),
      ),
    ],
    gap=8,
    align=Center,
  )
}

///|
pub fn action_bar(
  actions : Array[UiButton],
  gap~ : Int32 = 10,
  collapse_below~ : Int32 = 240,
) -> UiNode {
  let nodes = actions.map(fn(btn) { item(Button(btn)).grow() })
  row(nodes, gap~, align=Stretch, collapse_below~)
}

///|
pub fn section_header(
  id : String,
  title : UiText,
  subtitle? : UiText,
  trailing? : UiNode,
) -> UiNode {
  let theme = UiStyle::default()
  let left : Array[UiNode] = [
    text(
      id,
      title,
      size=18,
      weight=700,
      line_height=1.2,
      color=paint(theme.light.ink, dark=theme.dark.ink),
      heading=2,
    ),
  ]
  if subtitle is Some(sub) {
    left.push(
      text(
        id + "-subtitle",
        sub,
        size=13,
        line_height=1.35,
        color=paint(theme.light.muted, dark=theme.dark.muted),
      ),
    )
  }
  let head = column(left, gap=2, align=Start).grow()
  match trailing {
    Some(node) => row([head, node], gap=10, align=Center)
    None => head
  }
}
