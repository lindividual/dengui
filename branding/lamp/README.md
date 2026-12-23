# DengUI · Letter-D Folding Book Lamp — 3D mark source

A real 3D model of a folding book lamp whose silhouette is the letter **D**, opened at
**150°** so it reads as both a **D** and an **opened, glowing book lamp**. Built and rendered
with **Blender 5.2.2 LTS** (Cycles, Metal GPU) on macOS. Everything in this folder was
generated for this project; no stock models or photos were used (the reference photo
supplied with the brief was used for material/detail direction only).

> **Chosen angle: 150° fan sweep.** A rigid walnut/ink **D-shaped cover** provides the
> letter (straight spine + bowl rim + 15° shoulders); **11 broad paper leaves** fan from
> the gutter and fill 92% of the bowl. See the angle study:
> [renders/angle-study-sheet.png](renders/angle-study-sheet.png)

| Primary assets | Path |
| --- | --- |
| Transparent 2048 mark (walnut) | [renders/logo-walnut-transparent-2048.png](renders/logo-walnut-transparent-2048.png) |
| Light / dark 2048 (walnut) | [renders/logo-walnut-light-2048.png](renders/logo-walnut-light-2048.png) · [renders/logo-walnut-dark-2048.png](renders/logo-walnut-dark-2048.png) |
| Transparent 2048 mark (ink lacquer — matches the vector mark) | [renders/logo-ink-transparent-2048.png](renders/logo-ink-transparent-2048.png) |
| Light / dark 2048 (ink lacquer) | [renders/logo-ink-light-2048.png](renders/logo-ink-light-2048.png) · [renders/logo-ink-dark-2048.png](renders/logo-ink-dark-2048.png) |
| 3/4 heroes (walnut) | [renders/hero-walnut-light-2048.png](renders/hero-walnut-light-2048.png) · [renders/hero-walnut-dark-2048.png](renders/hero-walnut-dark-2048.png) · [transparent](renders/hero-walnut-transparent-2048.png) |
| 3/4 heroes (ink lacquer) | [renders/hero-ink-light-2048.png](renders/hero-ink-light-2048.png) · [renders/hero-ink-dark-2048.png](renders/hero-ink-dark-2048.png) · [transparent](renders/hero-ink-transparent-2048.png) |
| Icon tiles (rounded square, 3D) | [icon-cream-tile-ink-1024.png](renders/icon-cream-tile-ink-1024.png) · [icon-ink-tile-walnut-1024.png](renders/icon-ink-tile-walnut-1024.png) (2048 versions alongside) |
| 38 px check sheet | [renders/small-size-check.png](renders/small-size-check.png) |
| Angle study sheet | [renders/angle-study-sheet.png](renders/angle-study-sheet.png) |
| Source | [lamp.blend](lamp.blend) · [lamp.glb](lamp.glb) · [lamp-ink.blend](lamp-ink.blend) · [lamp-ink.glb](lamp-ink.glb) |

Day/night 2D vector marks are owned by the mark-designer: branding/mark/dengui-mark.svg
and branding/mark/dengui-mark-night.svg. This model is the 3D source and reference for
those; no existing repo file was touched.

---

## 1 · The idea

"打开一点" means the book should look *partly open*, not a full 180° half-disc fan. A free
fan cannot be both a closed book and a complete letter D at small sweeping angles, so the
D is made **structural**:

* the **spine** is a thick, two-board hinged walnut cover — the straight stem of the D;
* a rigid **D-shaped cover** (bowl) sits behind the pages — its half-disc arc gives the
  bowl and its 15° top/bottom shoulders at 150° keep the D unambiguous;
* **11 individual paper leaves**, each a thin, slightly cupped, deckle-edged sheet with a
  flat outer end and rounded corners, hinge on a brass pivot at the gutter and fan from
  −75° to +75° (150°). They supply the "fan of pages" and the luminous bowl;
