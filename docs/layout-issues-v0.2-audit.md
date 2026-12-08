# Layout issue audit for v0.2

This note audits GitHub issues #12 and #24 against the current v0.2 layout
contract. It is a status document, not an expansion of the contract.

## Issue #12: measurement, insets, and device adaptation

Already present in the portable contract:

- `MinWidth`, `MaxWidth`, `MinHeight`, and `MaxHeight` clamp fixed, fill,
  fraction, and flexible sizing. A narrow-screen full-width column capped at
  420 px can be expressed as `Width(Fill)` plus `MaxWidth(420)`.
- `Width(Fraction(n))` and `Height(Fraction(n))` provide proportional sizing
  against the nearest definite constraint on the same axis. A stage-height
  band such as 72% can be expressed as `Height(Fraction(0.72))` when the
  stage/root height is definite.
- Hosts push viewport, safe-area inset, keyboard inset, OS/backend/host,
  font scale, reduce-motion, size-class, and lifecycle facts. The typed
  `Environment` exposes raw viewport dimensions plus derived safe width and
  safe height for application policy.
- `zstack`/`overlay` support portable alignment through `ZStackAlignment`;
  `FrameAlignment` positions content inside extra frame space; `Offset`
  provides an explicit post-layout translation.

Still open or only partial:

- There is no app-controlled full-bleed root mode. Native hosts keep normal
  content conservatively inside the system-safe region, so the combined
  pattern “content avoids safe area while background extends into it” is not
  yet fully portable even though the facts needed for the policy exist.
- Foldable, multi-window, and free-region geometry are not represented beyond
  the existing viewport/size-class facts.
- The required iOS coverage across portrait, wide-screen, and split-screen
  configurations is not established as a validated acceptance fixture.
- Cross-backend native layout is intentionally not pixel-identical: semantic
  hosts delegate final truth to their platform layout engines, while canvas
  uses the shared solver as raster truth.

Conclusion: issue #12 is substantially addressed for measurement vocabulary
and environment input, but should remain open for full-bleed/safe-area
composition policy, richer host geometry, and device-matrix validation.

## Issue #24: layout ergonomics

Already present in the portable contract:

- Edge-specific padding exists as `PaddingTop`, `PaddingLeading`,
  `PaddingBottom`, and `PaddingTrailing`; uniform `Padding` remains the
  shorthand.
- Stack spacing exists as `Gap`/`spacing`, avoiding many fixed spacer nodes.
- Proportional flexible space exists as `LayoutWeight`; `spacer(weight = 2.0)`
  is the ergonomic form for weighted flexible space. A 2:1 vertical rhythm no
  longer requires duplicating flexible spacer nodes.
- `Offset(x, y)` is available for direct child displacement. It is explicitly
  post-layout and does not reserve space or move siblings.

Still open or only partial:

- Edge padding is API-complete but composition semantics are not yet reliable
  in the reported Apple semantic case of a full-width control with an opaque
  background and horizontal edge padding. The current modifier ordering can
  leave the background at full width. This needs an explicit contract decision
  about whether padding is inside or outside frame/background styling, plus
  backend regression coverage; it should not be fixed by an ad-hoc ordering
  change that silently alters existing screens.
- There is no general child-specific before/after spacing prop beyond stack
  `Gap` and explicit padding/spacer composition.
- Deleting Madolumo's `horizontal_inset` and most `spacer_px` helpers is a
  useful acceptance test, but it is not yet validated end-to-end because of
  the padding/background composition gap.

Conclusion: issue #24 is partially addressed. The vocabulary for edge
insets, weighted spacing, stack gaps, and offsets now exists; the remaining
work is precise composition semantics and app-level migration validation.
