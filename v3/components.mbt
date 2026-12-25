///|
/// Semantic tone shared across pure MoonBit composed components.
#derive(Eq, Debug)
pub(all) enum Tone {
  Neutral
  Accent
  Success
  Warning
  Danger
}

///|
fn tone_colors(tone : Tone) -> (String, String) {
  match tone {
    Neutral => ("#F3F4F6", "#111827")
    Accent => ("#DBEAFE", "#1E3A8A")
    Success => ("#DCFCE7", "#14532D")
    Warning => ("#FEF3C7", "#78350F")
    Danger => ("#FEE2E2", "#7F1D1D")
  }
}

///|
/// Pure MoonBit composed Card component (zero host-protocol specialization).
pub fn card(
  title : String,
  subtitle? : String,
  children~ : Array[@wire_v3.Node] = [],
  padding~ : Double = 16.0,
  key? : String,
  test_id? : String,
) -> @wire_v3.Node {
  let body : Array[@wire_v3.Node] = [
    @wire_v3.text(title, modifiers=[
      @wire_v3.Modifier::FontSize(18.0),
      @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Semibold),
      @wire_v3.Modifier::A11y(
        @wire_v3.Semantics::new(role=@wire_v3.SemanticRole::Heading),
      ),
    ]),
  ]
  match subtitle {
    Some(sub) =>
      body.push(
        @wire_v3.text(sub, modifiers=[@wire_v3.Modifier::Foreground("#6B7280")]),
      )
    None => ()
  }
  for child in children {
    body.push(child)
  }
  let mods : Array[@wire_v3.Modifier] = [
    @wire_v3.Modifier::Padding(padding, padding, padding, padding),
    @wire_v3.Modifier::Gap(8.0),
    @wire_v3.Modifier::Background("#FFFFFF"),
    @wire_v3.Modifier::CornerRadius(12.0),
    @wire_v3.Modifier::Border(1.0, "#E5E7EB"),
  ]
  match test_id {
    Some(id) => mods.push(@wire_v3.Modifier::TestId(id))
    None => ()
  }
  @wire_v3.column(key?, modifiers=mods, children=body)
}

///|
/// Pure MoonBit composed Toast with first-class ARIA live region and
/// render-thread analytic spring transitions.
pub fn toast(
  message : String,
  visible~ : Bool = true,
  tone~ : Tone = Tone::Neutral,
  action_label? : String,
  action? : String,
  dismiss_action? : String,
  key? : String,
  test_id? : String,
) -> @wire_v3.Node {
  let (bg, fg) = tone_colors(tone)
  let live = match tone {
    Danger | Warning => @wire_v3.LiveRegion::Assertive
    _ => @wire_v3.LiveRegion::Polite
  }
  let role = match tone {
    Danger | Warning => @wire_v3.SemanticRole::Alert
    _ => @wire_v3.SemanticRole::Status
  }
  let items : Array[@wire_v3.Node] = [
    @wire_v3.text(message, modifiers=[
      @wire_v3.Modifier::Foreground(fg),
      @wire_v3.Modifier::Flex(1.0),
    ]),
  ]
  match (action_label, action) {
    (Some(lbl), Some(act)) =>
      items.push(
        @wire_v3.button(lbl, action=act, modifiers=[
          @wire_v3.Modifier::Padding(4.0, 10.0, 4.0, 10.0),
          @wire_v3.Modifier::CornerRadius(6.0),
          @wire_v3.Modifier::Background("#FFFFFF"),
          @wire_v3.Modifier::Foreground(fg),
          @wire_v3.Modifier::FontSize(12.0),
          @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Semibold),
        ]),
      )
    _ => ()
  }
  match dismiss_action {
    Some(act) =>
      items.push(
        @wire_v3.button("Dismiss", action=act, modifiers=[
          @wire_v3.Modifier::A11y(
            @wire_v3.Semantics::new(
              role=@wire_v3.SemanticRole::Button,
              label="Dismiss notification",
            ),
          ),
        ]),
      )
    None => ()
  }
  let mods : Array[@wire_v3.Modifier] = [
    @wire_v3.Modifier::Padding(10.0, 14.0, 10.0, 14.0),
    @wire_v3.Modifier::Gap(10.0),
    @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
    @wire_v3.Modifier::JustifyContent(@wire_v3.Justify::SpaceBetween),
    @wire_v3.Modifier::Background(bg),
    @wire_v3.Modifier::CornerRadius(10.0),
    @wire_v3.Modifier::Spring(
      @wire_v3.SpringProp::Opacity,
      if visible {
        1.0
      } else {
        0.0
      },
      @wire_v3.SpringConfig::snappy(),
    ),
    @wire_v3.Modifier::Spring(
      @wire_v3.SpringProp::TranslateY,
      if visible {
        0.0
      } else {
        12.0
      },
      @wire_v3.SpringConfig::snappy(),
    ),
    @wire_v3.Modifier::A11y(
      @wire_v3.Semantics::new(role~, label=message, live_region=live),
    ),
  ]
  match test_id {
    Some(id) => mods.push(@wire_v3.Modifier::TestId(id))
    None => ()
  }
  @wire_v3.row(key?, modifiers=mods, children=items)
}