* an amber **gutter glow** (emission gradient in the paper + a hidden LED rod + point
  light) spills across the inner leaves and onto the inside of the spine.

At 150° the fan fills 92% of the bowl while leaving 15° shoulders on each side — the
same 15° margins used by the vector mark. The result is one object that is legible as a
**D**, as a **book cover**, and as an **opened lamp**.

Two cover finishes are provided:

| Finish | Use |
| --- | --- |
| **Walnut** (Wood_Walnut, image texture, satin varnish) | 3D hero and warm/literary presentation; default for lamp.blend / lamp.glb |
| **Ink lacquer** (Ink_Lacquer, blue-black, glossy coat) | Matches the vector mark; primary 3D mark for light backgrounds; lamp-ink.blend / lamp-ink.glb |

## 2 · Angle study and why 150°

Six fan sweeps were rendered with the ink-lacquer cover, each framed as a 1:1 icon crop
(90% height) with 38 px light/dark checks — see
[renders/angle-study-sheet.png](renders/angle-study-sheet.png). "Paper fill" is the
fraction of the bowl (half-disc of radius 1.03 about the pivot) covered by paper in the
ink study plate; "shoulder" is the nominal cover margin 90° − sweep/2 before the leaf
corners extend into it.

| Sweep | Shoulder | Paper fill of bowl | Verdict |
| --- | --- | --- | --- |
| 110° | 35° | 75% | D is crisp, but the fan is a narrow wedge; reads as "fan in a D frame", not an opened lamp |
| 125° | 32.5° | 82% | Cover shoulders dominate; the book still feels closed |
| 140° | 25° | 88% | Runner-up: balanced, but the fan is visibly tighter than the vector mark |
| **150°** | **15°** | **92%** | **Chosen** — fan fills the bowl; shoulders stay broad enough to read as a rigid D cover; matches the vector's 15° margins |
| 155° | 12.5° | 93% | Nearly identical; shoulders begin to pinch; no extra clarity |
| 170° | 5° | 94% | Fan floods the bowl; shoulders almost gone → circular fan, D loses its cover |

**Recommendation: 150°.** It is the smallest sweep at which the fan reads as an opened
book lamp and the cover shoulders still read as a D, and it is the sweep the vector mark
uses. The 3D model is slightly richer than the vector: 11 leaves in 3D vs. 6 broad pages
in 2D (the 2D simplification is the right call for 38 px).

The contact sheet also shows a 38 px check per angle (cream icon tile at actual size on
light and dark, plus a 4× nearest zoom). At 38 px the individual pages merge into a warm
radial glow, while the spine, shoulders and amber gutter remain readable at every angle
from 125° up; 150° keeps all three.

## 3 · Geometry (Blender units; 1 BU = 11 cm)

Front view = XZ plane, camera on **−Y**, light comes from the front; the scene uses
unit_settings.scale_length = 0.11, so the lamp is ~23.4 cm tall.

**Stem / spine** (the D stem, walnut or ink)
* Main board: x ∈ [−0.25, −0.055], z ∈ [−1.062, 1.062], y ∈ [−0.195, 0.172], rounded
  profile r = 0.05, bevel 0.014; hinge board x ∈ [−0.043, 0.02], z ±1.05, y ∈
  [−0.183, 0.160], rounded r = 0.028; dark groove filler between them → the visible dark
  "hinge" seam, echoing the two-strip wooden cover in the reference photo.
* Two small brass hinge pins at z = ±0.86; brass pivot pin/washer at (0.032, 0) on the
  front face — precision hardware.
* In front view the spine reads as a single vertical stem ~0.27 BU wide (2.97 cm, ~13% of
  the mark height), which matches a bold D stem.

**Rigid D cover** (Cover_D_*, 150° state)
* Half-disc bowl centred at (0.032, 0) with radius **1.06**, straight left edge at
  x = −0.10 hidden behind the spine; thickness 0.04 in Y (front face y = 0.126), bevel
  0.011, 128-segment arc. It is the back cover of the book and sits 0.05–0.08 BU behind
  the page stack, so the fan casts shadows on it.
