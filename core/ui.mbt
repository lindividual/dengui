///|
/// Widget kinds: the semantic vocabulary of the framework.
/// Backends map these to DOM elements or native-rendered widgets.
#derive(Eq)
pub(all) enum Kind {
  Column
  Row
  /// Children share the same rect, painted in order — later on top.
  /// The z-stacking primitive (ZStack in SwiftUI terms): masks,
  /// floating panels and any "above the page" composition live here.
  Overlay
  Scroll
  Text
  Button
  TextInput
  Image
  Spacer
  /// Vector shape: SVG path data in the node's `text` slot, authored in
  /// a square viewport of `ShapeViewport` units (default 24) or an explicit
  /// rectangular `ShapeViewportSize`, aspect-fit and centered inside the
  /// node's box without distortion. Filled with the `Color` prop. Icons,
  /// transport glyphs and simple vector graphics live here — the portable
  /// answer to font glyphs, which depend on platform font coverage.
  Shape
  /// Paint-only raster leaf. The semantic tree owns the node's identity,
  /// layout footprint, accessibility metadata and events; the attached
  /// RasterSpec owns only the pixels inside that bounded rect.
  Raster
  Custom(String)
}

///|
/// Main scrolling direction. Vertical remains the default when the prop is
/// absent; horizontal scroll containers use x-axis geometry on hosts that
/// support it.
#derive(Eq)
pub(all) enum ScrollAxis {
  Vertical
  Horizontal
}

///|
/// Layout sizes in logical pixels.
#derive(Eq)
pub(all) enum Size {
  Auto
  Px(Double)
  Fill
  /// Fraction of the nearest definite constraint on the same axis, clamped
  /// to 0...1. Width normally has a definite constraint; height uses the
  /// parent/stage height only when that height is already definite.
  Fraction(Double)
}

///|
/// SwiftUI-style horizontal alignment for vertical stacks.
#derive(Eq)
pub(all) enum HorizontalAlignment {
  Leading
  Center
  Trailing
}

///|
/// SwiftUI-style vertical alignment for horizontal stacks.
#derive(Eq)
pub(all) enum VerticalAlignment {
  Top
  Center
  Bottom
}

///|
/// Two-dimensional alignment for z-stacks and frame content.
#derive(Eq)
pub(all) enum Alignment {
  TopLeading
  Top
  TopTrailing
  Leading
  Center
  Trailing
  BottomLeading
  Bottom
  BottomTrailing
}

