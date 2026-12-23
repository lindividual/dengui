# DengUI · D Book Lamp — vertical-spine mechanism (selected pose S1)

**This is the current primary 3D source for the D book-lamp mark** (supersedes the
radial-fan 150° model at branding/lamp/ root and the flat-lay / upright pose studies one
folder up). The user's correction: the lamp must **fold like a book around a vertical
spine** — not a hand-fan pivoting at one point. This model implements the confirmed
"Option B": D-shaped rigid covers hinged on the vertical spine open like a book, and
D-shaped paper leaves fan around the same spine; the D outline is formed jointly by the
spine bar, the opened covers and the fanned leaves.

> **Selected pose: S1** — ink-lacquer D covers · 7 D-card leaves · front cover open
> **25°**, leaves fan to **45°**, back cover 8° · lamp standing, leaning **12°** back ·
> camera **elevation 38°, yaw 26° from the right**, 85 mm · warm tabletop.
> Mechanism study sheet (S1–S4, S1 marked SELECTED): [mechanism-study-sheet.png](mechanism-study-sheet.png)

| Final assets | Path |
| --- | --- |
| Transparent 2048 (ink, lamp only) | [renders/mechanism-transparent-2048.png](renders/mechanism-transparent-2048.png) |
| Light 2048 | [renders/mechanism-light-2048.png](renders/mechanism-light-2048.png) |
| Dark 2048 | [renders/mechanism-dark-2048.png](renders/mechanism-dark-2048.png) |
| Tabletop hero 2048 (ink, real table + shadows) | [renders/mechanism-tabletop-2048.png](renders/mechanism-tabletop-2048.png) |
| Walnut alternate | [transparent](renders/mechanism-walnut-transparent-2048.png) · [light](renders/mechanism-walnut-light-2048.png) · [dark](renders/mechanism-walnut-dark-2048.png) · [tabletop](renders/mechanism-walnut-tabletop-2048.png) |
| Primary icon (cream tile, ink cover) | [icon-cream-tile-ink-1024.png](renders/icon-cream-tile-ink-1024.png) (38 / 512 / 2048 alongside) |
| Night icon (ink tile, walnut cover) | [icon-ink-tile-walnut-1024.png](renders/icon-ink-tile-walnut-1024.png) (38 / 512 / 2048 alongside) |
| Bare square marks | [icon-mark-ink-transparent-1024.png](renders/icon-mark-ink-transparent-1024.png) · [walnut](renders/icon-mark-walnut-transparent-1024.png) |
| Source | [lamp-mechanism.blend](lamp-mechanism.blend) · [lamp-mechanism.glb](lamp-mechanism.glb) · [walnut .blend](lamp-mechanism-walnut.blend) · [walnut .glb](lamp-mechanism-walnut.glb) |

## 1 · Mechanism

The old model was a radial hand-fan inside a D backboard. The user rejected that ("灯应该是这样展开，你的模型不对") and confirmed the mechanism with two sketches and a real-product
fan reference:

* a **rigid D-shaped back cover** and **front cover**, hinged on the **vertical straight
  spine** at the left; the front cover swings open toward the viewer like a book cover
  (dihedral 25° in S1; 40° in S2/S4);
* **D-shaped paper leaves** (D cards) hinged along the same vertical spine, fanning out
  toward the viewer from 2.5° to 45° in S1 (7 leaves; 60° in S2); the back cover sits 8°
  away from the viewer so it never fights the fan;
* the **D silhouette** is the union of the thick ink spine bar (the D stem), the two ink
  D cover boards and the 7 cream D leaves. In S1 the cover opens 25° while the leaves fan
  past it to 45°, so the pages show in front of the cover while the ink cover arcs and
  spine keep the letter D first;
* a warm **gutter glow**: hidden LED rod at the hinge, a warm point light inside the fan
  and the paper emission gradient, so the pages read as backlit layered paper.

