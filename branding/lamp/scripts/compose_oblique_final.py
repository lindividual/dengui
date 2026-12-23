"""Compose U3 primary finals + icon tiles (+ optional U6/U5 alternate renders).
    python scripts/compose_oblique_final.py
Reads oblique/work/final_u3_*.png, writes oblique/renders/*.
"""
import math
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import compose as cp

OBL = os.path.join(cp.ROOT, "oblique")
WORK = os.path.join(OBL, "work")
OUT = os.path.join(OBL, "renders")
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


def fit_square(img, out_size=2048, pad=0.055):
    """Tight alpha-bbox crop fitted into a square with a small margin."""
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
    u3 = load("final_u3_ink_transparent.png")
    if u3 is None:
        raise SystemExit("U3 ink plate missing")
    save(u3, "oblique-transparent-2048.png")
    save(cp.compose_mark(u3, "light", hero=True), "oblique-light-2048.png")
    save(cp.compose_mark(u3, "dark", hero=True), "oblique-dark-2048.png")

    tt = load("final_u3_ink_tabletop.png")
    if tt is not None:
        save(tt.convert("RGB"), "oblique-tabletop-2048.png")
    wal = load("final_u3_walnut_transparent.png")
    if wal is not None:
        save(wal, "oblique-walnut-transparent-2048.png")

    ink_sq = fit_square(u3, 2048, 0.055)
    save(ink_sq.resize((1024, 1024), Image.LANCZOS), "icon-mark-ink-transparent-1024.png")
    tiles(ink_sq, "cream", "icon-cream-tile-ink")
    if wal is not None:
        wal_sq = fit_square(wal, 2048, 0.055)
        save(wal_sq.resize((1024, 1024), Image.LANCZOS), "icon-mark-walnut-transparent-1024.png")
        tiles(wal_sq, "ink", "icon-ink-tile-walnut")

    # alternate: U6 upright + back fan, only if already rendered
    for tag, prefix in (("u6", "alt-u6-backfan"), ("u5", "alt-u5-backfan")):
        alt = load("final_%s_ink_transparent.png" % tag)
        if alt is not None:
            save(alt, prefix + "-transparent-2048.png")
            save(cp.compose_mark(alt, "light", hero=True), prefix + "-light-2048.png")
            save(cp.compose_mark(alt, "dark", hero=True), prefix + "-dark-2048.png")
        else:
            print("alternate", tag, "not rendered (skipped)")
    print("done")


if __name__ == "__main__":
    main()
