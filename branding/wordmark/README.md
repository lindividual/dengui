# DengUI — wordmark, lockups & brand foundations (v2, S1 opened-book mark)

Owner: brand-designer (task-6) · Scope: `branding/wordmark/` only · No existing repo files, docs/assets or website files were modified.

**v2 direction:** the primary mark is the final **S1 opened D book** — thick ink D covers joined at a vertical spine, D-shaped pages fanning between them, seen from a raised three-quarter view (lean 12°, elevation 38°, yaw 26°; covers 25°, pages 45°). Covers and pages form the D together. The wordmark stays **lowercase serif “dengui” + amber diamond tittle**, ink/cream palette unchanged. The old flat 150° D tile stays as the **micro mark / favicon**, never as the primary. v1 and the abandoned oblique-A direction are archived.

**Open the deliverables**

| What | File |
| --- | --- |
| Visual brand sheet v2 | [brand-sheet.png](brand-sheet.png) · [brand-sheet.html](brand-sheet.html) |
| Header comparison (both casings, light + night) — S1 final | [mockup/header-compare.png](mockup/header-compare.png) |
| Full header mockups | [mockup/header-light-lower.png](mockup/header-light-lower.png) · [header-dark-lower.png](mockup/header-dark-lower.png) · [header-light-mixed.png](mockup/header-light-mixed.png) · [header-dark-mixed.png](mockup/header-dark-mixed.png) |
| README lockup at 240 px | [mockup/readme-lockup.png](mockup/readme-lockup.png) |
| Palette tokens (unchanged) | [tokens/dengui.tokens.json](tokens/dengui.tokens.json) · [tokens/dengui.tokens.css](tokens/dengui.tokens.css) |
| Measurements | [metrics.json](metrics.json) |
| Archive | [archive/v1-flat-150deg/](archive/v1-flat-150deg/) · [archive/provisional-oblique-u3/](archive/provisional-oblique-u3/STATUS.md) |

## Recommendation

**Use lowercase `dengui` as the primary wordmark**, with the amber diamond tittle as its only colour accent. It is the wordmark on every current surface (header label, README, footer, `index.html` title). The S1 book mark carries the new 2.5D story; the wordmark stays quiet and literary beside it.

**`DengUI` is the alternate for comparison only** — single-family Iowan Bold with caps “UI” in vermilion `#C8421C` (peach on night). Complete and usable, but it needs a global copy change and adds an accent.

**Mark:** S1 opened D book, bare, no badge/tile in the header on either theme. Old flat D tile = micro/favicon/app icon only.

## The mark & story

灯 (`dēng`) is a lamp. The mark is a D-shaped book opened like a lamp: a clear D face — ink D cover rim, four fanned cream D pages, ink spine bar with brass pin, gold slit and amber gutter — plus three fanned D page/cover layers behind it. Layered D arcs; no page tabs, no ribbon, no crescent. Night is the cream inversion (cream covers, ink grooves, amber hinge). The wordmark answers in kind: an old-style serif with bookish curves, set tight and calm, and one diamond tittle lit amber like a wick. *书页沿书脊展开，灯光围成一个 D。*

Mark sources (lead/mark-designer-owned, not edited here): `branding/explorations/perspective-v2/final/mark-day.svg`, `mark-night.svg`, `bbox.json`, plus `mark-micro-day.svg`, `mark-micro-night.svg`, `mark-micro-tile.svg` for the micro/favicon family. This folder embeds copies in every lockup; nothing loads from the exploration folder at runtime.

## Typography (unchanged from v1)

