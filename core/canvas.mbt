///|
/// The canvas app: the native rendering pipeline.
/// view → layout → display list, plus hit testing over the box tree.
/// Pure MoonBit — the shell only supplies a measure implementation,
/// forwards pointer coordinates, and paints what it is told.
pub struct CanvasApp[Model, Msg] {
  mut model : Model
  update : (Msg, Model) -> Model
  view : (Model) -> Array[Node[Msg]]
  mut boxes : Array[Box[Msg]]
  mut frame : Frame
  /// Scroll offsets keyed by scroll-node key ("" for unkeyed — the first
  /// unkeyed scroll node shares that slot, so key your scroll nodes).
  /// This is ephemeral view state, deliberately NOT in the model:
  /// viewport position is not user-meaningful data, must survive model
  /// updates, and has no business in the journal.
  scroll_offsets : Map[String, Double]
  /// Last viewport height fact emitted per scroll key. These facts are
  /// backend geometry, not model state; they are queued rather than applied
  /// re-entrantly while a frame is being produced.
  viewport_heights : Map[String, Double]
  priv mut pending_viewport_messages : Array[Msg]
  priv mut hover_path : Array[HoverTarget[Msg]]
}

///|
pub fn[Model, Msg] CanvasApp::new(
  model : Model,
  update : (Msg, Model) -> Model,
  view : (Model) -> Array[Node[Msg]],
) -> CanvasApp[Model, Msg] {
  {
    model,
    update,
    view,
    boxes: [],
    frame: { commands: [], input: None, },
    scroll_offsets: {},
    viewport_heights: {},
    pending_viewport_messages: [],
    hover_path: [],
  }
}

///|
/// Run the pipeline for the current model at the given width.
pub fn[Model, Msg] CanvasApp::render(
  self : CanvasApp[Model, Msg],
  width : Double,
  measure : (String, Double, Bool, Double) -> (Double, Double),
  height~ : Double = 0.0,
) -> Frame {
  self.render_internal(width, measure, height, true)
}

///|
/// Render for observation only. Unlike a real pull this must not emit
/// geometry facts: a debug frame query can otherwise overwrite host geometry
/// with canvas measurements even though nothing was presented.
pub fn[Model, Msg] CanvasApp::render_observation(
  self : CanvasApp[Model, Msg],
  width : Double,
  measure : (String, Double, Bool, Double) -> (Double, Double),
  height~ : Double = 0.0,
) -> Frame {
  self.render_internal(width, measure, height, false)
}

///|
fn[Model, Msg] CanvasApp::render_internal(
  self : CanvasApp[Model, Msg],
  width : Double,
  measure : (String, Double, Bool, Double) -> (Double, Double),
  height : Double,
  queue_viewport : Bool,
) -> Frame {
  let nodes = (self.view)(self.model)
  let boxes : Array[Box[Msg]] = []
  let mut y = 0.0
  for node in nodes {
    // roots asking for fill height get the window height
    let wants_fill = {
      let mut found = false
      for p in node.props {
        if p is Height(Fill) {
          found = true
        }
      }
      found
    }
    let b = if wants_fill && height > 0.0 {
      layout(
        node,
        0.0,
        y,
        width,
        measure,
        height_override=height,
        height_basis=height,
      )
    } else {
      layout(node, 0.0, y, width, measure, height_basis=height)
    }
    boxes.push(b)
    y = y + b.h
  }
  for b in boxes {
    apply_scroll_offsets(b, self.scroll_offsets)
    if queue_viewport {
      queue_viewport_events(b, self.viewport_heights, self.pending_viewport_messages)
    }
  }
  self.boxes = boxes
  self.frame = render_frame(boxes)
  self.frame
}

///|
/// Queue viewport-height facts for scroll nodes whose laid-out height changed.
/// The fact is `b.h` on both scroll axes; horizontal main-axis width is not
/// part of this contract.
/// The message is not dispatched here: render is a pull and must not mutate
/// the model re-entrantly. Shells drain the queue after accepting the frame,
/// then invalidate so the next frame uses the corrected geometry fact.
fn[Msg] queue_viewport_events(
  b : Box[Msg],
  heights : Map[String, Double],
  out : Array[Msg],
) -> Unit {
  if b.node.kind is Scroll && b.h.is_finite() && b.h > 0.0 {
    let unchanged = match heights.get(b.node.key) {
      Some(old) => old == b.h
      None => false
    }
    if !unchanged {
      heights[b.node.key] = b.h
      for pair in b.node.on {
        if pair.0 is Viewport && pair.1 is Handler::Number(make_msg) {
          out.push(make_msg(b.h))
        }
      }
    }
  }
  for child in b.children {
    queue_viewport_events(child, heights, out)
  }
}