* An optional cream endpaper (use_endpaper = True, off by default) glues a D-shaped
  sheet to the cover for a fully paper-filled bowl; the shipped 150° look leaves the
  cover visible in the shoulders at the vector mark's request.
* In the vector the D outline is: spine x ∈ [−0.25, 0.02] plus the bowl arc of radius 1.06
  about (0.032, 0); cover shoulders 15°; bbox ≈ 1.34 × 2.12 BU, aspect ≈ 0.63.

**Paper fan** (Lamp_Fan_Pages, all separate meshes)
* 11 leaves, sweep 150°: angles −75°, −60°, −45°, −29.7°, −15°, 0°, +15.1°, +29.8°, +45°,
  +60.1°, +75° (interior leaves get ±0.3° deterministic jitter for a hand-fanned feel;
  the two end leaves sit at exactly ±75°).
* Leaf: radius 1.0 from the pivot (0.032, 0), radial start 0.016; half-width 0.090 at the
  root → 0.170 at the outer end; outer end is flat with corner radius 0.05 (no petal
  tips); root end gathers to the pivot; long edges and the outer end carry a small
  deterministic deckle (sine waviness, length jitter ±0.45%); thickness 0.0042
  (~0.46 mm); cross-width cup 0.002; per-leaf roll ±0.015 rad; tip curl 0.003 toward the
  viewer; depth step 0.0075 per leaf and ±0.03 tip spread so the fan opens in depth.
* UVs: U = radial 0→1, V = across the leaf. The paper texture's warm/emissive gradient
  therefore radiates from the gutter on every leaf.
* Three subtly different paper stocks alternate leaf to leaf (ivory / butter / honey:
  base tint and emission strength differ by ±12%) so overlapping sheets separate in
  front view without relying on heavy relief shading.

**Gutter / light**
* Hidden emissive LED rod (radius 0.011, z ∈ [−0.36, 0.36]) inside the roots, camera-ray
  hidden; warm point light at (0.112, −0.15, 0) (10–21 W depending on pass); paper
  emission strength 0.85 × per-pass factor (light 0.78, dark 1.25) driven by
  textures/paper_glow.png (amber, strongest at the gutter, fading by 78% of the leaf).
* The brass pivot sits at the visual centre of the glow — a bright, precise "lamp core".

**Real-object scale** (1 BU = 11 cm): cover bowl radius 11.7 cm, fan radius 11 cm, page
thickness 0.46 mm, 11 pages, spine 2.97 cm wide × 23.4 cm tall × 4.0 cm deep, total
footprint ~14.7 cm wide × 23.4 cm tall.

## 4 · Materials and colour

Palette anchors from the site (website/public/style.css): paper cream #fbf7ef, ink #0b111a /
#121b28, orange #d74c20, warm light #ff9761; the lamp adds amber #ff9a4c and warm cream
paper #f5e7cc.

* **Paper** (Paper_Leaf_Ivory/Butter/Honey): Principled BSDF, base texture
  paper_cream.png (fibres, mottling, speckles, warm U-edge), emission colour texture
  paper_glow.png (amber gradient from the gutter), roughness 0.58, specular 0.30,
  sheen 0.06, fine noise bump. Thin side rims use Paper_Edge (warm tan) so individual
  leaf edges read in 3/4 views.
* **Walnut** (Wood_Walnut): wood_walnut.png — tileable procedural grain generated in
  scripts/make_textures.py, roughness 0.44, coat 0.18, subtle noise bump; cube-projected
  UVs with grain running vertically on the spine and cover.
* **Ink lacquer** (Ink_Lacquer): base (0.0065, 0.0085, 0.013) linear, roughness 0.30,
  coat 0.75 / coat roughness 0.07, faint orange-peel bump.
