# DengUI — wordmark, lockups & brand foundations

Owner: brand-designer (task-3) · Scope: `branding/wordmark/` only · No existing repo files, docs/assets or website files were modified.

The mark is the final lead-owned D-shaped folding book lamp: a full ink D cover (15° shoulders) opened into a 150° fan of six warm paper pages, amber gutter glow, deep ink `#14263B`, with a cream-D night variant. This folder supplies the typography that sits beside it: the **dengui** wordmark, the **DengUI** alternate, lockups that embed the final day/night marks, colour tokens, icons, brand sheet and real-site mockups.

**Open the deliverables**

| What | File |
| --- | --- |
| Visual brand sheet (one long read) | [brand-sheet.png](brand-sheet.png) · [brand-sheet.html](brand-sheet.html) |
| Header comparison, both casings, light + night | [mockup/header-compare.png](mockup/header-compare.png) |
| Full header mockups | [mockup/header-light-lower.png](mockup/header-light-lower.png) · [header-dark-lower.png](mockup/header-dark-lower.png) · [header-light-mixed.png](mockup/header-light-mixed.png) · [header-dark-mixed.png](mockup/header-dark-mixed.png) |
| README lockup at 240 px | [mockup/readme-lockup.png](mockup/readme-lockup.png) |
| Palette tokens | [tokens/dengui.tokens.json](tokens/dengui.tokens.json) · [tokens/dengui.tokens.css](tokens/dengui.tokens.css) |
| Measurements | [metrics.json](metrics.json) |

## Recommendation

**Use lowercase `dengui` as the primary wordmark**, with the amber diamond tittle as its only colour accent. It is the wordmark on every current surface (header label, README, footer, `index.html` title) and, once the heavy sans is replaced by the serif, it reads as the brand rather than as a product name in a font. The tittle is the single warm spark that ties it to the lamp; the mark does the rest.

**`DengUI` is the alternate for comparison only.** It is a single family (Iowan Bold “Deng” + Iowan Bold caps “UI” at 84 % cap height, UI in vermilion `#C8421C`) so it no longer reads as two typefaces fighting. It is useful if the product must be written `DengUI`, but it needs a global copy change, loses the amber tittle (no lowercase i), and adds a second accent. Both are rendered in the real header and README; the lead makes the final call.

## The story

灯 (`dēng`) is a lamp. The mark is a book opened into a lamp, and its pages form the letter D. The wordmark answers in kind: an old-style serif with bookish curves, set tight and calm, and a single diamond tittle lit amber like a wick. The interface keeps the site's existing sans and warm landscape palette. *书页展开成一盏灯，灯亮成一个 D。*

## Typography

- **Skeleton:** Iowan Old Style Bold (macOS system face), used as a drawing skeleton only. All final wordmarks and lockups are **outlined paths** — no `<text>`, no font files, no web-font licence, no kerning drift. The diamond tittle is Iowan's own tittle contour, recoloured; no new dot was drawn.
- **Lowercase track (1/1000 em):** `d −8 · e −16 · n −12 · g −6 · u −17 · i −2`.
- **Lowercase metrics (em = 1000):** ascender 757 · x-height 500 · descender 255 · ink width 3130.4 · ink height 1011.8 (3.13 em × 1.012 em). ViewBox padding 26 units.
- **Alternate `DengUI`:** “Deng” at em 1000; caps “UI” at 84 % (Iowan Bold), `g→U` gap 58 units, `U→I` 34 units; ink width 3458.2 (3.458 em), height 955.1. UI in vermilion on light, peach on night, ink in solid.
- **Colours:** ink `#14263B` (matched to the mark) on light; cream `#F6EAD5` on night (matched to the night mark). Tittle `#B8741A` on light, `#F5C878` on night. Solid / one-colour wordmarks set the tittle in ink.
- **No crescent, no ribbon, no second typeface** anywhere in the final wordmark or lockups.

## Lockups

Final lockups are self-contained SVGs (mark defs + mark paths + wordmark paths; no nested placeholder, no external images). The day mark is embedded in `*-light` files, the night mark in `*-dark` files. Naming: no suffix = primary lowercase; `-alt` = `DengUI` alternate.