///|
/// Apply viewport-height messages queued by the previous render. Returns
/// true when at least one message mutated the model and the caller should
/// invalidate/pull another frame. The already returned frame is not wrong —
/// it is the best frame possible with the previous geometry fact.
pub fn[Model, Msg] CanvasApp::drain_viewport_events(
  self : CanvasApp[Model, Msg],
) -> Bool {
  if self.pending_viewport_messages.length() == 0 {
    return false
  }
  let pending = self.pending_viewport_messages.copy()
  self.pending_viewport_messages = []
  for msg in pending {
    self.model = (self.update)(msg, self.model)
  }
  true
}

///|
fn[Msg] wants_anchor_bottom(node : Node[Msg]) -> Bool {
  for p in node.props {
    if p is AnchorBottom(true) {
      return true
    }
  }
  false
}

///|
/// Translate the children of scroll containers by their current offset.
/// Done once, on the box tree, so painting and hit-testing share the
/// same coordinates — one source of truth, no inverse math anywhere.
fn[Msg] apply_scroll_offsets(
  b : Box[Msg],
  offsets : Map[String, Double],
) -> Unit {
  if b.node.kind is Scroll {
    let horizontal = scroll_axis_value(b.node.props) is Horizontal
    let content_extent = if horizontal { b.content_w } else { b.content_h }
    let viewport_extent = if horizontal { b.w } else { b.h }
    // Bottom-anchored scrollers start at the latest content. The offset is
    // materialized on first layout: without that, the user's first wheel
    // event would be interpreted relative to zero and jump back to the top.
    if !horizontal && offsets.get(b.node.key) is None && wants_anchor_bottom(b.node) {
      let max_offset = if content_extent > viewport_extent {
        content_extent - viewport_extent
      } else {
        0.0
      }
      if max_offset > 0.0 {
        offsets[b.node.key] = max_offset
      }
    }
    // Clamp at apply time, not at write time: content extent is only
    // known here, after layout. This is what makes pin-to-bottom correct —
    // a pinned offset of infinity lands exactly on the newest content
    // no matter how much the content grew since the pin was written.
    let max_offset = if content_extent > viewport_extent {
      content_extent - viewport_extent
    } else {
      0.0
    }
    let raw = offsets.get(b.node.key).unwrap_or(0.0)
    let offset = if raw > max_offset {
      max_offset
    } else if raw < 0.0 {
      0.0
    } else {
      raw
    }
    b.scrolled_by = offset
    if offset != 0.0 {
      for child in b.children {
        if horizontal {
          translate_box_xy(child, -offset, 0.0)
        } else {
          translate_box_xy(child, 0.0, -offset)
        }
      }
    }
  }
  for child in b.children {
    apply_scroll_offsets(child, offsets)
  }
}

///|
fn[Msg] translate_box_xy(b : Box[Msg], dx : Double, dy : Double) -> Unit {
  b.x = b.x + dx
  b.y = b.y + dy
  for child in b.children {
    translate_box_xy(child, dx, dy)
  }
}

///|
fn[Msg] hit_in_box(b : Box[Msg], x : Double, y : Double) -> Bool {
  x >= b.x && x <= b.x + b.w && y >= b.y && y <= b.y + b.h
}

///|
/// Deepest-first search for a box that contains the point and carries
/// a click handler. Children paint on top of parents, so they win.
fn[Msg] find_click(b : Box[Msg], x : Double, y : Double) -> Handler[Msg]? {
  return find_click_clipped(b, x, y, clip=None)
}

///|
/// `clip` is the enclosing scroll viewport, if any: content scrolled
/// outside it is not hittable, exactly as it is not visible.
fn[Msg] find_click_clipped(
  b : Box[Msg],
  x : Double,
  y : Double,
  clip~ : (Double, Double, Double, Double)?,
) -> Handler[Msg]? {
  if !hit_in_box(b, x, y) {
    return None
  }
  match clip {
    Some((cx, cy, cw, ch)) =>
      if x < cx || x > cx + cw || y < cy || y > cy + ch {
        return None
      }
    None => ()
  }
  let child_clip = if b.node.kind is Scroll {
    Some((b.x, b.y, b.w, b.h))
  } else {
    clip
  }
  for i = b.children.length() - 1; i >= 0; i = i - 1 {
    match find_click_clipped(b.children[i], x, y, clip=child_clip) {
      Some(h) => return Some(h)
      None => ()
    }
  }
  for pair in b.node.on {
    if pair.0 is Click {
      return Some(pair.1)
    }
  }
  None
}

///|
fn[Msg] hover_path_segment(node : Node[Msg], index : Int) -> String {
  "/" +
  index.to_string() +
  "#" +
  kind_name(node.kind) +
  ":" +
  node.key +
  ":" +
  node_test_id(node)
}

///|
priv struct HoverTarget[Msg] {
  path : String
  handler : Handler[Msg]
}

