# DengUI final mark — QA pass

**Date:** 2026-12-23 · **Reviewer:** mark-designer (task-2) · **Status:** final choice confirmed
**Assets reviewed (untouched, in `branding/mark/`):**

| asset | use | viewBox |
| --- | --- | --- |
| `dengui-mark.svg` | day mark (light backgrounds) | `112 48 294 420` |
| `dengui-mark-night.svg` | night mark (dark backgrounds) | `112 48 294 420` |
| `dengui-mark-glow.svg` | day mark + amber halo | `84 20 360 476` |
| `dengui-icon.svg` | rounded app / favicon tile | `0 0 64 64` |
| `dengui-icon-square.svg` | square favicon tile | `0 0 64 64` |

**Deliverables:** `QA-final/qa-contact-sheet.png` (rendered), `QA-final/qa-contact-sheet.html` (source), this report.
All renders are Chrome headless (1× DPR) of the untouched SVGs. Marks are portrait, so mark sizes are rendered heights; icon sizes are square edges. Light = `#FBF7EF`, night = `#0B111A` (the site's dark background).

## What was rendered
- 512 px proofs of mark-day, mark-glow, icon on cream; mark-night, mark-glow, icon-square on night.
- Size ladders at 16 / 24 / 32 / 48 / 64 / 128 px for all five assets on cream and night, plus two cross-background tests (night mark on cream, day mark on night).
- Header-like lockups at 40 px mark height with a “DengUI” wordmark and nav, on light and night, using both `mark` and `icon` tiles.

## Findings
**1. D readability at 16–32 px — PASS.** The day mark's dark cover + dark bowl rim hold the D while the cream fan and amber hinge carry the warmth. At 16 px the page gaps merge but the D silhouette and hinge dot survive. Night mark reads as a cream D at 16 px (cuts appear from ~24 px). Icon reads as a cream D on a navy tile from 16 px. No stem/bowl collapse.

**2. Does the fan read as folded paper (not a sunburst)? — PASS for the marks; WEAK for the icon.** At 48–64 px the six rounded cream leaves, dark gaps, half-disc hinge and cover slit read as a hand fan / lamp; at 128–512 px the fold shading and rounded leaf tips make the folding-paper reading clear. The dark gaps are wide and the cream leaves dominate, so it does not read as a sunburst. The icon is a deliberate simplification: its five gap cuts are clipped to short rim arcs, so the fan reading fades (see fix 1).

**3. Night mark — PASS.** High contrast cream D on night; the ink page cuts, gold hinge ring and vertical spine line read cleanly; cuts are visible from ~24–32 px. The glow ring is strong at 512 and still a single legible dot at 16. It reads as the same object as the day mark.

**4. Contour quality — clean at 512 px.** The fan leaves sit inside a dark bowl base, so the gaps are true cut-outs, not crease strokes; the leaf tips are clean along the outer arc, the cover/fan junction is clean and the hinge is crisp. No whiskers, hairline seams, double edges or stray points found. (For contrast: my own T1 prototype had crease wedges extending 2–3 units past the scalloped valleys at 512 px; the final's dark-bowl + gap-cut construction avoids that failure mode.)

**5. Colour / contrast — good in intended contexts; cross-use fails as expected.** Day mark on night: the ink cover merges with #0B111A and the D loses its stem (cross row). Night mark on cream: cream-on-cream, low contrast (cross row). These are pairing rules, not bugs. The glow variant on night is attractive as a hero (halo frames the dark cover) but the cover is low-contrast against the night background, so the night mark is the safer default. The icon's dark tile blends into a night page, but the cream D still reads. Palette cohesion with the cream/ink/orange landscape is strong: dark ink, warm paper, amber light, gold details, no stray hues.

**6. Header lockups — PASS.** At 40 px mark height, the D, cream fan and amber hinge are legible and balance the 29 px wordmark; the mark's cover edge lines up well with the cap height. Night mark + cream wordmark reads especially well. The icon tile in the header is also usable but reads more “app/product” than “brand”; the night icon tile's edge is subtle on night. Recommendation: `mark` / `mark-night` for the header, `icon` for favicon / app icon.

**7. Size notes.** At equal CSS height, `mark-glow.svg` shows its D ~12% smaller than `mark.svg` because its viewBox (360×476) includes the halo; if swapping the two in one slot, size the glow asset ~1.13× taller or accept the smaller D. Keep the genuine viewBoxes; do not crop the mark files to `0 0`.

## Verdict vs my T1 / C2
**Final choice confirmed.** The final mark is my T1 lineage done better: it keeps the clean shoulders and paper-fan bowl, then adds (a) a dark bowl base so the cream leaves/gaps read as cut paper and the D is stronger at 16–32 px, (b) six rounded leaves on a 150° fan with 15° cover shoulders, (c) a more crafted cover (gradient, gold slit, rivets), and (d) night + glow + icon derivatives. It fixes the small contour issue I had only spotted at 512 px in T1.
My C2 “counter lamp” is not clearly stronger for the brief: it gives a punchy D-with-window at 16 px, but the fan becomes a small inset and the mark loses the full folded-bowl reading at 64 px+; the final is the better primary brand mark. My Q1 “open folio” (closed D with a 3-page wedge) was a cleaner literal “slightly open” story but less convincing as a fanned book-lamp at header size. No reason to switch.

## Concrete fixes (2, both optional; no geometry/colour bugs in the marks)
1. **Icon fan reading (icon files only, optional).** The five cuts span only the outer rim (r 13→23 of 23): at 64–512 px the icon reads as a cream D with edge ticks + amber dot; at 16–24 px ticks vanish (D + dot). If the icon should echo the folded fan, extend those cuts toward the hinge (as the night mark does) or add a narrow ink cover inside the tile; if the solid D at 16 px is more important, keep it as is. Test 16/32 px after any change.
2. **Theme pairing guardrail (no redraw).** Map light → `mark.svg` (hero: `mark-glow.svg`), dark → `mark-night.svg`, favicon/app → `icon.svg` / `icon-square.svg`. Avoid day mark on night, night mark on cream, and mark-glow as the small/default dark asset. This can be a short note in the brand README and a `prefers-color-scheme` swap in the site.

**Minor technical note (not a fix):** shared gradient IDs within the day/glow pair (`dgm-*`) and the two icon files (`dgi-*`) make inlining both in one HTML document fragile; use `<img>` as the site does, or namespace IDs if inline use is planned.

## Files
- `branding/explorations/QA-final/qa-contact-sheet.png` — full QA sheet.
- `branding/explorations/QA-final/qa-contact-sheet.html` — sheet source (references assets by relative path).
- `branding/explorations/QA-final/QA-report.md` — this report.
- Exploration trail: `branding/explorations/build/proto*.png` (petal-fan, open-folio, counter-lamp, open-cover prototypes).