///|
/// Pure MoonBit composed Banner component.
pub fn banner(
  title : String,
  body? : String,
  tone~ : Tone = Tone::Accent,
  action_label? : String,
  action? : String,
  key? : String,
) -> @wire_v3.Node {
  let (bg, fg) = tone_colors(tone)
  let text_col : Array[@wire_v3.Node] = [
    @wire_v3.text(title, modifiers=[
      @wire_v3.Modifier::Foreground(fg),
      @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Semibold),
    ]),
  ]
  match body {
    Some(b) =>
      text_col.push(
        @wire_v3.text(b, modifiers=[@wire_v3.Modifier::Foreground(fg)]),
      )
    None => ()
  }
  let row_children : Array[@wire_v3.Node] = [
    @wire_v3.column(
      modifiers=[@wire_v3.Modifier::Gap(2.0), @wire_v3.Modifier::Flex(1.0)],
      children=text_col,
    ),
  ]
  match (action_label, action) {
    (Some(lbl), Some(act)) =>
      row_children.push(@wire_v3.button(lbl, action=act))
    _ => ()
  }
  let role = match tone {
    Danger | Warning => @wire_v3.SemanticRole::Alert
    _ => @wire_v3.SemanticRole::Status
  }
  @wire_v3.row(
    key?,
    modifiers=[
      @wire_v3.Modifier::Padding(12.0, 14.0, 12.0, 14.0),
      @wire_v3.Modifier::Gap(12.0),
      @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
      @wire_v3.Modifier::Background(bg),
      @wire_v3.Modifier::CornerRadius(10.0),
      @wire_v3.Modifier::A11y(@wire_v3.Semantics::new(role~, label=title)),
    ],
    children=row_children,
  )
}

///|
/// Pure MoonBit composed Progress bar with accessible percentage value.
pub fn progress(
  value : Double,
  max~ : Double = 100.0,
  label? : String,
  key? : String,
) -> @wire_v3.Node {
  let ratio = if max <= 0.0 {
    0.0
  } else {
    let raw = value / max
    if raw < 0.0 {
      0.0
    } else if raw > 1.0 {
      1.0
    } else {
      raw
    }
  }
  let pct = (ratio * 100.0).to_int()
  let pct_text = "\{pct}%"
  let children : Array[@wire_v3.Node] = []
  match label {
    Some(l) =>
      children.push(
        @wire_v3.row(
          modifiers=[
            @wire_v3.Modifier::JustifyContent(@wire_v3.Justify::SpaceBetween),
          ],
          children=[@wire_v3.text(l), @wire_v3.text(pct_text)],
        ),
      )
    None => ()
  }
  children.push(
    @wire_v3.row(
      modifiers=[
        @wire_v3.Modifier::Height(8.0),
        @wire_v3.Modifier::Background("#E5E7EB"),
        @wire_v3.Modifier::CornerRadius(4.0),
      ],
      children=[
        @wire_v3.row(modifiers=[
          @wire_v3.Modifier::Flex(ratio),
          @wire_v3.Modifier::Height(8.0),
          @wire_v3.Modifier::Background("#2563EB"),
          @wire_v3.Modifier::CornerRadius(4.0),
        ]),
      ],
    ),
  )
  @wire_v3.column(
    key?,
    modifiers=[
      @wire_v3.Modifier::Gap(6.0),
      @wire_v3.Modifier::A11y(
        @wire_v3.Semantics::new(
          role=@wire_v3.SemanticRole::Status,
          label=label.unwrap_or("Progress"),
          value=pct_text,
        ),
      ),
    ],
    children~,
  )
}