The **book-like rounded-rectangle pages** alternative (real-reference look, 10 pages) was
also built and studied (S3/S4): it reads more like a real folding book but hides the ink
D face and weakens the D at 38 px, so it was not selected. S2 (D leaves, cover 40°, pages
60°) was the runner-up. All four plates are in work/mech_S*.png.

## 2 · Geometry (Blender local units; 1 BU = 11 cm)

The hinge is the vertical line at local x = 0.02 (old world units); at angle 0 a sheet lies
in the XZ plane. Positive angle swings the free edge toward the viewer (−Y).

**Rigid spine bar (D stem)** — reused from lamp_builder: main board x ∈ [−0.25, −0.055],
z ±1.062, y ∈ [−0.195, 0.172], rounded r 0.05; hinge board x ∈ [−0.043, 0.02]; dark hinge
groove; two brass hinge pins at z = ±0.86 and the brass centre boss/washer at the hinge
(x = 0.032). Ink-lacquer finish in the primary build; walnut in the alternate.

**D covers** — D board, local x ∈ [0, 1.11]: stem strip 0.11 + half-disc bowl radius
**1.00** centred at (0.11, 0), z ±1.00, thickness **0.06**, bevel 0.012, 128-segment arc;
hinged at x = 0.02:
* back cover rotated **−8°** (away from the viewer);
* front cover rotated **+25°** (toward the viewer; +40° in S2/S4).
Both are solid boards — no window.

**D-card leaves (S1)** — 7 D-shaped paper sheets: local x ∈ [0.015, 1.065] (stem 0.10,
bowl radius **0.965** centred at (0.10, 0)), z ±0.965, thickness **0.0045** (~0.5 mm),
left/hinge corners rounded r 0.028, outer arc deckled ±0.006 with per-leaf length jitter
±0.7%. Leaf angles: **2.5°, 9.6°, 16.7°, 23.8°, 30.9°, 38.0°, 45.0°** (7 leaves, evenly
spaced from near the back cover to the page fan limit 45°). Paper stocks (ivory / butter /
honey) alternate leaf to leaf.
* UVs are remapped into the warm/emissive band of paper_cream.png / paper_glow.png
  (U = 0.30 × radial fraction, V = 0.06–0.94 of height), so the visible fan reads as
  warm backlit paper with amber emission rather than a flat cream card.

**Real-object scale** (1 BU = 11 cm): D mark ≈ 15.1 × 23.4 cm, cover board 6.6 mm thick,
paper 0.5 mm, spine bar 4.0 cm deep; 7 leaves; front cover 25° open, page fan 45°.

## 3 · Camera, pose, light

* Lamp stands on a warm tabletop and **leans 12° back** around its bottom-back edge
  (spine bottom at z = 0 after posing).
* **Camera:** perspective **85 mm**, **elevation 38°** above the table, **yaw 26° to the
  right**; auto-fitted and centred to fill **84%** of a 1:1 frame (fit-square).
* **Tabletop:** procedural warm cream (radial mottling), roughness 0.80; receives real
  soft shadows in the tabletop hero and study.
* **Lights:** key 210 W, size 4.0 at (−2.7, −3.2, 3.7); fill 46 W, size 3.6 at
  (3.1, −2.2, 2.7); warm rim 95 W, size 2.6 at (1.0, 2.6, 2.5); interior gutter point
  8 W at the hinge inside the fan; world warm 0.34.
* **Render:** Cycles (Metal GPU, Apple M6 12 cores), 2048 × 2048, 96 samples, adaptive
  0.02, OIDN denoise, Standard view transform (AgX made the amber pink-white), gamma 1.0.
  Study plates 900 × 900, 36 samples.

## 4 · Finals and compositing

* Final **transparent** plates are lamp-only RGBA renders at 2048² through the S1 camera
  (no table), rendered with ink covers (primary) and walnut covers (alternate).
* **Light / dark finals** are Pillow/numpy composites of those plates using the same
  recipe as the v1 brand renders: light = radial cream (252,246,236 → 231,217,198) + two
  soft shadows from alpha + faint hero bloom; dark = radial ink (27,30,37 → 5,7,11) +
  warm halo + bloom from bright pixels. Tabletop finals are opaque Cycles renders with
  the real warm table and shadows.
