///|
/// Fixed-pitch vertical virtualization primitives.
///
/// A virtual list preserves the full scroll extent with leading/trailing
/// fixed-height spacers while materializing only the visible item window plus
/// overscan. It is pure view-tree construction: semantic hosts reconcile the
/// smaller tree and canvas lays out/paints the same smaller tree, so no host
/// specific protocol is involved.
///
/// v0 contract:
/// - every item slot has the same height (`item_pitch`), including whatever
///   visual spacing the row leaves inside that slot;
/// - item builders must key rows by stable item identity, not by position;
/// - callers supply the current scroll offset (normally from `on_scroll`) and
///   a positive viewport height. For fill-height containers, keep a reasonable
///   pre-layout estimate in the model and correct it through `on_viewport`;
///   the first frame necessarily uses that estimate because real geometry only
///   exists after layout;
/// - vertical padding around the list is not included in the pitch math — put
///   it outside the scroll content or inside each row slot;
/// - `anchor-bottom` is not compatible with v0 because framework/bottom-anchor
///   initiated movement is not yet reported as a scroll-position fact.
///
/// Unknown or invalid geometry is deliberately safe rather than fast: zero
/// items render nothing, while invalid pitch/viewport/scroll input renders
/// the whole range instead of blanking existing content.
pub(all) struct VirtualWindow {
  /// first materialized item index, inclusive
  start : Int32
  /// last materialized item index, exclusive
  end : Int32
  /// height represented by unmaterialized items before `start`
  leading : Double
  /// height represented by unmaterialized items from `end` onward
  trailing : Double
}

///|
fn clamp_index(value : Int32, count : Int32) -> Int32 {
  if value < 0 {
    0
  } else if value > count {
    count
  } else {
    value
  }
}

///|
/// Compute the materialized window for a fixed-pitch vertical list.
/// `item_pitch` is the distance between adjacent item slot tops. Overscan is
/// expressed in logical pixels, not item count, so callers can use a small
/// fraction or multiple of the viewport without knowing row counts.
pub fn virtual_window(
  count : Int32,
  item_pitch : Double,
  scroll_offset : Double,
  viewport_height : Double,
  overscan~ : Double = 0.0,
) -> VirtualWindow {
  if count <= 0 {
    return { start: 0, end: 0, leading: 0.0, trailing: 0.0 }
  }
  if !item_pitch.is_finite() ||
    item_pitch <= 0.0 ||
    !viewport_height.is_finite() ||
    viewport_height <= 0.0 ||
    !scroll_offset.is_finite() {
    return { start: 0, end: count, leading: 0.0, trailing: 0.0 }
  }
  let content_h = count.to_double() * item_pitch
  let safe_overscan = if overscan > 0.0 {
    if overscan > content_h {
      content_h
    } else {
      overscan
    }
  } else {
    0.0
  }
  let max_offset = if content_h > viewport_height {
    content_h - viewport_height
  } else {
    0.0
  }
  let effective_offset = if scroll_offset < 0.0 {
    0.0
  } else if scroll_offset > max_offset {
    max_offset
  } else {
    scroll_offset
  }
  let first_y = if effective_offset - safe_overscan > 0.0 {
    effective_offset - safe_overscan
  } else {
    0.0
  }
  let raw_last_y = effective_offset + viewport_height + safe_overscan
  let last_y = if raw_last_y < content_h { raw_last_y } else { content_h }
  let start = clamp_index((first_y / item_pitch).floor().to_int(), count)
  let mut end = clamp_index((last_y / item_pitch).ceil().to_int(), count)
  if end < start {
    end = start
  }
  {
    start,
    end,
    leading: start.to_double() * item_pitch,
    trailing: (count - end).to_double() * item_pitch,
  }
}

///|
fn[Msg] fixed_spacer(
  key : String,
  height : Double,
) -> Node[Msg] {
  Node::new(Spacer, key~, props=[
    Width(Size::Fill),
    Height(Size::Px(height)),
  ])
}

///|
/// Materialize the visible window of a fixed-pitch vertical list as an
/// ordinary column. The returned node is intended to be the direct child of
/// `scroll`. Because the output is ordinary dengui nodes, this works for both
/// semantic and canvas backends and remains inspectable by `ui_tree`.
///
/// `props` are column props for the content container. Do not set vertical
/// `Gap` there: item pitch already owns inter-item spacing. Use stable keys on
/// item nodes so window movement reorders/reuses rows instead of replacing
/// the whole list.
pub fn[Msg] virtual_list(
  count : Int32,
  item_pitch : Double,
  scroll_offset : Double,
  viewport_height : Double,
  item : (Int32) -> Node[Msg],
  overscan~ : Double = 0.0,
  key~ : String = "",
  props~ : Array[Prop] = [],
) -> Node[Msg] {
  let window = virtual_window(
    count,
    item_pitch,
    scroll_offset,
    viewport_height,
    overscan~,
  )
  let children : Array[Node[Msg]] = []
  if window.leading > 0.0 {
    children.push(fixed_spacer(key + ".leading", window.leading))
  }
  for i in window.start..<window.end {
    children.push(item(i))
  }
  if window.trailing > 0.0 {
    children.push(fixed_spacer(key + ".trailing", window.trailing))
  }
  Node::new(Column, key~, props~, children~)
}
