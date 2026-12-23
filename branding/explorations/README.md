# DengUI book-lamp D — exploration trail

This folder holds my 2D exploration of the DengUI mark (task-2) and the final QA pass. The final selected mark and icons live in `branding/mark/` (owned by the lead / final assets owner); I did not modify them.

## What the brief asked for
A letter-D-shaped folding book lamp, opened slightly, turned into the DengUI logo mark: straight spine/cover = D stem, fanned paper leaves = D bowl, warm light from the gutter. Light and dark variants, legible at 16–64 px, unmistakable as a fanned book-lamp at large size, cohesive with the site's cream / ink / orange Chinese-landscape art.

## Constructions explored (renders in `build/`)
All coordinates were built in a 64×64 viewBox with the hinge at mid-left and the D bowl boundary sampled so that cuts/gaps terminate on the D curve. Raw prototype sheets are one-off Chrome renders; regenerate with the matching `tools/proto*.mjs` files.

| # | construction | renders | finding |
| --- | --- | --- | --- |
| 1 | **Petal fan** — covered D with radial amber cuts / lit paper petals | `build/proto5-*.png`, `build/proto6-*.png` | Strongest family. Paper-dominant (cream + ink keyline + warm hinge) held the D at 16–32 px; amber-lit and ink/gutter-glow colorways gave the boldest 16 px and best dark-mode options. |
| 2 | **Open Cover** — two cover boards + amber seam + ribbon | `build/proto7-{light,dark}.png` (O3/O4) | Most book-like literal object; ribbon adds brand charm; heavier than the petal fan at small sizes. |
| 3 | **Counter Lamp** — thick D frame with glowing fanned window in the counter | `build/proto7-{light,dark}.png` (C3) | Punchiest small-size icon in my set, but at 64 px+ the fan is a small inset and the full folded-bowl reading is weaker. |
| 4 | **Open Folio** — closed ink D with a narrow 3-page fan opening at the gutter | `build/proto8-{light,dark}.png` | Most literal "opened a little"; clean and iconic, but a wedge rather than a full fan at header size. |
| 5 | **Fanning pages** — layered D-shaped sheets / crisp under-leaves | `build/proto7-* (F1/F2)`, `build/proto9-*` | Under-leaves mostly hid behind the front leaf; double outlines got busy. Dropped. |
| 6 | **Radial cuts / open wedge / crack of light** | `build/proto2-*.png`, `build/proto3-*.png` | Thin radial slits read as sunburst/cassette, not pages; retreated to broad petals with few, clean gaps. |
| 7 | **Earlier full-fan geometry** | `build/proto-fan.png` | Useful baseline; the amber core read as a sun, so the leaf/page reading needed broader petals and cover cues. |

**Reusable lesson:** at 512 px, ink crease wedges that terminate on the clean D boundary while the petal bowl's valleys are pulled inward poke through as thin "whiskers" (I caught this in my T1 prototype). The final mark avoids it by putting a dark bowl base behind the fan and cutting true gaps. Also, broad cream leaves with a few gaps read as paper; thin radial light rays read as a sunburst.

## Outcome
The lead selected the final direction: a full D-shaped ink cover, 150° fan of 6 rounded cream pages with 15° cover shoulders, amber gutter glow, with a night variant (cream D + ink cuts), a glow variant and icon tiles. That final direction is a direct descendant of the petal-fan exploration (paper fan + clean shoulders + dark inversion).

Final assets and QA:
- Final assets: `branding/mark/dengui-mark.svg`, `dengui-mark-night.svg`, `dengui-mark-glow.svg`, `dengui-icon.svg`, `dengui-icon-square.svg`
- QA report: `branding/explorations/QA-final/QA-report.md`
- QA contact sheet: `branding/explorations/QA-final/qa-contact-sheet.png` (source: `qa-contact-sheet.html`)

**My recommendation (also the final choice):** the petal-fan family, with the cream paper fan as primary, amber-lit as the compact/app-icon colorway, and ink-gutter glow for dark/compact use. The final QA pass confirms the choice and lists two optional follow-ups (icon fan fidelity, light/night asset pairing).