///|
/// Pure MoonBit composed Metric KPI tile.
pub fn metric(
  label : String,
  value : String,
  delta? : String,
  key? : String,
) -> @wire_v3.Node {
  let children : Array[@wire_v3.Node] = [
    @wire_v3.text(label, modifiers=[
      @wire_v3.Modifier::FontSize(12.0),
      @wire_v3.Modifier::Foreground("#6B7280"),
    ]),
    @wire_v3.text(value, modifiers=[
      @wire_v3.Modifier::FontSize(22.0),
      @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Bold),
    ]),
  ]
  match delta {
    Some(d) =>
      children.push(
        @wire_v3.text(d, modifiers=[@wire_v3.Modifier::Foreground("#059669")]),
      )
    None => ()
  }
  @wire_v3.column(
    key?,
    modifiers=[
      @wire_v3.Modifier::Padding(12.0, 12.0, 12.0, 12.0),
      @wire_v3.Modifier::Gap(4.0),
      @wire_v3.Modifier::Background("#F9FAFB"),
      @wire_v3.Modifier::CornerRadius(10.0),
      @wire_v3.Modifier::Border(1.0, "#E5E7EB"),
      @wire_v3.Modifier::A11y(
        @wire_v3.Semantics::new(
          role=@wire_v3.SemanticRole::Status,
          label~,
          value~,
        ),
      ),
    ],
    children~,
  )
}

///|
/// Pure MoonBit composed keyed DataTable.
pub fn data_table(
  headers : Array[String],
  rows : Array[(String, Array[@wire_v3.Node])],
  key? : String,
) -> @wire_v3.Node {
  let table_children : Array[@wire_v3.Node] = []
  let header_cells : Array[@wire_v3.Node] = []
  for h in headers {
    header_cells.push(
      @wire_v3.text(h, modifiers=[
        @wire_v3.Modifier::Flex(1.0),
        @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Semibold),
      ]),
    )
  }
  table_children.push(
    @wire_v3.row(
      key="__header__",
      modifiers=[
        @wire_v3.Modifier::Padding(8.0, 12.0, 8.0, 12.0),
        @wire_v3.Modifier::Gap(8.0),
        @wire_v3.Modifier::Background("#F3F4F6"),
      ],
      children=header_cells,
    ),
  )
  for entry in rows {
    let (row_key, cells) = entry
    table_children.push(
      @wire_v3.row(
        key="row:\{row_key}",
        modifiers=[
          @wire_v3.Modifier::Padding(8.0, 12.0, 8.0, 12.0),
          @wire_v3.Modifier::Gap(8.0),
          @wire_v3.Modifier::A11y(
            @wire_v3.Semantics::new(role=@wire_v3.SemanticRole::ListItem),
          ),
        ],
        children=cells,
      ),
    )
  }
  @wire_v3.column(
    key?,
    modifiers=[
      @wire_v3.Modifier::Gap(2.0),
      @wire_v3.Modifier::A11y(
        @wire_v3.Semantics::new(role=@wire_v3.SemanticRole::List),
      ),
    ],
    children=table_children,
  )
}

///|
/// Pure MoonBit composed EmptyState placeholder.
pub fn empty_state(
  title : String,
  body? : String,
  action_label? : String,
  action? : String,
  key? : String,
) -> @wire_v3.Node {
  let children : Array[@wire_v3.Node] = [
    @wire_v3.text(title, modifiers=[
      @wire_v3.Modifier::FontSize(16.0),
      @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Semibold),
    ]),
  ]
  match body {
    Some(b) =>
      children.push(
        @wire_v3.text(b, modifiers=[@wire_v3.Modifier::Foreground("#6B7280")]),
      )
    None => ()
  }
  match (action_label, action) {
    (Some(lbl), Some(act)) => children.push(@wire_v3.button(lbl, action=act))
    _ => ()
  }
  @wire_v3.column(
    key?,
    modifiers=[
      @wire_v3.Modifier::Padding(24.0, 24.0, 24.0, 24.0),
      @wire_v3.Modifier::Gap(8.0),
      @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
    ],
    children~,
  )
}