- **Skeleton:** Iowan Old Style Bold (macOS system face), used only as a drawing skeleton. All final wordmarks and lockups are **outlined paths** — no `<text>`, no font files, no web-font licence, no kerning drift. The diamond tittle is Iowan's own tittle contour, recoloured.
- **Lowercase track (1/1000 em):** `d −8 · e −16 · n −12 · g −6 · u −17 · i −2`.
- **Lowercase metrics (em = 1000):** ascender 757 · x-height 500 · descender 255 · ink width 3130.4 · ink height 1011.8 (3.13 em × 1.012 em). ViewBox padding 26 units.
- **Alternate `DengUI`:** “Deng” at em 1000; caps “UI” at 84 % (Iowan Bold), `g→U` gap 58 units, `U→I` 34 units; ink width 3458.2 (3.458 em), height 955.1. UI vermilion on light, peach on night, ink in solid.
- **Colours:** ink `#14263B` on light (matched to the mark), cream `#F6EAD5` on night (matched to the night mark). Tittle `#B8741A` on light, `#F5C878` on night. Solid / one-colour wordmarks set the tittle in ink.
- **No crescent, no ribbon, no second typeface** in the wordmark or lockups.

## Lockups (self-contained SVGs, final S1 mark)

Files are in [lockup/](branding/wordmark/lockup/). No suffix = primary lowercase; `-alt` = `DengUI` alternate. Each file embeds the day mark (`*-light`) or night mark (`*-dark`) plus the outlined wordmark; no nested placeholder, no external images.

| File | Contents | ViewBox (units) | Aspect | At 38 px tall | At 240 px wide |
| --- | --- | --- | --- | --- | --- |
| `lockup-horizontal-light.svg` | primary · day S1 mark | 279.41 × 76.43 | 3.656 | 138.9 × 38 | 240 × 65.6 |
| `lockup-horizontal-dark.svg` | primary · night S1 mark | 279.41 × 76.43 | 3.656 | 138.9 × 38 | 240 × 65.6 |
| `lockup-stacked-light.svg` | primary · day S1 mark | 276.80 × 222.87 | 1.242 | 47.3 × 38 | 240 × 193.3 |
| `lockup-stacked-dark.svg` | primary · night S1 mark | 276.80 × 222.87 | 1.242 | 47.3 × 38 | 240 × 193.3 |
| `lockup-horizontal-alt-light.svg` | alternate · day S1 mark | 320.56 × 77.84 | 4.118 | 156.5 × 38 | 240 × 58.3 |
| `lockup-horizontal-alt-dark.svg` | alternate · night S1 mark | 320.56 × 77.84 | 4.118 | 156.5 × 38 | 240 × 58.3 |
| `lockup-stacked-alt-light.svg` | alternate · day S1 mark | 329.03 × 224.66 | 1.465 | 55.7 × 38 | 240 × 163.9 |
| `lockup-stacked-alt-dark.svg` | alternate · night S1 mark | 329.03 × 224.66 | 1.465 | 55.7 × 38 | 240 × 163.9 |

**Geometry rules (tuned for the thicker S1 book mark)**

- **Mark slot:** solid bbox from `bbox.json` — `x 13.57–49.18, y 6.35–56.24` = 35.61 × 49.88 units, aspect **0.714** (soft floor shadow/glow excluded) — is mapped to **64 units high**, giving visible mark width **45.68 units**. Clear space `0.5 × D height` = 24.94 units (same ratio as 32 units at the 64-unit slot).
- **Horizontal:** mark height = **1.25 × wordmark cap (ascender) height** → wordmark em 67.64 units (lower) / 73.12 (alternate); mark edge → first letter = **14 units = 0.22 × mark height**; wordmark ink optically centred on the mark height (Y). The S1 mark is wider and heavier than the flat D, so ratio 1.25 + a tighter 14-unit gap keeps the full lockup at 138.9 px at 38 px tall — within a pixel of v1’s 139 px — instead of making the header wider.
- **Stacked:** mark height 104 units and **1.60 × cap** (em 85.87 lower / 92.83 alternate), 24 units between mark and ink, mark centred above the wordmark. The mark gets extra weight so it reads as the apex.
- **Clear space:** 0.5 × mark height on all sides; 0.25 × is the absolute floor. Never crowd the tittle.
- **Minimum sizes:** horizontal **120 px wide** (≈ 32.8 px tall), stacked **96 px wide**, wordmark alone **88 px wide** (solid version under 120 px), bare S1 mark **20 px**. Print: horizontal ≥ 30 mm wide.
- **Targets:** header lockup **38 px tall** (≈ 138.9 px wide; mark ≈ 31.8 px, em ≈ 33.6 px); mobile 33 px (≈ 120.6 px); footer 30 px (≈ 109.7 px); README **240 px wide** (≈ 65.6 px tall; em ≈ 58.2 px).
- The site embeds the lockup as one image; the 4-unit viewBox pad is antialiasing only, not clear space.