| File | Contents | ViewBox (units) | Aspect |
| --- | --- | --- | --- |
| [lockup/lockup-horizontal-light.svg](lockup/lockup-horizontal-light.svg) | primary · day mark | 279.16 × 76.43 | 3.653 |
| [lockup/lockup-horizontal-dark.svg](lockup/lockup-horizontal-dark.svg) | primary · night mark | 279.16 × 76.43 | 3.653 |
| [lockup/lockup-stacked-light.svg](lockup/lockup-stacked-light.svg) | primary · day mark | 276.80 × 224.87 | 1.231 |
| [lockup/lockup-stacked-dark.svg](lockup/lockup-stacked-dark.svg) | primary · night mark | 276.80 × 224.87 | 1.231 |
| [lockup/lockup-horizontal-alt-light.svg](lockup/lockup-horizontal-alt-light.svg) | alternate · day mark | 320.30 × 77.84 | 4.115 |
| [lockup/lockup-horizontal-alt-dark.svg](lockup/lockup-horizontal-alt-dark.svg) | alternate · night mark | 320.30 × 77.84 | 4.115 |
| [lockup/lockup-stacked-alt-light.svg](lockup/lockup-stacked-alt-light.svg) | alternate · day mark | 329.03 × 226.66 | 1.452 |
| [lockup/lockup-stacked-alt-dark.svg](lockup/lockup-stacked-alt-dark.svg) | alternate · night mark | 329.03 × 226.66 | 1.452 |

**Geometry rules**

- Mark slot: the mark's visible D bbox (266 × 392 units) is fitted to **64 units high**; visible width 43.43 units. The night mark uses the same bbox.
- Horizontal: **mark height = 1.25 × wordmark cap (ascender) height** → wordmark em = 67.64 units (lower) / 73.12 units (alternate). Mark edge → first letter = **16 units = 0.25 × mark height**; wordmark ink is optically centred on the mark box (Y).
- Stacked: mark height 104 units and **1.60 × cap** (em 85.87 lower / 92.83 alternate), 26 units between mark and ink; mark centred above the wordmark.
- Clear space: **0.5 × mark height** on all sides; 0.25 × is the absolute floor. Never crowd the tittle.
- Minimum sizes: horizontal **120 px wide** (≈ 32 px tall), stacked **96 px wide**, wordmark alone **88 px wide** (use the solid version under 120 px), bare mark **20 px**. Print: horizontal ≥ 30 mm wide.
- Header / footer / README targets: **header lockup 38 px tall** (≈ 139 px wide; mark ≈ 32 px; wordmark em ≈ 34 px); mobile 33 px (≈ 120 px wide); footer 30 px (≈ 110 px wide); README **240 px wide** (≈ 66 px tall; em ≈ 58 px). Old header logo was 38 px tall + 28.5 px text; the new lockup keeps the 38 px image height and lets the serif breathe at 34 px em, matching the lead's header test.
- The mark's visible height is what the ratios use. Do not add padding to the lockup SVG; the 4-unit viewBox pad is only antialiasing.

## Colour

Tokens are in [tokens/dengui.tokens.css](tokens/dengui.tokens.css) (`--dg-*` prefix) and [tokens/dengui.tokens.json](tokens/dengui.tokens.json). Selected contrast values (computed sRGB):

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

The final mark's own palette (ink `#14263B`, cream `#F6EAD5`, amber `#FFB23E`/`#F5C878`, walnut `#7C441F`, warm paper stops) is preserved inside the lockups; the wordmark adds honey `#B8741A` and vermilion `#C8421C` in the roles above.

## Reproducibility: outlined SVG vs font stack

**Option A — outlined SVG lockup (recommended).** One image per theme; pixel-exact on Web, iOS, Android and macOS; no font licence; crisp at 38 px and 240 px; the mark, spacing and tittle are guaranteed.

```html
<!-- website/public header: one image replaces icon + text; rename files on copy if you like -->
<a id="logo" href="#home" aria-label="dengui 首页">
  <img src="dengui-lockup-light.svg" alt="dengui" height="38">
</a>
<!-- night theme: swap to dengui-lockup-dark.svg (the night mark + cream wordmark) -->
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
- Logos are exempt from WCAG text contrast, but both wordmark inks exceed 14:1 on their intended grounds and the tittle clears the 3:1 non-text contrast floor on light and > 12:1 on night. Don't lower opacity or add glows behind text.
- Colour is never the only signal: “UI” is also distinguished by case; the tittle is a shape, not just a colour.
- Dark mode: swap the `-dark` asset. Do not invert, filter, or recolour the light mark; do not use the badge tile in the header.
- No animation, flashing or motion in any asset; SVGs are static and scale without raster blur.
- At 16 px the favicon collapses the six pages and glow into a warm sliver; the D silhouette remains. If the 16 px favicon reads too busy in the browser tab, ask the mark owner for a simplified 16 px cut rather than redrawing it in this folder.

## File map

```
branding/wordmark/
  README.md
  brand-sheet.html / brand-sheet.png     full visual brand sheet (2160 × 14141)
  metrics.json                           computed bounds, ratios, tokens
  wordmark/                              outlined wordmarks (transparent): wordmark-{lower,mixed}-{light,dark,solid}.svg
  lockup/                                self-contained lockups: lockup-{horizontal,stacked}[-alt]-{light,dark}.svg
  icons/                                 lead icon copies + PNG exports: favicon.svg, favicon-{16,32,48,256}.png,
                                         app-icon.svg / app-icon-square.svg / app-icon-rounded.svg,
                                         app-icon-{1024,512}.png, app-icon-rounded-{1024,512,256,128}.png,
                                         apple-touch-icon-180.png, avatar-1024.png, badge.svg
  tokens/                                dengui.tokens.css, dengui.tokens.json
  mockup/                                header-{light,dark}-{lower,mixed}.png (2880 × 1800),
                                         header-compare.png, readme-lockup.png (2880 × 1800), _*.html sources
  mark/final/                            provenance copies of the lead's day/night marks (not edited)
  mark/active/                           normalised 64-unit layers used by the build
  mark/placeholder/                      archived layout-only placeholder (NOT used by any final asset)
  src/                                   build_brand.py, render_mockups.py, build_sheet.py, export_icons.py,
                                         wordmark_core.py, placeholder_mark.py (archived)
  analysis/                              candidate sheets: typography studies (candidates-01/02, glyph-study-01),
                                         lower-case tittle studies (refine, refine2), finalists, casing gallery
