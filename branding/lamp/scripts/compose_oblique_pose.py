"""Upright pose sheet: U1–U4 (U3 selected) + the back-fan peek tests U5/U6
(tested, not selected because the back fan reads as a second fan / tabs).
    python scripts/compose_oblique_pose.py
Writes branding/lamp/oblique/upright-pose-sheet.png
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

ROWS = [
    ("U1", "Upright", 100, 36, 24, 0, "Upright, no back fan. Clean D face; top + right thickness visible; 100° fan tucked inside the bowl."),
    ("U2", "Upright", 100, 42, 28, 0, "Runner-up: more top-down and more yaw; D still clear, fan flatter."),
    ("U3", "Reclined 12°", 100, 38, 26, 12, "SELECTED: leans back like the sketch. Tall readable D face, top + right cover thickness, fan 100° partly open, clearly oblique."),
    ("U4", "Reclined 12°", 85, 38, 26, 12, "Too closed: the fan becomes a folding wedge; D strongest, but 'lamp' weakens."),
]
TAGS = {"U3": "SELECTED"}


def tile(path, size):
    im = Image.open(path).convert("RGBA").resize((size, size), Image.LANCZOS)
    im.putalpha(cp.rounded_mask(size, int(size * 0.045)))
    return im


def main():
    M, GAP, PANEL = 70, 26, 540
    W = 2 * M + 4 * PANEL + 3 * GAP
    HEAD = 272
    H = 1770
    sheet = Image.new("RGBA", (W, H), (245, 239, 230, 255))
    d = ImageDraw.Draw(sheet)
    d.text((M, 52), "DENGUI  ·  D BOOK LAMP  ·  UPRIGHT POSE STUDY  ·  SKETCH ANGLE", font=cp.font(cp.F_MONO, 24), fill=cp.ORANGE)
    d.text((M - 4, 88), "The sketch angle: upright D, seen from above-front-right.", font=cp.font(cp.F_SERIF, 64), fill=cp.INK)
    d.text((M, 184), "SELECTED: U3 · 100° fan · reclined 12° · camera el 38° · yaw 26° right · ink-lacquer cover · 11 leaves · 85 mm perspective · fit-square auto-crop (84%) · warm tabletop",
           font=cp.font(cp.F_SANS, 23), fill=(88, 80, 69))
    for i, (oid, pose, sweep, el, yaw, lean, note) in enumerate(ROWS):
        x = M + i * (PANEL + GAP)
        y = HEAD
        path = os.path.join(WORK, "up_%s.png" % oid)
        t = tile(path, PANEL)
        sh = Image.new("L", sheet.size, 0)
        mk = cp.rounded_mask(PANEL, int(PANEL * 0.045))
        sh.paste(mk.point(lambda v: int(v * 0.20)), (x + 2, y + 10))
        sh = sh.filter(ImageFilter.GaussianBlur(14))
        layer = Image.new("RGBA", sheet.size, (74, 50, 26, 0)); layer.putalpha(sh)
        sheet.alpha_composite(layer)
        sheet.alpha_composite(t, dest=(x, y))
        if oid in TAGS:
            cp.rrect(d, [x + 16, y + 16, x + 16 + 128, y + 56], 20, fill=cp.hexc(cp.ORANGE))
            d.text((x + 80, y + 36), TAGS[oid], font=cp.font(cp.F_MONO, 19), fill=(255, 246, 233), anchor="mm")
        ly = y + PANEL + 16
        d.text((x, ly), oid, font=cp.font(cp.F_SERIF, 50), fill=cp.INK)
        d.text((x + 46, ly + 18), pose, font=cp.font(cp.F_SANS, 26), fill=cp.INK)
        d.text((x, ly + 58), "%d° · el %d° · yaw %d° R · lean %d°" % (sweep, el, yaw, lean), font=cp.font(cp.F_MONO, 19), fill=(140, 126, 106))
        nf = cp.font(cp.F_SANS, 22)
        for k, line in enumerate(cp.wrap(d, note, nf, 370)):
            d.text((x, ly + 90 + k * 29), line, font=nf, fill=(72, 66, 58))
        tx = x + 404
        sm = tile(path, 38)
        sheet.alpha_composite(sm, dest=(tx, ly + 2))
        d.text((tx + 19, ly + 46), "38 px", font=cp.font(cp.F_MONO, 15), fill=(140, 126, 106), anchor="ma")
        sheet.alpha_composite(sm.resize((130, 130), Image.NEAREST), dest=(tx, ly + 72))
    # back-fan peek test strip
    sy = 1040
    d.text((M, sy), "BACK-FAN PEEK TEST  —  5 extra leaves behind the cover (radius 1.22)  ·  TESTED, NOT SELECTED", font=cp.font(cp.F_MONO, 22), fill=(150, 132, 112))
    px = M
    for oid, label, note in [
        ("U5", "TESTED · NOT SELECTED — U5 · Reclined 12° + back fan", "Tips peek above/right of the cover like the sketch, but read as a row of tabs behind a plaque; adds a second fan, which conflicts with 'not fully open'."),
        ("U6", "TESTED · NOT SELECTED — U6 · Upright + back fan", "Same back-fan idea upright: more silhouette noise and a second fan; not chosen as the final pose."),
    ]:
        path = os.path.join(WORK, "up_%s.png" % oid)
        tmp = tile(path, 300)
        sheet.alpha_composite(tmp, dest=(px, sy + 36))
        d.text((px + 324, sy + 44), label, font=cp.font(cp.F_SANS, 23), fill=(112, 99, 82))
        nf = cp.font(cp.F_SANS, 22)
        for k, line in enumerate(cp.wrap(d, note, nf, 380)):
            d.text((px + 324, sy + 84 + k * 30), line, font=nf, fill=(72, 66, 58))
        px += 800
    # footer
    fy = H - 176
    cp.rrect(d, [M, fy, W - M, fy + 124], 22, fill=(20, 22, 27))
    d.text((M + 40, fy + 18), "SELECTED:  U3", font=cp.font(cp.F_MONO, 23), fill=cp.hexc(cp.AMBER))
    d.text((M + 40, fy + 46), "Reclined 12° · 100° fan · el 38° · yaw 26° right · no back fan — thick upright D face, cover thickness visible, pages partly open, clearly oblique.", font=cp.font(cp.F_SANS, 24), fill=(251, 245, 235))
    d.text((M + 40, fy + 82), "Back-fan peek U5/U6 tested and rejected (reads as tabs/second fan). Flat-lay A–H in oblique-study-sheet.png are fallback only.", font=cp.font(cp.F_SANS, 20), fill=(190, 181, 168))
    out = os.path.join(OBL, "upright-pose-sheet.png")
    sheet.convert("RGB").save(out, optimize=True)
    print("wrote", out, sheet.size)


if __name__ == "__main__":
    main()