///|
/// Option item for the pure MoonBit `search_picker` component.
#derive(Eq, Debug)
pub(all) struct PickerOption {
  value : String
  label : String
  detail : String?
}

///|
pub fn PickerOption::new(
  value : String,
  label : String,
  detail? : String,
) -> PickerOption {
  { value, label, detail, }
}

///|
/// Pure MoonBit composed SearchPicker (no specialized host protocol needed).
pub fn search_picker(
  query : String,
  options : Array[PickerOption],
  selected? : String,
  query_action~ : String,
  select_action_prefix~ : String,
  placeholder~ : String = "Search...",
  empty_label~ : String = "No matching options",
  key? : String,
  test_id? : String,
) -> @wire_v3.Node {
  let q = query.trim().to_owned().to_lower()
  let rows : Array[@wire_v3.Node] = []
  for opt in options {
    let matches = if q == "" {
      true
    } else {
      opt.label.to_lower().contains(q) ||
      opt.value.to_lower().contains(q) ||
      (match opt.detail {
        Some(d) => d.to_lower().contains(q)
        None => false
      })
    }
    if !matches {
      continue
    }
    let is_selected = match selected {
      Some(s) => s == opt.value
      None => false
    }
    let label_text = if is_selected { "✓ \{opt.label}" } else { opt.label }
    let btn_mods : Array[@wire_v3.Modifier] = [
      @wire_v3.Modifier::Padding(8.0, 12.0, 8.0, 12.0),
      @wire_v3.Modifier::CornerRadius(8.0),
      @wire_v3.Modifier::Background(
        if is_selected {
          "#DBEAFE"
        } else {
          "#FFFFFF"
        },
      ),
      @wire_v3.Modifier::Foreground(
        if is_selected {
          "#1E3A8A"
        } else {
          "#111827"
        },
      ),
      @wire_v3.Modifier::A11y(
        @wire_v3.Semantics::new(
          role=@wire_v3.SemanticRole::ListItem,
          label=opt.label,
          value=if is_selected { "selected" } else { "unselected" },
        ),
      ),
    ]
    rows.push(
      @wire_v3.button(
        label_text,
        action="\{select_action_prefix}:\{opt.value}",
        key="opt:\{opt.value}",
        modifiers=btn_mods,
      ),
    )
  }
  let list_children : Array[@wire_v3.Node] = if rows.is_empty() {
    [
      @wire_v3.text(empty_label, modifiers=[
        @wire_v3.Modifier::Foreground("#6B7280"),
        @wire_v3.Modifier::Padding(8.0, 12.0, 8.0, 12.0),
      ]),
    ]
  } else {
    rows
  }
  let root_mods : Array[@wire_v3.Modifier] = [
    @wire_v3.Modifier::Gap(8.0),
    @wire_v3.Modifier::Padding(10.0, 10.0, 10.0, 10.0),
    @wire_v3.Modifier::Background("#F9FAFB"),
    @wire_v3.Modifier::CornerRadius(10.0),
    @wire_v3.Modifier::Border(1.0, "#E5E7EB"),
  ]
  match test_id {
    Some(id) => root_mods.push(@wire_v3.Modifier::TestId(id))
    None => ()
  }
  @wire_v3.column(key?, modifiers=root_mods, children=[
    @wire_v3.input(
      query,
      action=query_action,
      placeholder~,
      input_kind=@wire_v3.InputKind::Search,
      key="__search_query__",
      modifiers=[
        @wire_v3.Modifier::Padding(8.0, 10.0, 8.0, 10.0),
        @wire_v3.Modifier::CornerRadius(8.0),
        @wire_v3.Modifier::Border(1.0, "#D1D5DB"),
        @wire_v3.Modifier::A11y(
          @wire_v3.Semantics::new(
            role=@wire_v3.SemanticRole::TextField,
            label=placeholder,
          ),
        ),
      ],
    ),
    @wire_v3.column(
      key="__search_results__",
      modifiers=[
        @wire_v3.Modifier::Gap(4.0),
        @wire_v3.Modifier::A11y(
          @wire_v3.Semantics::new(role=@wire_v3.SemanticRole::List),
        ),
      ],
      children=list_children,
    ),
  ])
}

