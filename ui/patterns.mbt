///|
/// Pure MoonBit composition helpers replacing legacy template items (`Hero`,
/// `MetricStrip`, `EmptyState`). They compile down to standard `UiNode` trees
/// with zero dedicated wire item kinds.

///|
/// Highlight card with a heading, optional subtitle/mono detail, and up to two actions.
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
/// Responsive strip of labeled key metrics.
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
/// Centered placeholder state with a heading, body copy, and optional action.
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