* **Brass** (Brass_Aged): metallic 1.0, roughness 0.32, warm brass base; **dark groove**
  (Wood_Inner_Dark); hidden Gutter_Emitter (Emission 26 W, colour 1.0/0.42/0.12).

Textures live in [textures/](textures/) and are packed into the .blend files; the GLB
files embed them.

## 5 · Rendering and compositing

All Blender renders: **Cycles**, Metal GPU (Apple M6, 12 cores), 2048 × 2048 final plates
at **96 samples**, 1200 × 1200 study plates at 56 samples, adaptive sampling 0.02, OIDN
denoise, max bounces 8 (diffuse 4 / glossy 4 / transmission 6), **Standard** view transform
(AgX was tested and pushed the amber glow to pink-white; Standard keeps the lamp warm),
gamma 1.0, exposure 0. Final plates are RGBA with transparent film and no backdrop.

**Cameras**

| Camera | Settings | Use |
| --- | --- | --- |
| front | orthographic, location (0.42, −8, 0), ortho scale 2.52 | logo / transparent plates / angle study (icon 2.36 → 90% height) |
| 3/4 hero | 85 mm, 13° to the right, 7° above, distance 6.35, target (0.42, 0, 0) | hero renders; shows page depth, D-cover edge, spine thickness |

**Light rigs** (area lights in BU; power in W): key softbox front-left, fill right, warm
rim from behind, warm gutter point.

| Pass | Key | Fill | Rim | Gutter point | World | Paper emission factor |
| --- | --- | --- | --- | --- | --- | --- |
| front / neutral | 270 W, 3.6 | 55 W, 3.2 | 115 W, 2.2 | 15 W | warm 0.30 | 1.00 |
| light | 260 W, 3.8 | 62 W, 3.4 | 85 W, 2.4 | 10 W | warm 0.50 | 0.78 |
| dark | 235 W, 3.0 | 26 W, 2.8 | 190 W, 2.0 | 21 W | warm 0.35 | 1.25 |

Light and dark logo plates are **separately lit** transparent renders, then composited
in scripts/compose.py (Pillow/numpy). The composites are the deliverable; the raw
plates stay in [work/](work/).

* **Light background:** radial cream (252,246,236 → 231,217,198); two layered soft drop
  shadows from the mark alpha (offset ≈ 0.6%/1.4% and 1.4%/3.6% of the frame, blur
  1.8%/5.5%, 30%/15%); a faint warm bloom for the hero.
* **Dark background:** radial ink (27,30,37 → 5,7,11) matching the night ink family; warm
  halo from the blurred alpha (amber 255,132,60), plus bloom extracted from bright pixels
  (threshold 0.66, amber tint) — the gutter glow reads clearly while the spine stays
  readable through rim light.
* **Icon tiles:** 22.5% corner radius; cream tile = radial cream + warm pool + soft
  shadow, mark = ink-lacquer; ink tile = radial ink + amber pool + bloom, mark = walnut.
  The icon crop is the front plate cropped to the icon camera framing (90% height).
* The 3/4 hero transparent plates are composited the same way; no Blender backdrop is
  used in the final composites (the .blend hero scene still contains a backdrop card for
  direct re-renders).

## 6 · Files