## Micro mark & icons

The old flat 150° D is the **micro mark** and is the only mark intended for 16–40 px:

- [micro/micro-day.svg](micro/micro-day.svg), [micro/micro-night.svg](micro/micro-night.svg) — flat D day/night copies (originally v1).
- [micro/micro-tile.svg](micro/micro-tile.svg) — rounded ink tile favicon (same bytes as `icons/favicon.svg`).
- [icons/](branding/wordmark/icons/) — `favicon.svg`, `favicon-{16,32,48,256}.png`, `app-icon.svg` / `app-icon-square.svg` / `app-icon-rounded.svg`, `app-icon-{1024,512}.png`, `app-icon-rounded-{1024,512,256,128}.png`, `apple-touch-icon-180.png`, `avatar-1024.png`, `badge.svg`. These are copies of the mark owner's tile; PNGs were rasterised at 1024 and downscaled with Lanczos.
- The S1 book mark is **not** used as a 16 px favicon: its covers, leaves and glow collapse into noise. Keep the flat tile there. The header, footer, README and all primary lockups use S1 only.

## Colour (unchanged tokens)

In [tokens/dengui.tokens.css](tokens/dengui.tokens.css) (`--dg-*` prefix) and [tokens/dengui.tokens.json](tokens/dengui.tokens.json). Selected contrast values (computed sRGB):

| Pair | Ratio | Use |
| --- | --- | --- |
| Ink `#14263B` on Paper `#FAF9F6` | 14.56 : 1 (AAA) | text, light wordmark |
| Cream `#F6EAD5` on Night `#0B111A` | 15.91 : 1 (AAA) | dark wordmark |
| Vermilion `#C8421C` on Paper | 4.69 : 1 (AA) | links, UI accent, “UI” |
| Clay `#B33A16` on Paper | 5.64 : 1 (AA) | small text accent |
| Ember `#D74C20` on Paper | 4.03 : 1 | site action, large text/graphics only |
| Honey `#B8741A` on Paper | 3.59 : 1 | tittle / graphic only (≥ 3:1) |
| Amber `#F5C878` on Night | 12.09 : 1 (AAA) | dark tittle, glow |
| Peach `#FF9A63` on Night | 9.06 : 1 (AAA) | dark UI accent |
| Walnut `#7C441F` on Paper | 7.38 : 1 (AAA) | 3D cover reference, editorial |
| Amber `#F5C878` on Paper | 1.49 : 1 | decorative glow / illustration only — never text |
| Cobalt `#1F51CC` on Paper | 6.42 : 1 (AA) | optional legacy utility, code/info |

The mark’s own palette (ink `#14263B`, warm paper/amber pages `#FFB23E`–`#F5C878`, walnut `#7C441F`, cream `#F6EAD5` for night) is preserved inside the lockups. Wordmark accent roles: honey `#B8741A` (light tittle) and vermilion `#C8421C` (alternate “UI”); no other colour is added to the wordmark.

## Reproducibility: outlined SVG vs font stack

**Option A — outlined SVG lockup (recommended).** One image per theme; pixel-exact on Web, iOS, Android and macOS; no font licence; crisp at 38 px and 240 px; the S1 mark, spacing and tittle are guaranteed.

```html
<!-- website/public header: one image replaces icon + text; copy lockups from branding/wordmark/lockup/ -->
<a id="logo" href="#home" aria-label="dengui 首页">
  <img src="dengui-lockup-light.svg" alt="dengui" height="38">
</a>
<!-- night theme: swap to dengui-lockup-dark.svg (night S1 mark + cream wordmark) -->
```

