# Semantic contract v0.2

This document is the boundary contract for portable semantics added after the
v0.1 op protocol. It exists so new vocabulary does not become a collection of
host-specific workarounds.

## Three kinds of protocol objects

### Tree / state

Persistent semantic state describes what the interface currently is: widget
kind, layout constraints, control state, paint/style, presentation state, and
accessibility metadata. Tree state is diffed and mirrored through the existing
op protocol.

### Facts

Facts are host-to-runtime observations about things that already happened:
user input, scroll position, safe-area/viewport changes, HTTP responses,
authorization results, restored sessions, and service position updates. Facts
enter MoonBit in owner-thread order. UI events use semantic handler ids;
application-defined asynchronous facts use the production host-event channel
in `docs/host-events-v0.md`.

### Intents / effects

Intents are runtime-to-host requests for platform services. Continuously
owned state may be declarative intent (audio transport is the existing
example). One-shot operations such as HTTP requests, haptics, clipboard
writes, or authorization prompts need a correlated effect id and a fact sent
back with the same id. That outbound effect surface is not yet implemented;
do not encode one-shot effects as transient props.

## Prop rules

Props are unordered. Backends must not depend on the array order written by
an application. When two props express the same concept, the more specific
prop wins:

- `Padding(n)` is the uniform shorthand for all four edges.
- `PaddingTop`, `PaddingLeading`, `PaddingBottom`, and `PaddingTrailing`
  override only their own edge.
- `LayoutWeight(w)` overrides the implicit weight of `Spacer` or a main-axis
  `Fill` child.

Layout-affecting props are resolved before paint props. Paint props must not
change layout semantics.

## Layout v0.2 vocabulary

### Edge padding

`PaddingTop`, `PaddingLeading`, `PaddingBottom`, and `PaddingTrailing` are
logical-pixel insets. They are part of the node's border box for canvas
layout and map to native padding/inset modifiers on semantic backends.

### Layout weight

`LayoutWeight(w)` is a proportional main-axis share in `Row`, `Column`, and
vertical `Scroll` containers. `w <= 0` is not flexible. A plain `Spacer` or
a main-axis `Fill` child has implicit weight 1. Weight distributes only
leftover definite space; it does not force a content-sized parent to become
large. Backends that cannot represent proportional weights may fall back to
equal flexible space, but must not drop the child or make it zero-sized.

### Offset

`Offset(x, y)` moves a node visually and interactively without changing its
layout footprint or sibling positions. It is not a margin and does not affect
measurement. Overlay alignment still applies first; offset is then relative
to the aligned position.


### Size constraints and fractions

`MinWidth`, `MaxWidth`, `MinHeight`, and `MaxHeight` clamp the border box;
`Width(Fraction(n))` and `Height(Fraction(n))` size within the nearest
definite constraint on the same axis. The exact measurement rules are part
of `docs/layout-contract-v0.md`; semantic hosts must map the same contract
rather than treating percentages as paint or margins.

### Scroll axis

`ScrollAxis(axis)` selects the main scrolling axis of a `Scroll` container.
Absent means `vertical`; this preserves the v0.1 default. `horizontal`
switches scroll geometry, wheel/gesture ownership, and the numeric scroll
readback to x-axis offset. `anchor-bottom` is vertical-only and is ignored
for horizontal scrollers. `both` is deliberately not part of v0.2 because it
requires two-dimensional content extents and nested gesture arbitration.

Canvas implements the same single-axis geometry in shared MoonBit: horizontal
scrollers accumulate x content extent, consume x wheel/touch deltas, clip hit
testing on x, and report the numeric x offset. `both` remains absent. Semantic
hosts delegate geometry and gesture arbitration to their native scrollers.

## Raster leaves

`Raster` is a leaf kind for bounded custom painting inside a semantic tree. It
is not a parallel backend and it is not a container. The semantic tree owns the
node identity, size constraints, node-level events, test id, role and
accessibility metadata; the attached raster payload owns only paint commands
inside the laid-out rectangle.

