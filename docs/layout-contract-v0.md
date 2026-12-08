# Layout contract v0

Dengui borrows SwiftUI's layout vocabulary and mental model, but implements
only a small, explicit subset in shared MoonBit code. This is not full SwiftUI
compatibility and it does not expose SwiftUI's internal `Layout` protocol.

The rule for growth is: copy a SwiftUI concept only when a real UI needs it,
then define its exact dengui behavior. Do not invent a parallel layout
vocabulary.

## Supported vocabulary

| dengui | SwiftUI mental model |
|---|---|
| `hstack` | `HStack` |
| `vstack` | `VStack` |
| `zstack` | `ZStack` |
| `spacer()` | `Spacer` |
| `Gap` / `spacing` | stack spacing |
| `Padding` | `.padding()` uniform shorthand |
| `PaddingTop/Leading/Bottom/Trailing` | edge-specific `.padding(EdgeInsets)` |
| `LayoutWeight` | proportional flexible space |
| `Offset` | `.offset(x:y:)`, no layout footprint |
| `ScrollAxis` | vertical/horizontal scroll axis |
| `Width(Px)` / `Height(Px)` | fixed frame size |
| `Width(Fill)` / `Height(Fill)` | `frame(maxWidth/maxHeight: .infinity)` |
| `Width(Fraction(n))` / `Height(Fraction(n))` | proportional frame within a definite constraint |
| `MinWidth/MaxWidth/MinHeight/MaxHeight` | frame constraint clamp |
| `HStackAlignment` | `HStack(alignment:)` |
| `VStackAlignment` | `VStack(alignment:)` |
| `ZStackAlignment` | `ZStack(alignment:)` |
| `FrameAlignment` | `frame(alignment:)` |

`row`, `column`, and `overlay` remain as compatibility constructors for older
code. New code should use `hstack`, `vstack`, and `zstack`.

## Defaults

- `hstack` cross-axis alignment: `VerticalAlignment::Center`
- `vstack` cross-axis alignment: `HorizontalAlignment::Center`
- `zstack` alignment: `Alignment::Center`
- frame alignment: `Alignment::Center`, matching SwiftUI's frame default

The frame default matters. A fixed-size or fill frame does not automatically
make its content leading-aligned. Write leading explicitly when that is the
intended design:

```moonbit
@core.text(title, props=[
  @core.Width(@core.Size::Fill),
  @core.FrameAlignment(@core.Alignment::Leading),
])
```

This is the same mental model as:

```swift
Text(title)
  .frame(maxWidth: .infinity, alignment: .leading)
```


## Size constraints and fractions

`Size::Auto` is content-sized, `Px` is fixed, `Fill` takes the available
main/cross-axis constraint, and `Fraction(n)` takes `n` of the nearest
definite constraint on the same axis. Fractions are clamped to `0...1`.
Width normally has a definite parent or stage constraint. Height uses the
parent/stage height only when that height is already definite; in a
content-sized parent it falls back to content sizing rather than inventing a
height.

`MinWidth`, `MaxWidth`, `MinHeight`, and `MaxHeight` clamp the node's border
box after its size kind is resolved. Negative bounds clamp to zero; a minimum
larger than its maximum is treated as the maximum. `Fill` fills the clamped
constraint. Flexible `LayoutWeight` distribution also reserves explicit
minimums and redistributes space unused because of maximums.

## Alignment meaning

- `HStackAlignment` controls vertical positioning of children in an `hstack`.
- `VStackAlignment` controls horizontal positioning of children in a `vstack`.
- `ZStackAlignment` controls how overlapping children are positioned in a
  `zstack`.
- `FrameAlignment` controls how a view's content is positioned inside extra
  fixed or expanded frame space.

Main-axis distribution is explicit: use `spacer()`, `Fill`, or
`LayoutWeight`. `spacer(weight = 2.0)` is the ergonomic two-unit form;
`LayoutWeight` is proportional rather than a boolean flex-grow shorthand.
There is still no `justifyContent` replacement.


Horizontal scroll is a single-axis strip: children are content-sized along x
and accumulated into `content_w`; a main-axis `Fill` child is one
viewport-width page. `LayoutWeight` does not distribute space in horizontal
scroll because the scrolling main axis has no finite leftover space. Vertical
scroll keeps the existing column semantics.

## Raster leaf sizing

`raster` is a leaf, not a container. Its layout footprint follows the normal
width/height props. With no explicit height, the preferred height is derived
from the raster viewport aspect ratio at the resolved width
(`width * viewport_height / viewport_width`) when the viewport is valid;
otherwise it uses the generic 80×80 leaf fallback. Painting then aspect-fits
inside the final rect and is clipped to it. Raster size is layout input; the
drawing commands do not perform layout and cannot affect siblings.

## Deliberately unsupported in v0

Do not assume these exist or degrade gracefully:

- wrapping rows/columns
- flex shrink factors beyond the platform default
- margins
- grid
- baseline alignment
- multiline text alignment control
- RTL layout correctness
- SwiftUI layout priorities
- full `fixedSize` semantics
- custom SwiftUI `Layout` implementations
- app-controlled full-bleed/safe-area policy; v0.2 exposes the facts but keeps host root placement conservative