///|
/// Typed properties. Nodes carry an array of these; backends read
/// what they understand. Colors are ARGB (0xAARRGGBB); use `rgb(r, g, b)`
/// for opaque colors — a bare 0xRRGGBB literal has alpha zero and
/// would paint nothing.
#derive(Eq)
pub(all) enum Prop {
  Width(Size)
  Height(Size)
  /// Border-box size limits in logical pixels. They clamp the resolved
  /// frame independently of prop order; if contradictory, the maximum wins.
  MinWidth(Double)
  MaxWidth(Double)
  MinHeight(Double)
  MaxHeight(Double)
  Gap(Double)
  /// Uniform logical-pixel padding shorthand. Edge-specific padding props
  /// override individual edges independently of prop array order.
  Padding(Double)
  PaddingTop(Double)
  PaddingLeading(Double)
  PaddingBottom(Double)
  PaddingTrailing(Double)
  /// Proportional main-axis share in Row/Column/vertical Scroll. A plain
  /// Spacer or main-axis Fill child has implicit weight 1; this prop overrides
  /// that implicit weight. Non-positive values are not flexible.
  LayoutWeight(Double)
  /// Main axis of a Scroll container. Absent means Vertical.
  ScrollAxis(ScrollAxis)
  /// Visual and hit-test translation that does not affect measurement,
  /// layout footprint, or sibling positions.
  Offset(Double, Double)
  FontSize(Double)
  Bold(Bool)
  /// Text decoration for completed/inactive content. Backends that cannot
  /// decorate glyph runs may ignore it; it is never the sole carrier of state.
  Strikethrough(Bool)
  Color(UInt32)
  Background(UInt32)
  Placeholder(String)
  Value(String)
  /// Portable input keyboard/entry mode. Values use HTML-like lowercase
  /// tokens (`text`, `email`, `numeric`, `decimal`, `tel`, `url`); hosts map
  /// what they support and treat unknown values as plain text.
  InputMode(String)
  /// Portable autocomplete/content semantic (`email`, `username`,
  /// `one-time-code`, `current-password`, `new-password`). Hosts map it to
  /// their native text-content/autofill systems when available.
  AutoComplete(String)
  /// Whether the platform should autocorrect committed text. Default is
  /// host-native behavior; explicit false matters for codes and addresses.
  AutoCorrect(Bool)
  /// HTML-like autocapitalization token: `none`, `sentences`, `words`, or
  /// `characters`. Hosts without the concept may ignore it.
  AutoCapitalize(String)
  /// Hide the insertion caret while keeping the native input fully interactive.
  /// Intended for inputs whose visual editing chrome is custom (for example
  /// OTP boxes); use sparingly because a hidden caret harms ordinary editing.
  CaretHidden(Bool)
  CornerRadius(Double)
  /// Strength hint for blurring content behind this node's background.
  /// Backends may map the continuous value to a platform material when
  /// exact radius control is not available.
  BackdropBlur(Double)
  /// Opts insertion and removal of this node into a short opacity fade.
  /// This is presentation metadata, not model state.
  FadeTransition(Bool)
  /// Declarative focus: the view derives it from the model, the shell
  /// applies it to the native overlay. Idempotent by construction.
  Focused(Bool)
  /// Scroll containers only: content sticks to the bottom edge.
  /// Chat semantics — when content is shorter than the viewport it
  /// hugs the bottom instead of floating at the top; when longer,
  /// normal scrolling applies.
  AnchorBottom(Bool)
  /// Cross-axis alignment for horizontal stacks (SwiftUI HStack alignment).
  HStackAlignment(VerticalAlignment)
  /// Cross-axis alignment for vertical stacks (SwiftUI VStack alignment).
  VStackAlignment(HorizontalAlignment)
  /// Two-dimensional alignment for overlay/z-stack children.
  ZStackAlignment(Alignment)
  /// Alignment of content inside a fixed or expanded frame.
  FrameAlignment(Alignment)
  /// Stable automation identity. Unlike `key`, this is not a
  /// reconciliation hint: once shipped, it is a contract for agents,
  /// tests and assistive tooling.
  TestId(String)
  /// Optional semantic role override. Backends normally infer role from
  /// `kind`; use this for custom widgets whose visual container is not
  /// their semantic role.
  SemanticRole(String)
  /// Human-meaningful accessible name. If absent, backends and agents
  /// fall back to visible text/placeholder/test id.
  AccessibilityLabel(String)
  /// Short interaction hint for assistive technology and agents.
  AccessibilityHint(String)
  /// Application-defined semantic state token (examples: `expanded`,
  /// `selected`, `busy`, `invalid`). Keep values stable and lowercase.
  SemanticState(String)
  /// Square viewport edge the path data of a Shape node is authored in.
  /// The shape aspect-fits into the node's box and centers on the unused axis.
  ShapeViewport(Double)
  /// Rectangular viewport size the path data of a Shape node is authored in.
  /// When present with two positive finite dimensions it is more specific
  /// than `ShapeViewport`; otherwise the square compatibility viewport is used.
  ShapeViewportSize(Double, Double)
}

