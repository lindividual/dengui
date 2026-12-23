# Perspective mark — status: ON HOLD (mechanism brief pending)

**As of 2026-12-23 14:25**, the lead put finalization on hold. The user's second sketch says the lamp mechanism is wrong: pages must fan/unfold around a **vertical spine like a book**, not be fixed inside the D backboard. A corrected structural brief is coming.

**Nothing final has been written.** `final/` does not exist; no final mark/lockup files were delivered. `branding/mark/` is untouched.

## Prototypes kept as reference (do not delete)
- `build/preview.png` — first upright/oblique family:
  - **A-oblique-upright** — thick upright D face, 100° partial fan on the face, raised thick spine, top/left thickness, soft floor shadow. (The A-family the lead selected before the hold.)
  - **B-tabletop-emblem** — same thick D lying on a tabletop, rotated ~20°, table glow/shadow.
  - **C-tabletop-tile** — tile emblem with the oblique D lamp.
- `build/preview2.png` — next iteration (upright 3/4):
  - **Ajar D** — back cover + fan-page fringe + clean front D cover (tabs mostly hidden; not strong enough yet).
  - **D Volume** — front fan on face + back-cover/back-fan peek + raised spine.
  - **C/D tiles** — tabletop tiles with the above.
- Source: `tools/preview.mjs`, `tools/preview2.mjs`, `tools/marks.mjs` (local D cover geometry, partial-fan, thick cover/back-fan builders; day/night themes).

## What is still valid / what likely changes
- Valid: the 2.5D language (thick upright D volume, 3/4 top-front-right, top/right cover thickness, amber gutter, serif lowercase wordmark lockup, day/night inversion), and the D-cover geometry helpers (stem 38, bowl r=100, hinge (38,100)) as a starting point.
- Likely invalid after the correction: any construction where the fan is fixed inside a D backboard, and the "back fan peek" (extra tabs) which the lead already rejected for 38px noise. The new mechanism should show the pages fanning around the vertical spine (book-like), with the D shape emerging from the cover + fanned pages.
- Micro/fallback: the current flat day/night mark in `branding/mark/` remains available at 16px.

## Next step
Wait for the corrected structural brief, then rebuild the primary geometry around the vertical-spine book mechanism, keep the A/B prototypes as reference, and only then produce `final/` (mark-day, mark-night, micro, lockup mock, ladders, README).

## Mechanism sketch observed (2026-12-23 14:26)
`branding/lamp/oblique/user-mechanism-sketch.png` shows a book-like mechanism: two covers meeting at a **vertical spine**, opened like a book; a page curves/fans around the vertical spine (arrow). So pages pivot around the spine as sheets, not as a fan fixed inside a D backboard.
Implication for the next mark: the D bowl should emerge from pages fanning around the vertical spine (with the spine/covers reading as the stem/thickness), seen from the oblique top angle. The old A/B constructions (fan inside a D face) are reference only; the back-fan peek is dropped. Awaiting the corrected structural brief before building/finalizing.