* **Icon tiles:** cream tile (22.5% radius, warm pool, soft shadow) with the ink S1 mark;
  ink tile (deep ink, amber pool, bloom) with the walnut S1 mark. Marks are tight
  fit-square crops of the 2048 transparent plates (5% margin → 90% height) and the tiles
  are saved at 2048 / 1024 / 512 / 38 px. The 38 px tiles are the ones checked in the
  study sheet.
* Raw plates and the S2–S4 study renders are in work/ (mech_S1..S4.png, final_s1_*.png).
* Source files: **18 lamp mesh objects** (3 spine parts, 2 D covers, 7 D-card leaves,
  5 brass parts, 1 hidden LED emitter), **13.2k triangles**. Ink GLB 1.2 MB / walnut GLB
  1.5 MB; textures embedded (paper_cream + paper_glow; the walnut GLB also embeds
  wood_walnut). The ink GLB contains no wood texture.

## 5 · 38 px

At 38 px the 7 leaves collapse into alternating cream / ink D arcs; the ink spine bar, the
cover arcs and the incandescent gutter remain. The cream-tile icon reads as a D first and
a fanned book second; the ink-tile + walnut mark is the dark-mode counterpart. For the
vector mark, keep: straight ink spine, top/bottom rounded cover arc (or two ink D arcs),
3–5 cream D wedges, amber gutter core; drop: individual leaf count, wood grain, brass pin
detail. The final 2D logo is owned by the mark-designer; this model is the 3D source.

## 6 · Rebuild

~~~bash
cd branding/lamp
BLENDER=/Applications/Blender.app/Contents/MacOS/Blender
PY=/Users/haolin/.dsh/dsh-runtimes/dsh-primary-runtime/dependencies/python/bin/python3

"$PY" scripts/make_textures.py
"$BLENDER" -b --factory-startup --python scripts/render_mechanism_study.py   # S1-S4 study
"$BLENDER" -b --factory-startup --python scripts/render_mechanism_final.py   # 4 x 2048 plates
"$PY" scripts/compose_mechanism_study.py                                   # study sheet
"$PY" scripts/compose_mechanism_final.py                                   # finals + icons
"$BLENDER" -b --factory-startup --python scripts/export_mechanism_assets.py # .blend/.glb
~~~

Quick single preview:
"$BLENDER" -b --factory-startup --python scripts/book_builder.py -- --cover 25 --pages 45 --leaves 7 --res 900 --out oblique/mechanism/work/test.png"
(add --back, --lean, --el, --az; leaf style rect is selected with --style in the study script;
see scripts/book_builder.py for the build_mechanism(leaf_style="rect") parameter).

## 7 · Notes / limits

* S1 chosen; S2–S4, flat-lay A–H and upright U1–U6 remain reference. The old radial-fan
  150° model and all v1/v2 assets in branding/lamp are untouched and archived. Note: the
  root README at branding/lamp/README.md still documents that archived v1 radial-fan
  model; this mechanism README is the current design of record.
* S1 uses **D-card leaves** (D-shaped pages) — motivated by the user's "D 轮廓由打开的
  封面和扇开的书页共同构成". The book-page variant (S3) is kept in work/ for reference.
* The fan (45°) is intentionally wider than the cover opening (25°) so pages visibly fan
  past the cover; "open a little" is represented by the 25° cover / 45° fan, not 180°.
* Transparent plates are lamp-only; light/dark backgrounds, shadows, halo and bloom are
  2D composites. Tabletop hero is a real Cycles table render.
* GLB: lamp geometry only (spine, 2 covers, 7 leaves, brass hardware, LED emitter), textures
  embedded, 1 unit = 11 cm. Coat/bump/roughness variation is Cycles-only.
* Textures were generated for this project; sheet typefaces are macOS system fonts and are
  not bundled.
* Built 2026-12-23 with Blender 5.2.2 LTS (headless, Cycles Metal).