///|
/// Events a node can emit. Payload-carrying events pair with
/// the matching Handler variant.
#derive(Eq)
pub(all) enum Event {
  Click
  Input
  Submit
  Hover
  Scroll
  /// Scroll containers only: the height of the scroll container's visible
  /// box in host logical units, on every `ScrollAxis`. For a horizontal
  /// scroller this is the cross-axis height, never the main-axis width.
  /// This is readback for layout-sensitive policies such as virtualization,
  /// not a controlled size prop.
  Viewport
}

///|
/// Typed event handlers. `Simple` fires a fixed message;
/// `Text` constructs the message from the event's string payload.
pub(all) enum Handler[Msg] {
  Simple(Msg)
  Text((String) -> Msg)
  Bool((Bool) -> Msg)
  Number((Double) -> Msg)
}

///|
/// The UI tree. Parameterized by the app's message type so events
/// are typed end to end — no stringly-typed actions anywhere.
pub(all) struct Node[Msg] {
  kind : Kind
  key : String
  props : Array[Prop]
  on : Array[(Event, Handler[Msg])]
  text : String
  raster : RasterSpec?
  children : Array[Node[Msg]]
}

///|
pub fn[Msg] Node::new(
  kind : Kind,
  key~ : String = "",
  props~ : Array[Prop] = [],
  on~ : Array[(Event, Handler[Msg])] = [],
  text~ : String = "",
  raster~ : RasterSpec? = None,
  children~ : Array[Node[Msg]] = [],
) -> Node[Msg] {
  { kind, key, props, on, text, raster, children, }
}

///|
/// Construct a portable raster leaf. Commands are authored in the explicit
/// viewport coordinate space, then aspect-fit into the laid-out node rect by
/// the backend. The leaf is paint-only in v0: node-level click/hover events
/// are ordinary semantic events, but there is no leaf-internal hit testing.
pub fn[Msg] raster(
  commands : Array[DrawCmd],
  viewport_width~ : Double,
  viewport_height~ : Double,
  key~ : String = "",
  props~ : Array[Prop] = [],
  on~ : Array[(Event, Handler[Msg])] = [],
) -> Node[Msg] {
  Node::new(
    Raster,
    key~,
    props~,
    on~,
    raster=Some({ viewport_width, viewport_height, commands }),
  )
}

///|
pub fn[Msg] column(
  children : Array[Node[Msg]],
  props~ : Array[Prop] = [],
) -> Node[Msg] {
  // Legacy compatibility: column() predates the SwiftUI-style vocabulary and
  // historically behaved as a leading-aligned vertical container. New code
  // should use vstack(), whose default alignment matches SwiftUI.
  let all = props.copy()
  all.push(VStackAlignment(HorizontalAlignment::Leading))
  Node::new(Column, props=all, children~)
}

///|
pub fn[Msg] row(
  children : Array[Node[Msg]],
  props~ : Array[Prop] = [],
) -> Node[Msg] {
  Node::new(Row, props~, children~)
}

///|
pub fn[Msg] hstack(
  children : Array[Node[Msg]],
  alignment~ : VerticalAlignment = VerticalAlignment::Center,
  spacing~ : Double = 0.0,
  props~ : Array[Prop] = [],
) -> Node[Msg] {
  let all = props.copy()
  all.push(Gap(spacing))
  all.push(HStackAlignment(alignment))
  Node::new(Row, props=all, children~)
}

///|
pub fn[Msg] vstack(
  children : Array[Node[Msg]],
  alignment~ : HorizontalAlignment = HorizontalAlignment::Center,
  spacing~ : Double = 0.0,
  props~ : Array[Prop] = [],
) -> Node[Msg] {
  let all = props.copy()
  all.push(Gap(spacing))
  all.push(VStackAlignment(alignment))
  Node::new(Column, props=all, children~)
}

///|
pub fn[Msg] zstack(
  children : Array[Node[Msg]],
  alignment~ : Alignment = Alignment::Center,
  props~ : Array[Prop] = [],
) -> Node[Msg] {
  let all = props.copy()
  all.push(ZStackAlignment(alignment))
  Node::new(Overlay, props=all, children~)
}