```html
<!-- README (works with GitHub's prefers-color-scheme) -->
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./dengui-lockup-dark.svg">
  <img src="./dengui-lockup-light.svg" width="240" alt="dengui">
</picture>
```

Trade-offs: the wordmark is not selectable text (alt/aria-label cover this; add an SR-only “DengUI” in the header link if you want it announced as a name); any copy or wordmark change means re-exporting a vector.

**Option B — live font stack (fallback only, not for the logo).**

```css
font-family: "Iowan Old Style", "Palatino Linotype", Palatino, "Book Antiqua", Georgia, serif;
font-weight: 700; letter-spacing: -0.035em;
```

Iowan Old Style ships with macOS and cannot be redistributed as a web font. On Windows/Linux the stack falls back to Palatino/Georgia, losing the single-storey g, the tuned spacing and the diamond tittle; a plain-text i-dot cannot be recoloured amber, so the wordmark's only accent disappears. Use Option B for editorial headings and body copy only, never for the header or README logo.

## Accessibility

- Every SVG carries `role="img"` and an `aria-label`; use `alt="dengui"` on `<img>`. The header logo link needs an accessible name (e.g. `aria-label="dengui 首页"`).
- Wordmark inks exceed 14:1 on their intended grounds; the tittle clears the 3:1 non-text floor on light and > 12:1 on night. Don't lower opacity or add glows behind text.
- Colour is never the only signal: “UI” is also distinguished by case; the tittle is a shape, not just a colour.
- Dark mode: swap the `-dark` asset (night S1 mark + cream wordmark). Do not invert, filter, or recolour the light mark; do not use the flat-D tile in the header.
- The S1 mark's floor shadow/gutter glow are decorative; they are not required to understand the shape and are excluded from the solid bbox that sets sizing and clear space.
- No animation, flashing or motion in any asset; SVGs are static and scale without raster blur.
- At 16 px use the flat micro tile; if the 16 px tile reads too busy in a real tab, ask the mark owner for a simplified cut rather than redrawing it here.

## File map

```
branding/wordmark/
  README.md                              this file (v2)
  brand-sheet.html / brand-sheet.png     v2 sheet (2160 × 14325): S1 mark → lockups → colour/type → use
  metrics.json                           computed bounds, ratios, tokens, mark source paths
  wordmark/                              outlined wordmarks (unchanged): wordmark-{lower,mixed}-{light,dark,solid}.svg
  lockup/                                S1 lockups (light/dark × horizontal/stacked × primary/alt)
  micro/                                 old flat D micro: micro-day.svg, micro-night.svg, micro-tile.svg, micro-icon.svg
  icons/                                 flat-D tile favicon/app icon SVGs + PNG exports (16–1024, avatar, apple-touch)
  tokens/                                dengui.tokens.css, dengui.tokens.json (unchanged palette)
  mockup/                                header-{light,dark}-{lower,mixed}.png (2880 × 1800), header-compare.png,
                                         readme-lockup.png, _*.html sources, _crop-*.png intermediates
  archive/v1-flat-150deg/                approved v1 sheet, flat lockups, mockups, README (150° flat primary)
  archive/provisional-oblique-u3/        abandoned A-oblique-upright provisional state + STATUS.md
  mark/oblique/                          sources.json (final paths + bbox), final-bbox.json, provisional R1 copies
  mark/active/                           normalised 64-unit mark layers used by the build
  mark/final/, mark/placeholder/         v1 flat provenance copies / old layout-only placeholder (unused)
  src/                                   build_brand.py, prepare_oblique_mark.py, render_mockups.py, build_compare.py,
                                         build_sheet.py, export_icons.py, wordmark_core.py, placeholder_mark.py (archived)
  analysis/                              candidate sheets (v1 typography/tittle studies) + analysis/src (old study scripts)
```

## Integration notes