```

## Integration notes

- The two files to wire into `website/public` are **`lockup/lockup-horizontal-light.svg`** and **`lockup/lockup-horizontal-dark.svg`** (recommended). The stacked pair is **`lockup/lockup-stacked-{light,dark}.svg`**. I left them in this folder because task-3's write scope is `branding/wordmark/`; copy them into `website/public` (e.g. as `dengui-lockup-light.svg` / `dengui-lockup-dark.svg`) when integrating.
- Header: set the image height to 38 px on desktop, 33 px under the 800 px breakpoint, footer 30 px. Width is automatic (aspect 3.653). The mark slot is embedded as real paths; there is no external image reference. Inline <use> is not needed; `<img>` is simplest and avoids gradient-id collisions.
- README: use the `<picture>` snippet above at `width="240"`. The old 240 px image was the icon alone; the new 240 px lockup includes the mark, the wordmark and the tittle and reads at the same scale the lead tested.
- Night mark: the `-dark` files embed the lead's dedicated night mark (cream D, ink page grooves, amber hinge). Do not use the day mark on the night wash and do not wrap either header mark in a badge.
- Icons: the SVG files in `icons/` are byte copies of the lead's `branding/mark/dengui-icon.svg` (rounded favicon / badge) and `dengui-icon-square.svg` (full-bleed square). PNGs were rasterised at high resolution and downscaled with Lanczos; the transparent corners of the rounded icon are preserved in `favicon-*` and `app-icon-rounded-*`.
- If the mark changes: drop the new day/night SVGs into `branding/mark/` (same filenames or edit `MARK_INPUT` in `src/build_brand.py`), then run:

```sh
python3 -m pip install --target /tmp/ftlib fonttools   # build-time only
PYTHONPATH=/tmp/ftlib python3 branding/wordmark/src/build_brand.py
python3 branding/wordmark/src/export_icons.py        # needs Pillow + Chrome
python3 branding/wordmark/src/render_mockups.py     # needs Chrome
python3 branding/wordmark/src/build_sheet.py         # needs Chrome + Pillow
```

- Build dependencies were installed under `/tmp/ftlib` (fontTools) and are not part of the deliverable; no runtime dependency exists. Build requires macOS fonts (Iowan Old Style Bold, Avenir Next was only used in early studies) and Chrome for screenshots.

## Caveats

1. **Final mark provenance:** the day/night marks and icons are lead-owned in `branding/mark/`; copies here are provenance only. This folder never edits them.
2. **Casing:** lowercase is recommended; `DengUI` remains complete but is secondary. A global change to `DengUI` would require updating header, README, footer and page title copy.
3. **Header mockup fidelity:** the mockups reproduce the site's 72 px header, 38 px logo slot, landscape heroes (`day.png` / `night.png`), Chinese hero copy and style tokens in a static HTML approximation; they are design proofs, not builds of the real site. Palette text/nav values were taken from `style.css`; some semantic `--du-*` values are approximated with ink `#14263B`.
4. **Iowan Old Style** is a macOS system face and is not redistributed. The outlined wordmark is therefore the portable artifact; the fallback stack is only a graceful degradation.
5. **Tittle under 120 px:** the amber diamond is a graphic accent. Below the minimum sizes use the solid wordmark (ink tittle) or the icon alone.
6. **16 px favicon:** derived from the current icon; check it in a real tab and ask the mark owner for a simplified cut if the fan reads as noise.
7. **Placeholder history:** early candidate sheets in `analysis/` show the temporary placeholder D and exploratory tittles; no final wordmark, lockup or icon uses the placeholder. `mark/placeholder/` is archived.