///|
pub fn[Msg] spacer(weight~ : Double = 1.0) -> Node[Msg] {
  // Plain spacers keep their historical implicit weight on the wire. Only a
  // non-default proportional share needs an explicit LayoutWeight prop.
  if weight == 1.0 {
    Node::new(Spacer)
  } else {
    Node::new(Spacer, props=[LayoutWeight(weight)])
  }
}

///|
/// A vector shape filled with the `Color` prop. `path` is SVG path data
/// (the `d` attribute: M/L/H/V/C/Q/Z commands), authored in a square
/// `viewport` × `viewport` coordinate space by default, aspect-fit and centered
/// inside the node's box. Positive finite `viewport_width` and
/// `viewport_height` select a rectangular authoring space such as an SVG
/// viewBox while preserving the same aspect-fit semantics. Size comes from
/// `Width`/`Height` props, defaulting to 24×24 — the icon grid the square
/// viewport convention matches.
pub fn[Msg] shape(
  path : String,
  viewport~ : Double = 24.0,
  viewport_width~ : Double = 0.0,
  viewport_height~ : Double = 0.0,
  props~ : Array[Prop] = [],
) -> Node[Msg] {
  let all = props.copy()
  all.push(ShapeViewport(viewport))
  if viewport_width.is_finite() &&
    viewport_width > 0.0 &&
    viewport_height.is_finite() &&
    viewport_height > 0.0 {
    all.push(ShapeViewportSize(viewport_width, viewport_height))
  }
  Node::new(Shape, props=all, text=path)
}

///|
pub fn[Msg] overlay(
  children : Array[Node[Msg]],
  key~ : String = "",
  props~ : Array[Prop] = [],
) -> Node[Msg] {
  Node::new(Overlay, key~, props~, children~)
}

///|
pub fn[Msg] scroll(
  child : Node[Msg],
  key~ : String = "",
  axis~ : ScrollAxis = ScrollAxis::Vertical,
  props~ : Array[Prop] = [],
) -> Node[Msg] {
  let all = props.copy()
  all.push(ScrollAxis(axis))
  Node::new(Scroll, key~, props=all, children=[child])
}

///|
/// A named image resource. The text slot is the host bundle/asset key (for
/// example an Apple asset or loose bundle resource name); hosts that cannot
/// resolve it show their placeholder rather than failing the tree. Sizing and
/// cropping come from the node's normal Width/Height frame.
pub fn[Msg] image(name : String, props~ : Array[Prop] = []) -> Node[Msg] {
  Node::new(Image, props~, text=name)
}

///|
pub fn[Msg] text(content : String, props~ : Array[Prop] = []) -> Node[Msg] {
  Node::new(Text, props~, text=content)
}

///|
pub fn[Msg] button(
  label : String,
  click : Msg,
  props~ : Array[Prop] = [],
) -> Node[Msg] {
  Node::new(Button, props~, text=label, on=[(Click, Handler::Simple(click))])
}

///|
pub fn[Msg] text_input(
  value : String,
  on_input : (String) -> Msg,
  on_submit~ : Msg? = None,
  key~ : String = "",
  props~ : Array[Prop] = [],
) -> Node[Msg] {
  let handlers : Array[(Event, Handler[Msg])] = [
    (Input, Handler::Text(on_input)),
  ]
  match on_submit {
    Some(msg) => handlers.push((Submit, Handler::Simple(msg)))
    None => ()
  }
  Node::new(TextInput, key~, props~, text=value, on=handlers)
}

///|
pub fn[Msg] Node::keyed(self : Node[Msg], key : String) -> Node[Msg] {
  { ..self, key, }
}

///|
/// Return a copy with one additional property. Helpers stay additive so
/// existing constructors remain small and backwards compatible.
pub fn[Msg] Node::with_prop(self : Node[Msg], prop : Prop) -> Node[Msg] {
  let props = self.props.copy()
  props.push(prop)
  { ..self, props, }
}