- Recommended files for `website/public`: **`lockup/lockup-horizontal-light.svg`** and **`lockup/lockup-horizontal-dark.svg`** (copy/rename to `dengui-lockup-light.svg` / `dengui-lockup-dark.svg`). Stacked pair: `lockup/lockup-stacked-{light,dark}.svg`. They stay in this folder because task-6's write scope is `branding/wordmark/`.
- Header: image height 38 px desktop, 33 px under 800 px, footer 30 px; width auto (aspect 3.656). The S1 mark is embedded as real paths; `<img>` is simplest and avoids gradient-id collisions.
- README: `<picture>` at `width="240"`; light uses the day S1 mark, dark uses the night S1 mark.
- Night: never use the day mark on the night wash; never wrap S1 in a tile for the header. Green-field micro uses the flat tile only.
- Mark provenance: `mark/oblique/sources.json` records the final paths and bbox; `mark/oblique/final-bbox.json` keeps the owner's numbers; lockups contain embedded copies, so runtime does not depend on the exploration folder. If the mark owner updates the SVGs, rerun the pipeline below.
- Rebuild:

```sh
python3 -m pip install --target /tmp/ftlib fonttools   # build-time only
python3 branding/wordmark/src/prepare_oblique_mark.py   # reads perspective-v2/final (or DG_MARK_DAY/NIGHT), writes bbox meta
PYTHONPATH=/tmp/ftlib python3 branding/wordmark/src/build_brand.py
python3 branding/wordmark/src/render_mockups.py         # Chrome
python3 branding/wordmark/src/build_compare.py          # Chrome + Pillow
python3 branding/wordmark/src/build_sheet.py            # Chrome + Pillow
python3 branding/wordmark/src/export_icons.py           # only if the micro tile changes (Chrome + Pillow)
```

- Fonts used at build time: Iowan Old Style Bold (wordmark skeleton; macOS). Screenshots need Chrome; PNG rasterisation needs Pillow. No runtime dependencies exist in the SVGs.
- If the mark changes size: drop the new day/night SVGs into `branding/explorations/perspective-v2/final/` (names `mark-day.svg` / `mark-night.svg`) or set `DG_MARK_DAY` / `DG_MARK_NIGHT`; `bbox.json` is read when present. Ratio/gap can be tuned with `DG_HCAP`, `DG_GAP`, `DG_SCAP` env vars (defaults 1.25 / 14 / 1.60).

## Caveats

1. **Mark ownership:** S1 day/night + micro files are mark-designer/lead-owned in `branding/explorations/perspective-v2/final/`. This folder never edits them; embeds/copies only. The viewBox is 0 0 64 64; lockup embedding uses the bbox from `bbox.json`.
2. **Mechanism history:** v1 primary was a flat 150° D; the U3 / A-oblique-upright experiment is abandoned. Both are archived; no primary lockup, sheet or mock uses them.
3. **Casing:** lowercase “dengui” recommended; “DengUI” remains complete but secondary. A global change to `DengUI` would require updating header, README, footer and page title copy.
4. **Header mockup fidelity:** mockups reproduce the site's 72 px header, 38 px logo slot, day/night heroes, Chinese hero copy and style tokens in a static HTML approximation; they are design proofs, not builds of the real site. Some semantic `--du-*` values are approximated; ink was aligned to `#14263B`.
5. **Iowan Old Style** is a macOS system face and is not redistributed. The outlined wordmark is the portable artifact; the fallback stack is only graceful degradation.
6. **Micro tile:** `icons/favicon.svg` is byte-identical to the mark owner's `mark-micro-tile.svg`; PNG exports predate v2 and are unchanged (flat D tile). The S1 mark is intentionally not used at 16 px.
7. **Sheet size:** brand-sheet.png is large (2160 × 14325) because it covers the mark, wordmark, eight lockups, colour, type, usage rules and mockups; every section is also available as a separate SVG/PNG in this folder.
8. **Page tabs / ribbons:** none. Final S1 has layered D arcs only; the lockups add no bookmark, crescent or second icon.
