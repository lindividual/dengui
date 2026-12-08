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

## Deliberately unsupported in v0

Do not assume these exist or degrade gracefully:

- wrapping rows/columns
- flex shrink factors beyond the platform default
- percentages
- margins
- grid
- baseline alignment
- multiline text alignment control
- RTL layout correctness
- SwiftUI layout priorities
- full `fixedSize` semantics
- custom SwiftUI `Layout` implementations
- safe-area/environment-driven layout rules beyond exported platform facts

When several of these become real requirements, the correct response is to
extend the contract by copying the relevant SwiftUI concept, not to invent a
new one.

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