///|
/// Data point for the pure MoonBit `chart` component.
#derive(Eq, Debug)
pub(all) struct ChartPoint {
  label : String
  value : Double
}

///|
pub fn ChartPoint::new(label : String, value : Double) -> ChartPoint {
  { label, value, }
}

///|
/// Pure MoonBit composed Chart (sparkline `Path` + accessible bar rows).
pub fn chart(
  title : String,
  points : Array[ChartPoint],
  color~ : String = "#2563EB",
  width~ : Double = 240.0,
  height~ : Double = 72.0,
  key? : String,
  test_id? : String,
) -> @wire_v3.Node {
  let mut max_val = 0.0
  for p in points {
    if p.value > max_val {
      max_val = p.value
    }
  }
  let safe_max = if max_val > 0.0 { max_val } else { 1.0 }
  let n = points.length()
  let path_parts : Array[String] = []
  for i, p in points {
    let x = if n <= 1 {
      width / 2.0
    } else {
      i.to_double() * width / (n - 1).to_double()
    }
    let norm = if p.value < 0.0 { 0.0 } else { p.value / safe_max }
    let y = height - norm * (height - 8.0) - 4.0
    let cmd = if i == 0 { "M" } else { "L" }
    path_parts.push("\{cmd}\{x.to_int()} \{y.to_int()}")
  }
  let svg_d = if path_parts.is_empty() { "M0 0" } else { path_parts.join(" ") }
  let bar_rows : Array[@wire_v3.Node] = []
  for i, p in points {
    let norm = if p.value <= 0.0 { 0.0 } else { p.value / safe_max }
    bar_rows.push(
      @wire_v3.row(
        key="pt:\{i}:\{p.label}",
        modifiers=[
          @wire_v3.Modifier::Gap(8.0),
          @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
        ],
        children=[
          @wire_v3.text(p.label, modifiers=[
            @wire_v3.Modifier::Width(56.0),
            @wire_v3.Modifier::FontSize(12.0),
            @wire_v3.Modifier::Foreground("#6B7280"),
          ]),
          @wire_v3.row(
            modifiers=[
              @wire_v3.Modifier::Flex(1.0),
              @wire_v3.Modifier::Height(8.0),
              @wire_v3.Modifier::Background("#E5E7EB"),
              @wire_v3.Modifier::CornerRadius(4.0),
            ],
            children=[
              @wire_v3.row(modifiers=[
                @wire_v3.Modifier::Flex(norm),
                @wire_v3.Modifier::Height(8.0),
                @wire_v3.Modifier::Background(color),
                @wire_v3.Modifier::CornerRadius(4.0),
              ]),
            ],
          ),
        ],
      ),
    )
  }
  let mods : Array[@wire_v3.Modifier] = [
    @wire_v3.Modifier::Padding(12.0, 12.0, 12.0, 12.0),
    @wire_v3.Modifier::Gap(8.0),
    @wire_v3.Modifier::Background("#FFFFFF"),
    @wire_v3.Modifier::CornerRadius(10.0),
    @wire_v3.Modifier::Border(1.0, "#E5E7EB"),
    @wire_v3.Modifier::A11y(
      @wire_v3.Semantics::new(
        role=@wire_v3.SemanticRole::Status,
        label=title,
        value="\{n} points",
      ),
    ),
  ]
  match test_id {
    Some(id) => mods.push(@wire_v3.Modifier::TestId(id))
    None => ()
  }
  @wire_v3.column(key?, modifiers=mods, children=[
    @wire_v3.text(title, modifiers=[
      @wire_v3.Modifier::FontSize(14.0),
      @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Semibold),
    ]),
    @wire_v3.path(svg_d, color~, stroke_width=2.0, key="__sparkline__", modifiers=[
      @wire_v3.Modifier::Width(width),
      @wire_v3.Modifier::Height(height),
    ]),
    @wire_v3.column(
      key="__bars__",
      modifiers=[@wire_v3.Modifier::Gap(4.0)],
      children=bar_rows,
    ),
  ])
}