~~~
branding/lamp/
├── README.md
├── lamp.blend / lamp.glb              150°, walnut cover, 21 lamp objects, ~27.1k tris
├── lamp-ink.blend / lamp-ink.glb      150°, ink-lacquer cover (vector match)
├── renders/
│   ├── angle-study-sheet.png          110/125/140/150/155/170°, fit-square + 38 px checks
│   ├── small-size-check.png           actual 128/96/64/48/38 px + 4× zooms, light & dark
│   ├── logo-walnut-{transparent,light,dark}-2048.png
│   ├── logo-ink-{transparent,light,dark}-2048.png
│   ├── hero-walnut-{light,dark,transparent}-2048.png
│   ├── hero-ink-{light,dark,transparent}-2048.png
│   ├── icon-cream-tile-ink-{38,512,1024,2048}.png    rounded-square icon, ink cover (primary)
│   ├── icon-ink-tile-walnut-{38,512,1024,2048}.png   rounded-square icon, walnut cover (dark)
│   ├── icon-mark-ink-transparent-1024.png       bare square mark, icon framing
│   ├── icon-mark-walnut-transparent-1024.png
│   └── open-sequence.gif              23-frame fan-opening loop, 0°→150°→0° (80 ms/frame)
├── scripts/
│   ├── make_textures.py               tileable wood + paper + emission textures (numpy/Pillow)
│   ├── lamp_builder.py                procedural scene builder (geometry, materials, lights, cameras)
│   ├── render_final.py                renders the six-angle study + all 2048 transparent plates
│   ├── export_assets.py               saves lamp.blend / lamp.glb (and ink variants)
│   ├── render_open_sequence.py        renders the 23 fan-opening plates (640², transparent)
│   ├── make_open_sequence.py          composites those plates into renders/open-sequence.gif
│   └── compose.py                     light/dark composites, icon tiles, sheets (Pillow/numpy)
├── textures/                          wood_walnut.png, paper_cream.png, paper_glow.png
└── work/                              raw RGBA plates (final_*.png), animation frames, render log
~~~

**Source / GLB details**

* lamp.blend: hero 3/4 light scene at 150°, walnut, camera Lamp_Camera active;
  extra front ortho camera Camera_Front_Ortho; all textures packed; root collection
  DengUI_BookLamp carries custom properties chosen_sweep_deg=150, leaf_count=11,
  cover_finish, pivot_x; render is configured at 2048², Cycles. Collections separate
  spine, D cover, pages, brass hardware, gutter emitter, lights, camera, backdrop.
* lamp.glb / lamp-ink.glb: selected lamp geometry only (21 mesh objects, no lights,
  cameras or backdrop), ~27.1k triangles, 1.74 MB (walnut) / 1.48 MB (ink); embedded
  wood_walnut, paper_cream, paper_glow textures and the three paper stocks; the paper
  glow exports as an emissive texture (+ KHR_materials_emissive_strength). glTF is Y-up;
  +Z is the old camera direction. **Units:** 1 glTF unit = 1 BU = 11 cm on the real
  object; scale by 0.11 for metres. Coat/bump/roughness variation of the Cycles shaders
  is not fully representable in glTF — the GLB keeps the base PBR colour, roughness,
  metallic and emissive texture, so use the .blend for beauty renders.
* The three paper stocks, the hidden gutter LED and the brass pin are separate objects/
  materials, so the scene can be re-lit, re-finished (walnut/ink) or re-swept.

## 7 · Rebuild

~~~bash
cd branding/lamp
BLENDER=/Applications/Blender.app/Contents/MacOS/Blender
PY=/Users/haolin/.dsh/dsh-runtimes/dsh-primary-runtime/dependencies/python/bin/python3

"$PY" scripts/make_textures.py                                      # textures/*.png
"$BLENDER" -b --factory-startup --python scripts/render_final.py -- study   # 6 angles + walnut 150
"$BLENDER" -b --factory-startup --python scripts/render_final.py -- final all   # 10 × 2048 plates
"$BLENDER" -b --factory-startup --python scripts/export_assets.py -- walnut  # lamp.blend / lamp.glb
"$BLENDER" -b --factory-startup --python scripts/export_assets.py -- ink     # lamp-ink.*
"$PY" scripts/compose.py all                                        # composites, icons, sheets
# optional fan-opening loop
"$BLENDER" -b --factory-startup --python scripts/render_open_sequence.py
"$PY" scripts/make_open_sequence.py
~~~

Any sweep can be previewed with
"$BLENDER" -b --factory-startup --python scripts/lamp_builder.py -- --sweep 140 --mode front --res 900 --out work/preview.png
(add --finish ink, --mode hero, --leaves N, --endpaper).

