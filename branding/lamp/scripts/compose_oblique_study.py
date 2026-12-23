"""Compose the oblique pose contact sheet (8 options) from oblique/work/opt_*.png.
    python scripts/compose_oblique_study.py
Writes branding/lamp/oblique/oblique-study-sheet.png
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import compose as cp

ROOT = cp.ROOT
OBL = os.path.join(ROOT, "oblique")
WORK = os.path.join(OBL, "work")

OPTIONS = [
    ("A", 80, 50, 28, "Most closed of the set. D cover dominates and the fan is a tight folding wedge; the 28° yaw pulls the stem diagonal."),
    ("B", 100, 50, 28, "Reference yaw 28°: fan/lamp balance is good, but the stem is diagonal and the D is the first thing to weaken."),
    ("C", 120, 50, 28, "Fullest fan at yaw 28°; starts to feel less 'partly open', and the D still runs diagonal."),
    ("D", 100, 42, 35, "Lowest camera + most yaw: strongest product-shot drama, weakest D legibility. Hero-valid, risky at 38 px."),
    ("E", 100, 58, 25, "Higher camera flattens fan depth; stem less diagonal than 28–35°, D reads better, less sense of an opened book."),
    ("F", 110, 55, 32, "Middle sweep + high camera: generous fan, diagonal stem; a compromise between C and E."),
    ("G", 100, 50, 15, "BEST: low yaw keeps the stem near-vertical, while el 50° is unmistakably oblique top-down; 100° fan reads as deliberately half-open. D first, lamp second."),
    ("H", 85, 50, 15, "Runner-up: most closed with low yaw — D is strongest here, fan shrinks to a folding wedge; 'book' reads, 'lamp' weakens."),
]
TAGS = {"G": "BEST", "H": "RUNNER-UP"}


def panel_tile(path, size):
    im = Image.open(path).convert("RGBA").resize((size, size), Image.LANCZOS)
    im.putalpha(cp.rounded_mask(size, int(size * 0.042)))
    return im


def main():
    M, GAP, PANEL = 70, 26, 560
    COLS = 4
    ROWS = 2
    W = 2 * M + COLS * PANEL + (COLS - 1) * GAP
    HEAD = 236
    CELL_H = 830
    FOOT = 150
    H = HEAD + ROWS * CELL_H + FOOT + 20
    sheet = Image.new("RGBA", (W, H), (245, 239, 230, 255))
    d = ImageDraw.Draw(sheet)
    d.text((M, 50), "DENGUI  ·  D BOOK LAMP  ·  OBLIQUE TOP-DOWN POSE STUDY", font=cp.font(cp.F_MONO, 25), fill=cp.ORANGE)
    d.text((M - 4, 86), "Partly open, seen from above.", font=cp.font(cp.F_SERIF, 80), fill=cp.INK)
    d.text((M, 198), "Ink-lacquer D cover · 11 leaves · lamp lying on a warm tabletop · 85 mm perspective, auto-fitted to 86% of a square icon frame (each panel is the fit-square crop) · 38 px check per pose",
           font=cp.font(cp.F_SANS, 25), fill=(88, 80, 69))
    for idx, (oid, sweep, el, yaw, note) in enumerate(OPTIONS):
        r, c = divmod(idx, COLS)
        x = M + c * (PANEL + GAP)
        y = HEAD + r * CELL_H
        path = os.path.join(WORK, "opt_%s.png" % oid)
        tile = panel_tile(path, PANEL)
        # card shadow
        sh = Image.new("L", sheet.size, 0)
        mk = cp.rounded_mask(PANEL, int(PANEL * 0.042))
        sh.paste(mk.point(lambda v: int(v * 0.20)), (x + 2, y + 10))
        sh = sh.filter(ImageFilter.GaussianBlur(14))
        layer = Image.new("RGBA", sheet.size, (74, 50, 26, 0))
        layer.putalpha(sh)
        sheet.alpha_composite(layer)
        sheet.alpha_composite(tile, dest=(x, y))
        if oid in TAGS:
            tw = 104 if TAGS[oid] == "BEST" else 152
            cp.rrect(d, [x + 18, y + 18, x + 18 + tw, y + 58], 20, fill=cp.hexc(cp.ORANGE) if TAGS[oid] == "BEST" else (248, 241, 229))
            d.text((x + 18 + tw // 2, y + 38), TAGS[oid], font=cp.font(cp.F_MONO, 19),
                   fill=(255, 246, 233) if TAGS[oid] == "BEST" else (120, 105, 86), anchor="mm")
        # labels under the panel
        ly = y + PANEL + 18
        d.text((x, ly), oid, font=cp.font(cp.F_SERIF, 52), fill=cp.INK)
        d.text((x + 48, ly + 18), "%d° sweep" % sweep, font=cp.font(cp.F_SANS, 28), fill=cp.INK)
        d.text((x, ly + 62), "el %d° · yaw %d° · 85 mm" % (el, yaw), font=cp.font(cp.F_MONO, 20), fill=(140, 126, 106))
        nf = cp.font(cp.F_SANS, 22)
        for k, line in enumerate(cp.wrap(d, note, nf, 340)):
            d.text((x, ly + 94 + k * 29), line, font=nf, fill=(72, 66, 58))
        # 38 px check (rounded square thumbnail + 4x nearest) on right of cell
        tx = x + 380
        small = panel_tile(path, 38)
        sheet.alpha_composite(small, dest=(tx, ly + 2))
        d.text((tx + 19, ly + 48), "38 px", font=cp.font(cp.F_MONO, 17), fill=(140, 126, 106), anchor="ma")
        zoom = small.resize((152, 152), Image.NEAREST)
        sheet.alpha_composite(zoom, dest=(tx, ly + 76))
    # footer band
    fy = HEAD + ROWS * CELL_H + 8
    fx0, fx1 = M, W - M
    cp.rrect(d, [fx0, fy, fx1, fy + 132], 24, fill=(20, 22, 27))
    d.text((fx0 + 44, fy + 30), "LEANING:  G", font=cp.font(cp.F_MONO, 24), fill=cp.hexc(cp.AMBER))
    d.text((fx0 + 44, fy + 64), "100° sweep · el 50° · yaw 15° — clear D, clearly oblique, unmistakably half-open.", font=cp.font(cp.F_SANS, 30), fill=(251, 245, 235))
    d.text((fx0 + 44, fy + 104), "H (85°) if the user wants it more closed; B/F if more yaw is wanted. Awaiting pick before 2048 finals, icon tiles and the chosen-state .blend/.glb.", font=cp.font(cp.F_SANS, 22), fill=(190, 181, 168))
    out = os.path.join(OBL, "oblique-study-sheet.png")
    cp.save_rgb(sheet, "../oblique/oblique-study-sheet.png") if False else None
    sheet.convert("RGB").save(out, optimize=True)
    print("wrote", out, sheet.size)


if __name__ == "__main__":
    main()