///|
/// Pure MoonBit composed toggle switch with render-thread spring thumb motion
/// and first-class `Switch` accessibility semantics.
pub fn switch(
  checked : Bool,
  action~ : String,
  label? : String,
  disabled~ : Bool = false,
  key? : String,
  test_id? : String,
) -> @wire_v3.Node {
  let track_mods : Array[@wire_v3.Modifier] = [
    @wire_v3.Modifier::Width(44.0),
    @wire_v3.Modifier::Height(24.0),
    @wire_v3.Modifier::Padding(2.0, 2.0, 2.0, 2.0),
    @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
    @wire_v3.Modifier::CornerRadius(999.0),
    @wire_v3.Modifier::Background(if checked { "#2563EB" } else { "#D1D5DB" }),
    @wire_v3.Modifier::Opacity(if disabled { 0.5 } else { 1.0 }),
  ]
  let thumb = @wire_v3.row(
    modifiers=[
      @wire_v3.Modifier::Width(20.0),
      @wire_v3.Modifier::Height(20.0),
      @wire_v3.Modifier::ClipCircle,
      @wire_v3.Modifier::Background("#FFFFFF"),
      @wire_v3.Modifier::Shadow(1),
      @wire_v3.Modifier::Spring(
        @wire_v3.SpringProp::TranslateX,
        if checked { 20.0 } else { 0.0 },
        @wire_v3.SpringConfig::snappy(),
      ),
    ],
  )
  let children : Array[@wire_v3.Node] = [
    @wire_v3.row(modifiers=track_mods, children=[thumb]),
  ]
  match label {
    Some(text_label) =>
      children.push(
        @wire_v3.text(text_label, modifiers=[
          @wire_v3.Modifier::Foreground(if disabled { "#9CA3AF" } else { "#111827" }),
        ]),
      )
    None => ()
  }
  let mods : Array[@wire_v3.Modifier] = [
    @wire_v3.Modifier::Gap(10.0),
    @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
    @wire_v3.Modifier::A11y(
      @wire_v3.Semantics::new(
        role=@wire_v3.SemanticRole::Switch,
        label=label.unwrap_or("Toggle"),
        value=if checked { "on" } else { "off" },
        disabled~,
      ),
    ),
  ]
  if !disabled {
    mods.push(@wire_v3.Modifier::OnTap(action))
  }
  match test_id {
    Some(id) => mods.push(@wire_v3.Modifier::TestId(id))
    None => ()
  }
  @wire_v3.row(key?, modifiers=mods, children~)
}

///|
/// Pure MoonBit composed checkbox with first-class `Checkbox` semantics.
pub fn checkbox(
  checked : Bool,
  action~ : String,
  label : String,
  disabled~ : Bool = false,
  key? : String,
  test_id? : String,
) -> @wire_v3.Node {
  let box_children : Array[@wire_v3.Node] = if checked {
    [
      @wire_v3.text("✓", modifiers=[
        @wire_v3.Modifier::FontSize(13.0),
        @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Bold),
        @wire_v3.Modifier::Foreground("#FFFFFF"),
      ]),
    ]
  } else {
    []
  }
  let box = @wire_v3.row(
    modifiers=[
      @wire_v3.Modifier::Width(20.0),
      @wire_v3.Modifier::Height(20.0),
      @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
      @wire_v3.Modifier::JustifyContent(@wire_v3.Justify::Center),
      @wire_v3.Modifier::CornerRadius(6.0),
      @wire_v3.Modifier::Background(if checked { "#2563EB" } else { "#FFFFFF" }),
      @wire_v3.Modifier::Border(
        1.5,
        if checked { "#2563EB" } else { "#9CA3AF" },
      ),
      @wire_v3.Modifier::Opacity(if disabled { 0.5 } else { 1.0 }),
    ],
    children=box_children,
  )
  let mods : Array[@wire_v3.Modifier] = [
    @wire_v3.Modifier::Gap(8.0),
    @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
    @wire_v3.Modifier::A11y(
      @wire_v3.Semantics::new(
        role=@wire_v3.SemanticRole::Checkbox,
        label~,
        value=if checked { "checked" } else { "unchecked" },
        disabled~,
      ),
    ),
  ]
  if !disabled {
    mods.push(@wire_v3.Modifier::OnTap(action))
  }
  match test_id {
    Some(id) => mods.push(@wire_v3.Modifier::TestId(id))
    None => ()
  }
  @wire_v3.row(key?, modifiers=mods, children=[
    box,
    @wire_v3.text(label, modifiers=[
      @wire_v3.Modifier::Foreground(if disabled { "#9CA3AF" } else { "#111827" }),
    ]),
  ])
}