## 8 · 38 px guidance — what to keep

The mark has to survive at **38 px**. From the 38 px checks
([renders/small-size-check.png](renders/small-size-check.png)):

**Keep**
1. the straight vertical **spine** — the D stem (strongest dark/light contrast);
2. **both rounded cover shoulders** and the bowl outline — they separate "D cover" from
   "fan", and are the first things lost if the fan is opened past ~155°;
3. a clear **amber gutter** core — the only "lamp" cue that survives at 38 px;
4. a light/dark pairing: ink cover on cream, walnut (or cream) cover on ink. The bare ink
   cover on an ink tile loses its silhouette — use the night variant or a tile.

**Drop / simplify**
* 11 individual leaves → 5–6 broad wedges (as in the vector mark); at 38 px they converge
  to a radial glow anyway;
* wood grain, brass pivot/washer, hinge groove, deckle edges — invisible at 38 px;
* the full gauge of the fan (92% paper fill) → keep the 15° shoulders, they matter more
  than leaf count.

**Tile vs. bare mark:** a rounded-square tile (22.5% radius) gives the icon a home on any
header background and adds contrast; the cream tile with ink cover is the primary 38 px
asset, with the ink tile + walnut cover for dark mode. The bare transparent marks work on
matching backgrounds (ink on cream, walnut on dark) but are less robust at 38 px on busy
backgrounds. Vector simplification is owned by the mark-designer; the 3D icon renders
are available as reference / fallback.

## 9 · Notes, limits, and what the vector side still owns

* The final 2D vector mark is not produced here; branding/mark/dengui-mark.svg and
  dengui-mark-night.svg are the design of record. This model's geometry matches them:
  D cover R = 1.06 about the pivot, straight spine, 150° sweep, 15° shoulders, amber
  gutter, ink cover (night: walnut/ink variant).
* 3D has **11 leaves**; the vector uses 6 broad pages (intentional simplification).
* Light/dark backgrounds, shadows, halo and bloom are 2D composites of the transparent
  Cycles plates; they are not the raw render. The transparent plates are unmodified
  (clean crop: the 2048 frames are centred; the square icon crop is 90% height).
* Tone mapping is deliberately **Standard**, not AgX — AgX desaturated the amber glow to
  pink-white in our A/B tests. If the project later moves to Filmic/AgX for a cinematic
  hero, boost the gutter emission or use a high-contrast look.
* renders/open-sequence.gif is a 23-frame, 640 × 640, 80 ms/frame (~1.8 s) headless
  Cycles loop of the ink lamp opening 0°→150°→0° (with short holds at both ends), built
  from transparent plates and composited on the light background with the same
  shadow/bloom recipe. At 0° the pages collapse to a single right-pointing bundle — a
  deliberate "closed fan" state, not a closed book. No MP4 was encoded (ffmpeg is not
  available in this environment). Geometry, camera and light rig are the same as the
  stills; frames and composited JPGs are in work/anim/.
* Scratch scripts used during exploration (probe.py, experiment.py, workbench.py) and
  intermediate previews were removed; work/ keeps only the final plates, the optional
  animation frames and the render log.

## 10 · Provenance

* Reference photo: supplied with the brief (folding paper lamp with wooden cover); used
  for the fan-of-rounded-pages, walnut cover and warm gutter direction only.
* All meshes are procedurally authored in scripts/lamp_builder.py; all textures are
  generated by scripts/make_textures.py; no external 3D/asset dependencies.
* Sheet typography uses macOS system fonts (New York, SF Pro, SF Mono); they are not
  bundled and are used only in the PNG sheets.
* Existing repo files were not modified. Work happened only inside branding/lamp/.

*Built 2026-12-23 with Blender 5.2.2 LTS (headless, Cycles Metal) · chosen sweep 150°.*