///|
/// Collect the hover-handler chain under one point, deepest first. The
/// clipping rule matches click hit testing: content scrolled outside its
/// viewport is neither visible nor hoverable. `path` is box-tree position
/// within the current frame and is only an ephemeral identity for diffing
/// consecutive pointer positions.
fn[Msg] collect_hover_clipped(
  b : Box[Msg],
  x : Double,
  y : Double,
  clip~ : (Double, Double, Double, Double)?,
  path : String,
  out : Array[HoverTarget[Msg]],
) -> Bool {
  if !hit_in_box(b, x, y) {
    return false
  }
  match clip {
    Some((cx, cy, cw, ch)) =>
      if x < cx || x > cx + cw || y < cy || y > cy + ch {
        return false
      }
    None => ()
  }
  let child_clip = if b.node.kind is Scroll {
    Some((b.x, b.y, b.w, b.h))
  } else {
    clip
  }
  let mut found = false
  for i = b.children.length() - 1; i >= 0; i = i - 1 {
    if collect_hover_clipped(
      b.children[i],
      x,
      y,
      clip=child_clip,
      path + hover_path_segment(b.children[i].node, i),
      out,
    ) {
      found = true
      break
    }
  }
  for pair in b.node.on {
    if pair.0 is Hover {
      out.push({ path, handler: pair.1 })
      found = true
      break
    }
  }
  found
}

///|
fn[Msg] hover_targets_outer_first(
  deepest : Array[HoverTarget[Msg]],
) -> Array[HoverTarget[Msg]] {
  let result : Array[HoverTarget[Msg]] = []
  for i = deepest.length() - 1; i >= 0; i = i - 1 {
    result.push(deepest[i])
  }
  result
}

///|
fn[Model, Msg] CanvasApp::dispatch_scroll(
  self : CanvasApp[Model, Msg],
  node : Node[Msg],
  offset : Double,
) -> Unit {
  for pair in node.on {
    if pair.0 is Scroll {
      match pair.1 {
        Handler::Number(f) =>
          self.model = (self.update)(f(offset), self.model)
        _ => ()
      }
    }
  }
}

///|
fn[Model, Msg] CanvasApp::dispatch_hover(
  self : CanvasApp[Model, Msg],
  handler : Handler[Msg],
  inside : Bool,
) -> Bool {
  match handler {
    Handler::Bool(f) => {
      self.model = (self.update)(f(inside), self.model)
      true
    }
    _ => false
  }
}

///|
/// Pointer motion over the canvas. Coordinates remain shell/canvas
/// mechanism; app messages receive only typed hover enter/leave state.
/// Returns true when at least one hover transition dispatched a message,
/// so shells can avoid invalidating a frame for motion over dead space.
pub fn[Model, Msg] CanvasApp::pointer_move(
  self : CanvasApp[Model, Msg],
  x : Double,
  y : Double,
) -> Bool {
  let deepest : Array[HoverTarget[Msg]] = []
  for i = self.boxes.length() - 1; i >= 0; i = i - 1 {
    if collect_hover_clipped(
      self.boxes[i],
      x,
      y,
      clip=None,
      hover_path_segment(self.boxes[i].node, i),
      deepest,
    ) {
      break
    }
  }
  let new_path = hover_targets_outer_first(deepest)
  let old_path = self.hover_path
  let mut common = 0
  while common < old_path.length() &&
        common < new_path.length() &&
        old_path[common].path == new_path[common].path {
    common = common + 1
  }
  let mut changed = false
  for i = old_path.length() - 1; i >= common; i = i - 1 {
    if self.dispatch_hover(old_path[i].handler, false) {
      changed = true
    }
  }
  for i in common..<new_path.length() {
    if self.dispatch_hover(new_path[i].handler, true) {
      changed = true
    }
  }
  self.hover_path = new_path
  changed
}

///|
/// Hit test and dispatch. Returns true when a handler consumed the tap.
pub fn[Model, Msg] CanvasApp::tap(
  self : CanvasApp[Model, Msg],
  x : Double,
  y : Double,
) -> Bool {
  for i = self.boxes.length() - 1; i >= 0; i = i - 1 {
    match find_click(self.boxes[i], x, y) {
      Some(Handler::Simple(msg)) => {
        self.model = (self.update)(msg, self.model)
        return true
      }
      Some(Handler::Text(f)) => {
        self.model = (self.update)(f(""), self.model)
        return true
      }
      Some(Handler::Bool(f)) => {
        self.model = (self.update)(f(true), self.model)
        return true
      }
      Some(Handler::Number(f)) => {
        self.model = (self.update)(f(0.0), self.model)
        return true
      }
      None => ()
    }
  }
  false
}

///|
pub fn[Model, Msg] CanvasApp::get_model(self : CanvasApp[Model, Msg]) -> Model {
  self.model
}