///|
/// Pure MoonBit composed segmented tab bar with `Navigation` semantics.
pub fn tabs(
  items : Array[(String, String)],
  active : String,
  action_prefix~ : String,
  key? : String,
  test_id? : String,
) -> @wire_v3.Node {
  let children : Array[@wire_v3.Node] = []
  for item in items {
    let (id, label) = item
    let is_active = id == active
    children.push(
      @wire_v3.button(
        label,
        action="\{action_prefix}:\{id}",
        key="tab:\{id}",
        modifiers=[
          @wire_v3.Modifier::Padding(7.0, 12.0, 7.0, 12.0),
          @wire_v3.Modifier::CornerRadius(8.0),
          @wire_v3.Modifier::Background(
            if is_active { "#FFFFFF" } else { "transparent" },
          ),
          @wire_v3.Modifier::Foreground(
            if is_active { "#111827" } else { "#6B7280" },
          ),
          @wire_v3.Modifier::FontWeight(
            if is_active {
              @wire_v3.FontWeight::Semibold
            } else {
              @wire_v3.FontWeight::Medium
            },
          ),
          @wire_v3.Modifier::A11y(
            @wire_v3.Semantics::new(
              role=@wire_v3.SemanticRole::Button,
              label~,
              value=if is_active { "selected" } else { "unselected" },
            ),
          ),
        ],
      ),
    )
  }
  let mods : Array[@wire_v3.Modifier] = [
    @wire_v3.Modifier::Padding(4.0, 4.0, 4.0, 4.0),
    @wire_v3.Modifier::Gap(4.0),
    @wire_v3.Modifier::Background("#F3F4F6"),
    @wire_v3.Modifier::CornerRadius(10.0),
    @wire_v3.Modifier::A11y(
      @wire_v3.Semantics::new(role=@wire_v3.SemanticRole::Navigation),
    ),
  ]
  match test_id {
    Some(id) => mods.push(@wire_v3.Modifier::TestId(id))
    None => ()
  }
  @wire_v3.wrap(key?, modifiers=mods, children~)
}

///|
/// Pure MoonBit composed status badge pill.
pub fn badge(
  label : String,
  tone~ : Tone = Tone::Neutral,
  key? : String,
  test_id? : String,
) -> @wire_v3.Node {
  let (bg, fg) = tone_colors(tone)
  let mods : Array[@wire_v3.Modifier] = [
    @wire_v3.Modifier::Padding(2.0, 8.0, 2.0, 8.0),
    @wire_v3.Modifier::CornerRadius(999.0),
    @wire_v3.Modifier::Background(bg),
    @wire_v3.Modifier::A11y(
      @wire_v3.Semantics::new(role=@wire_v3.SemanticRole::Status, label~),
    ),
  ]
  match test_id {
    Some(id) => mods.push(@wire_v3.Modifier::TestId(id))
    None => ()
  }
  @wire_v3.row(key?, modifiers=mods, children=[
    @wire_v3.text(label, modifiers=[
      @wire_v3.Modifier::FontSize(12.0),
      @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Semibold),
      @wire_v3.Modifier::Foreground(fg),
    ]),
  ])
}