When several of these become real requirements, the correct response is to
extend the contract by copying the relevant SwiftUI concept, not to invent a
new one.


## Environment facts

Hosts push platform facts as JSON; the shell normalizes them into typed
`Environment` values for application layout policy. `viewport_width` and
`viewport_height` are the host window size in logical points before safe-area
insets are subtracted. `Environment::safe_width()` and
`Environment::safe_height()` are the derived content-sized viewport.
`keyboard_bottom_inset` is the additional obstruction beyond the bottom
safe-area inset, so subtracting both does not double-count a home indicator
or navigation bar. Capability fields include font scale/content size category,
reduce motion, horizontal/vertical size class, lifecycle, OS, backend, and
host.

Unknown facts use conservative defaults rather than failing the frame. A
platform-facts update invalidates the tree. v0.2 does not yet expose an
app-controlled full-bleed root mode: native hosts conservatively place normal
content in the system-safe region, while apps use the typed facts for
content sizing, composer avoidance, and overlay decisions.

### Web DOM fact semantics

The web DOM host uses the same whole-snapshot platform-info channel and flat
fact keys as the Apple hosts. DOM entry packages expose the channel with the
same small forwarding shape as native entries:

```moonbit
#export_name("deng_platform_info")
pub fn deng_platform_info(json : String) -> Unit {
  @webdom.set_platform_info(json)
}
```

Its fact choices are deliberately web-native:

- `viewport_width`/`viewport_height` are `window.innerWidth` and
  `window.innerHeight`: the CSS layout viewport in CSS pixels. This is the
  viewport in which the fixed app root is sized. It is not
  `visualViewport`: pinch/keyboard visual occlusion is a different fact that
  the web cannot currently attribute truthfully enough for the portable
  keyboard contract.
- `scale` is `window.devicePixelRatio`. Browser zoom is included because that
  is the backing scale exposed to web content.
- `os` is `web`. The host does not infer the underlying operating system from
  user-agent or platform hints; `backend`/`host` are `semantic`/`webdom`.
- safe-area insets are measured through CSS `env(safe-area-inset-*)` on a
  hidden probe. Physical left/right are mapped to leading/trailing according
  to the document direction. If the probe measurement is unavailable the keys
  are omitted; the typed `Environment` schema intentionally continues to use
  zero for both "unknown" and "measured zero", so raw presence is the only
  distinction.
- `lifecycle` is the exact `document.visibilityState` string (`visible`,
  `hidden`, or another browser-provided state), not a synthetic mobile scene
  phase.
- `reduce_motion` is the exact `(prefers-reduced-motion: reduce)` media query
  result.
- keyboard visibility/inset, font scale/content category, and size classes are
  omitted. `visualViewport` shrinkage cannot distinguish keyboard occlusion
  from browser chrome and other viewport behavior, and font scale/size class
  have no direct web equivalents.

Resize, visual-viewport resize, visibility, and reduce-motion changes push a
fresh snapshot. Because there is no reliable dedicated `devicePixelRatio`
event, the DOM host compares that one value on its existing animation-frame
pump and posts a snapshot when it changes. Snapshots are deduplicated before
crossing into MoonBit, and unchanged snapshots do not invalidate.

## Backend truth

There are two different kinds of geometry:

1. `layout` is dengui's shared framework estimate. It is deterministic,
   source-mapped, and useful for structure and approximate bounds.
2. `native_layout` is measured from real SwiftUI views for nodes with stable
   `test_id`s. On semantic Apple backends it is the closer representation of
   what the user sees.

Canvas is different: dengui's shared solver is the actual layout truth. The
semantic SwiftUI backend is also different: SwiftUI/UIKit own the final native
layout. `FrameAlignment` is mapped faithfully by the SwiftUI mirror; the pure
canvas solver still treats node sizes more directly and does not yet model
every inner-frame positioning nuance. This is a known v0 approximation, not
something callers should treat as pixel-perfect cross-backend equality.

`native_layout` is preference-driven and can lag the current output commit.
On Apple semantic hosts, completed preference flushes are reported back into
MoonBit with the output sequence and revision they belong to, so geometry
freshness is part of `wait_settle` ordering there: settle remains false until
the flush for the latest pulled output commit has completed. A bare
`native_layout` response still carries its revision and output-sequence
metadata so callers can detect staleness when they query outside a settled
point. Canvas backends do not need this ordering extension because their
framework layout already is raster hit-testing and painting truth.

## Backend note: web DOM

The web DOM backend (`webdom/`) maps this subset onto CSS: hstack/vstack to
flexbox row/column, zstack to grid stacking (`grid-area: 1/1`), spacer and
fill sizes to `flex-grow`/`align-self: stretch`, alignment props to
`align-items`/`place-items`. As on every semantic backend, the platform
(here the browser) is the layout truth; the mapping is deliberately small
and exact rather than clever.