v0 semantics are intentionally narrow:

- commands are authored in the explicit raster viewport coordinate space;
- backends aspect-fit that viewport into the laid-out leaf rect, center the
  unused axis, and clip painting to the leaf bounds;
- with no explicit height, the default intrinsic height follows the viewport
  aspect ratio for the resolved width when possible; invalid/missing payloads
  use the generic 80×80 leaf fallback;
- leaf children are not meaningful and backends may ignore them;
- there is no leaf-internal hit testing, focus, text input, selection or
  accessibility subtree;
- node-level click/hover remain ordinary semantic events;
- the leaf is opaque to accessibility: apps should provide a concise
  `AccessibilityLabel` and place real controls outside the leaf.

Command support is backend-specific v0. Rect is the baseline. Apple and DOM
also implement text, clip and vector shape; Apple raster text currently
honors explicit newlines but not word-wrap `maxW`. Compose implements
rect/vector shape but not raster text or nested clip commands. Unsupported paint commands
are decorative fallback, not permission to drop semantic controls or labels.

Raster payloads participate in reconciliation like props/text: unchanged
payloads emit no op; changed payloads update the existing instance and keep
its identity/handler ids stable.


## Vector shape viewport

`shape` is vector SVG path data authored in a logical viewport. The original
`ShapeViewport` prop remains the backwards-compatible square form and defaults
to 24×24. `ShapeViewportSize(width, height)` selects a rectangular authoring
viewport for assets whose natural SVG viewBox is not square. The two forms are
mutually redundant input rather than two rendering modes: backends resolve one
positive width and one positive height, then apply the same uniform aspect-fit
into the laid-out node box, centering on the unused axis. They never stretch
x/y independently. Raster `shape` commands follow the same contract. Their wire
payload keeps legacy `viewport` for older hosts and adds explicit
`viewport_width`/`viewport_height` for hosts that understand rectangular vector
space.

## Platform environment facts

Platform facts are not layout props. Hosts push them through the platform-info
channel, the shell normalizes Apple-flat, Android-nested, and web-flat
dialects, and application policy reads the typed `Environment`. Viewport facts
describe the host window/layout viewport before safe-area subtraction; the
typed environment exposes both those raw facts and derived safe dimensions.
Keyboard inset is additional bottom obstruction beyond bottom safe-area inset.
Facts invalidate the tree. v0.2 keeps host root placement conservative rather
than exposing an app-controlled full-bleed mode; apps consume the facts
explicitly for sizing, keyboard avoidance, and overlay policy. Web DOM's
viewport, visibility-state, CSS safe-area, device-pixel-ratio, and
reduce-motion meanings are defined in `docs/layout-contract-v0.md`; facts
without direct web equivalents remain absent rather than approximated.

## Fallback rules

Fallbacks are classified by behavior, not convenience:

- Decorative fallback: a backend may approximate or omit visual refinement
  when semantic meaning remains available elsewhere. Examples: blur strength,
  gradient shape, exact material.
- Layout fallback: a backend may approximate proportional weight or exact
  insets only within documented limits, but children must remain visible and
  interactive.
- Behavioral fallback: input, navigation, dismissal, and control behavior may
  not be dropped. Unsupported composite controls must degrade to a simpler
  control with equivalent behavior.

Unknown ops, kinds, props, or events remain non-fatal as in protocol v0.1,
but unsupported behavioral semantics require an explicit fallback rather
than silent omission.

## Capability matrix rule

A feature is not complete when one host happens to implement it. For each new
portable semantic, update `docs/capability-matrix-v0.md` with one of:

- exact: host implements the contract;
- approximate: host implements a documented degraded behavior;
- absent: host does not implement it and the contract states the fallback.

The matrix is part of the protocol contract, not marketing documentation.
