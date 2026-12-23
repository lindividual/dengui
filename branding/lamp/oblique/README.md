# Oblique / upright pose exploration (v2)

This folder tracks the pose exploration that led to the current **vertical-spine mechanism**
final. The **current primary 3D source is now in [mechanism/](mechanism/)** — see
[mechanism/README.md](mechanism/README.md) for the selected S1 build, finals and source
files. The old radial-fan 150° model in the parent folder (branding/lamp/) is archived and
untouched; the flat-lay and upright studies below are kept as reference only.

## How we got here (timeline)

1. **v1 — radial hand-fan in a D backboard, 150° sweep, front view** (archived in
   branding/lamp/). Exploration: flat-lay **A–H** on a tabletop, 80–120° sweeps,
   elevation 42–58°, yaw 15–35° right, plus user-angle-sketch.png.
   Sheet: [oblique-study-sheet.png](oblique-study-sheet.png). **No 2048 finals were
   rendered for A–H** — fallback only.
2. **Sketch 1 — thick upright D from above-front-right** (user-angle-sketch.png,
   user-angle-sketch-crop.png). Studied upright/reclined cameras **U1–U6**:
   [upright-pose-sheet.png](upright-pose-sheet.png). U3 (reclined 12°, 100°, el 38°,
   yaw 26° R) was briefly selected; U5/U6 tested a back fan peeking above the cover and
   were rejected (read as tabs / a second fan). **No 2048 finals were written for U3/U5/U6.**
3. **Sketch 2 — mechanism correction** (user-mechanism-sketch.png) + real fan reference
   (user-fan-reference.png): the lamp must fold around a **vertical spine** like a book;
   a radial hand-fan inside a D board is wrong. Confirmed Option B: D-shaped covers open
   around the vertical spine and D-shaped leaves fan between them; the D outline comes
   jointly from spine + covers + pages.
4. **Mechanism study S1–S4** ([mechanism/mechanism-study-sheet.png](mechanism/mechanism-study-sheet.png)):
   D-card leaves vs book-like rounded pages, cover openings 25° / 40°, ink covers, U3-like
   camera (reclined 12°, el 38°, yaw 26° R, 85 mm), 7–10 leaves. **Selected: S1**
   (D-card leaves ×7, cover 25°, pages 45°, ink cover). S2 (40°/60°) runner-up;
   S3/S4 (book-like pages) read more like the reference book fan but weaken the D at
   38 px. S2–S4 plates are in mechanism/work/mech_S*.png.
5. **Finals of S1** are in [mechanism/renders/](mechanism/renders/) with the chosen-state
   source in [mechanism/lamp-mechanism.blend](mechanism/lamp-mechanism.blend) and
   [mechanism/lamp-mechanism.glb](mechanism/lamp-mechanism.glb) (walnut alternates
   alongside).

## Reference files

* user-angle-sketch.png, user-angle-sketch-crop.png — thickness + upright D face.
* user-mechanism-sketch.png — pages/covers swinging around the vertical spine.
* user-fan-reference.png — real folding lamps with thin fanned pages around a vertical
  spine (the image bytes are JPEG despite the .png name; a converted copy is in
  work/user-fan-reference-converted.jpg).
* mechanism/work/ — mechanism study plates, final 2048 transparent/tabletop plates and
  render logs.

## Status

* Flat-lay A–H and upright U1–U6: **study plates only** (900²), kept as fallback/reference.
* Mechanism S1: **final** — 2048 transparent/light/dark + tabletop hero, cream/ink icon
  tiles, .blend/.glb; ink primary, walnut alternate.
* v1 150° radial-fan assets: archived at branding/lamp/ root; untouched.