///|
/// Direct dispatch for shell-originated events (overlay input text
/// changes, submit, menu commands).
pub fn[Model, Msg] CanvasApp::dispatch(
  self : CanvasApp[Model, Msg],
  msg : Msg,
) -> Unit {
  self.model = (self.update)(msg, self.model)
}

///|
/// Deepest scroll container under the point that owns the requested axis.
/// A mismatched nested scroller does not block an outer scroller on the
/// gesture's actual axis.
fn[Msg] find_scroll_axis(
  b : Box[Msg],
  x : Double,
  y : Double,
  axis : ScrollAxis,
) -> Box[Msg]? {
  if !hit_in_box(b, x, y) {
    return None
  }
  for i = b.children.length() - 1; i >= 0; i = i - 1 {
    match find_scroll_axis(b.children[i], x, y, axis) {
      Some(s) => return Some(s)
      None => ()
    }
  }
  if b.node.kind is Scroll && scroll_axis_value(b.node.props) == axis {
    return Some(b)
  }
  None
}

///|
fn double_abs(n : Double) -> Double {
  if n < 0.0 {
    -n
  } else {
    n
  }
}

///|
/// Two-dimensional wheel/trackpad scroll. The dominant delta chooses axis
/// ownership: horizontal scrollers consume x movement and vertical scrollers
/// consume y movement. A scroller does not consume movement on the other
/// axis merely because the pointer is inside it.
pub fn[Model, Msg] CanvasApp::wheel_xy(
  self : CanvasApp[Model, Msg],
  x : Double,
  y : Double,
  delta_x : Double,
  delta_y : Double,
) -> Bool {
  if delta_x == 0.0 && delta_y == 0.0 {
    return false
  }
  let horizontal = double_abs(delta_x) > double_abs(delta_y)
  let axis = if horizontal { ScrollAxis::Horizontal } else { ScrollAxis::Vertical }
  let delta = if horizontal { delta_x } else { delta_y }
  for i = self.boxes.length() - 1; i >= 0; i = i - 1 {
    match find_scroll_axis(self.boxes[i], x, y, axis) {
      Some(scroll_box) => {
        let key = scroll_box.node.key
        let raw_current = self.scroll_offsets.get(key).unwrap_or(0.0)
        let content_extent = if horizontal {
          scroll_box.content_w
        } else {
          scroll_box.content_h
        }
        let viewport_extent = if horizontal { scroll_box.w } else { scroll_box.h }
        let max_offset = if content_extent > viewport_extent {
          content_extent - viewport_extent
        } else {
          0.0
        }
        // Bottom pins and other out-of-range stored values are clamped on
        // render. Read the effective position before applying the delta;
        // otherwise the first wheel after a pin is a no-op that falsely
        // reports movement from the raw sentinel to the same bottom offset.
        let current = if raw_current > max_offset {
          max_offset
        } else if raw_current < 0.0 {
          0.0
        } else {
          raw_current
        }
        let mut next = current + delta
        if next < 0.0 {
          next = 0.0
        }
        if next > max_offset {
          next = max_offset
        }
        if next != current {
          self.scroll_offsets[key] = next
          self.dispatch_scroll(scroll_box.node, next)
        }
        return true
      }
      None => ()
    }
  }
  false
}

///|
/// Back-compatible vertical wheel entry. New hosts should use wheel_xy so
/// horizontal trackpad/touch deltas retain their axis.
pub fn[Model, Msg] CanvasApp::wheel(
  self : CanvasApp[Model, Msg],
  x : Double,
  y : Double,
  delta_y : Double,
) -> Bool {
  self.wheel_xy(x, y, 0.0, delta_y)
}

///|
/// Current scroll offset of a keyed scroll node — the app needs this
/// for "stick to bottom" logic in chat views.
pub fn[Model, Msg] CanvasApp::scroll_offset(
  self : CanvasApp[Model, Msg],
  key : String,
) -> Double {
  self.scroll_offsets.get(key).unwrap_or(0.0)
}

///|
/// Pin a keyed scroll container to its bottom — chat auto-stick semantics.
/// The pin is a sentinel, not a computed offset: apply-time clamping
/// lands it on the newest content every frame, so the pin survives
/// content growth. The user's first wheel event replaces the sentinel
/// with a concrete offset, which is exactly how unpinning should work.
pub fn[Model, Msg] CanvasApp::scroll_to_bottom(
  self : CanvasApp[Model, Msg],
  key : String,
) -> Unit {
  self.scroll_offsets[key] = 1.0e9
}

///|
/// Programmatic scroll control. Chat views pin to the bottom when new
/// content arrives and the user was already at the bottom.
pub fn[Model, Msg] CanvasApp::set_scroll(
  self : CanvasApp[Model, Msg],
  key : String,
  offset : Double,
) -> Unit {
  self.scroll_offsets[key] = offset
}