///|
pub fn[Msg] Node::on_click(self : Node[Msg], msg : Msg) -> Node[Msg] {
  let on = self.on.copy()
  on.push((Click, Handler::Simple(msg)))
  { ..self, on, }
}

///|
/// Attach a typed hover-state handler. `true` is enter and `false` is
/// leave; raw pointer coordinates deliberately stay inside backend hit
/// testing rather than crossing into app messages.
pub fn[Msg] Node::on_hover(
  self : Node[Msg],
  make_msg : (Bool) -> Msg,
) -> Node[Msg] {
  let on = self.on.copy()
  on.push((Hover, Handler::Bool(make_msg)))
  { ..self, on, }
}

///|
/// Attach a typed scroll-position readback handler. The payload is the
/// scroll container's current vertical offset in host logical units. Canvas
/// synthesizes the same event from wheel scrolling; semantic hosts report
/// their native scroller position. Raw wheel deltas remain backend input
/// mechanism rather than app messages.
pub fn[Msg] Node::on_scroll(
  self : Node[Msg],
  make_msg : (Double) -> Msg,
) -> Node[Msg] {
  let on = self.on.copy()
  on.push((Scroll, Handler::Number(make_msg)))
  { ..self, on, }
}

///|
/// Attach a typed scroll viewport-height readback handler. The payload is
/// always the visible box height, including on horizontal scrollers; a
/// width-only change is not a new fact. Semantic hosts report native
/// viewport geometry after layout/resize; canvas queues the same fact after
/// framework layout. Use a unique scroll key: viewport facts
/// share the scroll-state identity slot documented on `CanvasApp`.
pub fn[Msg] Node::on_viewport(
  self : Node[Msg],
  make_msg : (Double) -> Msg,
) -> Node[Msg] {
  let on = self.on.copy()
  on.push((Viewport, Handler::Number(make_msg)))
  { ..self, on, }
}

///|
pub fn[Msg] Node::test_id(self : Node[Msg], id : String) -> Node[Msg] {
  self.with_prop(Prop::TestId(id))
}

///|
pub fn[Msg] Node::accessibility(
  self : Node[Msg],
  label~ : String,
  hint~ : String = "",
) -> Node[Msg] {
  let node = self.with_prop(Prop::AccessibilityLabel(label))
  if hint == "" {
    node
  } else {
    node.with_prop(Prop::AccessibilityHint(hint))
  }
}

///|
pub fn[Msg] Node::semantic_state(self : Node[Msg], state : String) -> Node[Msg] {
  self.with_prop(Prop::SemanticState(state))
}

///|
/// Opaque color from RGB components.
pub fn rgb(r : Int32, g : Int32, b : Int32) -> UInt32 {
  (0xffU << 24) |
  (r.reinterpret_as_uint() << 16) |
  (g.reinterpret_as_uint() << 8) |
  b.reinterpret_as_uint()
}

///|
/// Color with explicit alpha (0 transparent, 255 opaque).
pub fn argb(a : Int32, r : Int32, g : Int32, b : Int32) -> UInt32 {
  ((a & 0xff).reinterpret_as_uint() << 24) |
  ((r & 0xff).reinterpret_as_uint() << 16) |
  ((g & 0xff).reinterpret_as_uint() << 8) |
  (b & 0xff).reinterpret_as_uint()
}

///|
pub extend Kind with Eq::{equal, not_equal}

///|
pub extend Size with Eq::{equal, not_equal}

///|
pub extend ScrollAxis with Eq::{equal, not_equal}

///|
pub extend HorizontalAlignment with Eq::{equal, not_equal}

///|
pub extend VerticalAlignment with Eq::{equal, not_equal}

///|
pub extend Alignment with Eq::{equal, not_equal}

///|
pub extend Prop with Eq::{equal, not_equal}

///|
pub extend Event with Eq::{equal, not_equal}
