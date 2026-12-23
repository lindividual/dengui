"""Mechanism study sheet: S1–S4 (leaf style x opening). S1 recommended.
    python scripts/compose_mechanism_study.py
Writes branding/lamp/oblique/mechanism/mechanism-study-sheet.png
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import compose as cp

F_TITLE = "/System/Library/Fonts/Avenir Next.ttc"
ROOT = cp.ROOT
MECH = os.path.join(ROOT, "oblique", "mechanism")
WORK = os.path.join(MECH, "work")

ROWS = [
    ("S1", "D-card leaves", 7, 25, 45, "SELECTED",
     "D-shaped pages share the bowl with the ink cover arcs; reads as one D first, fanned book second. Pages peek past the cover; closest to the approved test_m1."),
    ("S2", "D-card leaves", 7, 40, 60, "RUNNER-UP",
     "More open: bigger fan and more visible page faces, D still clear; slightly less 'partly open'. Good if the user wants more lamp glow."),
    ("S3", "Book pages", 10, 25, 45, "",
     "Rounded-rectangle pages read most like a real folding book/fan; the D then relies on the ink cover arc behind the fan — softer D at 38 px."),
    ("S4", "Book pages", 10, 40, 60, "",
     "Fullest paper-fan volume, closest to the fan reference; the ink D cover is most hidden behind the pages, so the emblem reads fan-first."),
]


def tile(path, size):
    im = Image.open(path).convert("RGBA").resize((size, size), Image.LANCZOS)
    im.putalpha(cp.rounded_mask(size, int(size * 0.045)))
    return im


def main():
    M, GAP, PANEL = 70, 26, 590
    W = 2 * M + 4 * PANEL + 3 * GAP
    HEAD = 272
    H = 1440
    sheet = Image.new("RGBA", (W, H), (245, 239, 230, 255))
    d = ImageDraw.Draw(sheet)
    d.text((M, 52), "DENGUI  ·  D BOOK LAMP  ·  MECHANISM STUDY  ·  VERTICAL-SPINE FOLD", font=cp.font(cp.F_MONO, 24), fill=cp.ORANGE)
    d.text((M - 2, 84), "Hinged at the spine: D covers + fanned pages.", font=cp.font(F_TITLE, 60), fill=cp.INK)
    d.text((M, 186), "Ink D covers hinge on the vertical spine and open like a book; 7–10 paper leaves fan around the same spine. D-card pages vs. book-like rounded pages, 25° / 40° cover openings. No back fan, no window.",
           font=cp.font(cp.F_SANS, 23), fill=(88, 80, 69))
    d.text((M, 216), "Lamp standing and leaning 12° back on a warm tabletop · camera el 38°, yaw 26° right, 85 mm perspective · fit-square auto-crop (84%) · 38 px check per option",
           font=cp.font(cp.F_SANS, 23), fill=(88, 80, 69))
    for i, (oid, style, n, cov, fan, tag, note) in enumerate(ROWS):
        x = M + i * (PANEL + GAP)
        y = HEAD
        path = os.path.join(WORK, "mech_%s.png" % oid)
        t = tile(path, PANEL)
        sh = Image.new("L", sheet.size, 0)
        mk = cp.rounded_mask(PANEL, int(PANEL * 0.045))
        sh.paste(mk.point(lambda v: int(v * 0.20)), (x + 2, y + 10))
        sh = sh.filter(ImageFilter.GaussianBlur(14))
        layer = Image.new("RGBA", sheet.size, (74, 50, 26, 0)); layer.putalpha(sh)
        sheet.alpha_composite(layer)
        sheet.alpha_composite(t, dest=(x, y))
        if tag:
            tw = 124 if tag == "SELECTED" else 136
            cp.rrect(d, [x + 16, y + 16, x + 16 + tw, y + 56], 20, fill=cp.hexc(cp.ORANGE) if tag == "SELECTED" else (248, 241, 229))
            d.text((x + 16 + tw // 2, y + 36), tag, font=cp.font(cp.F_MONO, 19),
                   fill=(255, 246, 233) if tag == "SELECTED" else (120, 105, 86), anchor="mm")
        ly = y + PANEL + 16
        d.text((x, ly), oid, font=cp.font(cp.F_SERIF, 52), fill=cp.INK)
        d.text((x + 58, ly + 18), style, font=cp.font(cp.F_SANS, 29), fill=cp.INK)
        d.text((x, ly + 64), "%d leaves · cover %d° · pages %d° · ink cover" % (n, cov, fan), font=cp.font(cp.F_MONO, 20), fill=(140, 126, 106))
        nf = cp.font(cp.F_SANS, 22)
        for k, line in enumerate(cp.wrap(d, note, nf, PANEL - 6)):
            d.text((x, ly + 98 + k * 30), line, font=nf, fill=(72, 66, 58))
        # 38 px check under the note
        sm = tile(path, 38)
        sy = ly + 204
        d.text((x, sy + 8), "38 px", font=cp.font(cp.F_MONO, 19), fill=(140, 126, 106))
        sheet.alpha_composite(sm, dest=(x + 90, sy))
        d.text((x + 152, sy + 8), "→ ×4", font=cp.font(cp.F_MONO, 19), fill=(140, 126, 106))
        sheet.alpha_composite(sm.resize((152, 152), Image.NEAREST), dest=(x + 210, sy - 8))
    fy = H - 180
    cp.rrect(d, [M, fy, W - M, fy + 128], 22, fill=(20, 22, 27))
    d.text((M + 40, fy + 18), "SELECTED:  S1 — D-card leaves, 7 leaves, cover 25°, pages 45°, ink cover", font=cp.font(cp.F_MONO, 22), fill=cp.hexc(cp.AMBER))
    d.text((M + 40, fy + 48), "Chosen by the lead for the new logo: D-card pages + ink cover arcs + straight spine jointly form the D while the fan clearly opens past the cover. S2–S4 remain reference only.", font=cp.font(cp.F_SANS, 22), fill=(251, 245, 235))
    d.text((M + 40, fy + 82), "Finals from S1: 2048 transparent / light / dark · tabletop hero · cream + ink icon tiles · lamp-mechanism.blend / .glb · walnut-cover alternate.", font=cp.font(cp.F_SANS, 20), fill=(190, 181, 168))
    out = os.path.join(MECH, "mechanism-study-sheet.png")
    sheet.convert("RGB").save(out, optimize=True)
    print("wrote", out, sheet.size)


if __name__ == "__main__":
    main()
