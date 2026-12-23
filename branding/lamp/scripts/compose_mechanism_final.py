"""Compose S1 mechanism finals, icon tiles and 38 px checks.
    python scripts/compose_mechanism_final.py
Reads oblique/mechanism/work/final_s1_*.png, writes oblique/mechanism/renders/*.
"""
import math
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import compose as cp

MECH = os.path.join(cp.ROOT, "oblique", "mechanism")
WORK = os.path.join(MECH, "work")
OUT = os.path.join(MECH, "renders")
os.makedirs(OUT, exist_ok=True)


def load(name):
    p = os.path.join(WORK, name)
    if not os.path.exists(p):
        print("MISSING", p)
        return None
    return Image.open(p).convert("RGBA")


def save(img, name):
    p = os.path.join(OUT, name)
    img.save(p, optimize=True)
    print("wrote", p)


def fit_square(img, out_size=2048, pad=0.05):
    bbox = img.getchannel("A").getbbox()
    crop = img.crop(bbox)
    cw, ch = crop.size
    side = int(math.ceil(max(cw, ch) / (1.0 - 2.0 * pad)))
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.alpha_composite(crop, ((side - cw) // 2, (side - ch) // 2))
    return sq.resize((out_size, out_size), Image.LANCZOS)


def tiles(mark_square, style, prefix, sizes=(2048, 1024, 512, 38)):
    t = cp.make_icon_tile(mark_square, style, 2048)
    for s in sizes:
        save(t.resize((s, s), Image.LANCZOS), "%s-%d.png" % (prefix, s))
    return t


def main():
    ink = load("final_s1_ink_transparent.png")
    wal = load("final_s1_walnut_transparent.png")
    if ink is None:
        raise SystemExit("S1 ink transparent plate missing")
    save(ink, "mechanism-transparent-2048.png")
    save(cp.compose_mark(ink, "light", hero=True), "mechanism-light-2048.png")
    save(cp.compose_mark(ink, "dark", hero=True), "mechanism-dark-2048.png")
    tt = load("final_s1_ink_tabletop.png")
    if tt is not None:
        save(tt.convert("RGB"), "mechanism-tabletop-2048.png")

    ink_sq = fit_square(ink, 2048, 0.05)
    save(ink_sq.resize((1024, 1024), Image.LANCZOS), "icon-mark-ink-transparent-1024.png")
    tiles(ink_sq, "cream", "icon-cream-tile-ink")

    if wal is not None:
        save(wal, "mechanism-walnut-transparent-2048.png")
        save(cp.compose_mark(wal, "light", hero=True), "mechanism-walnut-light-2048.png")
        save(cp.compose_mark(wal, "dark", hero=True), "mechanism-walnut-dark-2048.png")
        wtt = load("final_s1_walnut_tabletop.png")
        if wtt is not None:
            save(wtt.convert("RGB"), "mechanism-walnut-tabletop-2048.png")
        wal_sq = fit_square(wal, 2048, 0.05)
        save(wal_sq.resize((1024, 1024), Image.LANCZOS), "icon-mark-walnut-transparent-1024.png")
        tiles(wal_sq, "ink", "icon-ink-tile-walnut")
    print("done")


if __name__ == "__main__":
    main()
