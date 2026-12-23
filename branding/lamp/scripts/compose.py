"""Compose branded light/dark finals, icon tiles, the angle study sheet and
the small-size check sheet from the Blender plates in work/.

Run with the bundled Python (Pillow + numpy):
    python compose.py [logos|icons|sheet|small|all]
"""
import os
import sys
import math
import textwrap

import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
WORK = os.path.join(ROOT, "work")
OUT = os.path.join(ROOT, "renders")
os.makedirs(OUT, exist_ok=True)

F_SERIF = "/System/Library/Fonts/NewYork.ttf"
F_SANS = "/System/Library/Fonts/SFNS.ttf"
F_MONO = "/System/Library/Fonts/SFNSMono.ttf"

CREAM = (246, 239, 228)
INK = (17, 19, 23)
ORANGE = (215, 76, 32)
AMBER = (255, 168, 96)
MUTED = (108, 99, 87)

LIGHT_IN = (252, 246, 236)
LIGHT_OUT = (231, 217, 198)
DARK_IN = (27, 30, 37)
DARK_OUT = (5, 7, 11)

ANGLES = [110, 125, 140, 150, 155, 170]
NOTES = {
    110: "Pages gathered into a narrow wedge; most of the bowl is bare cover. Reads as a fan in a D frame, not yet an opened lamp.",
    125: "More of the fan appears, but the cover shoulders dominate and the lamp still feels closed.",
    140: "Balanced, though the fan is visibly tighter than the vector mark; the shoulders grow to ~25 deg.",
    150: "CHOSEN. The fan fills the bowl while ~15 deg shoulders keep the straight spine and D bowl crisp.",
    155: "Almost identical to 150 deg; the shoulders start to pinch and the D loses a little book-cover weight.",
    170: "Fan floods the bowl; almost no shoulder left. Reads as a fan more than a folding book lamp.",
}


def font(path, size):
    return ImageFont.truetype(path, size)


def hexc(c):
    return tuple(int(v) for v in c)


def radial_bg(size, center, inner, outer, power=1.3, rmax=0.85):
    w, h = size
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    cx, cy = center[0] * w, center[1] * h
    r = np.sqrt((x - cx) ** 2 + (y - cy) ** 2) / (rmax * max(w, h))
    t = np.clip(r, 0, 1) ** power
    arr = np.array(inner, np.float32)[None, None, :] * (1 - t[..., None]) + np.array(outer, np.float32)[None, None, :] * t[..., None]
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGB")


def screen_rgb(a, b):
    a = np.asarray(a, np.float32)
    b = np.asarray(b, np.float32)
    return Image.fromarray(np.clip(255 - (255 - a) * (255 - b) / 255.0, 0, 255).astype(np.uint8), "RGB")


def alpha_blur(alpha, radius):
    return alpha.filter(ImageFilter.GaussianBlur(radius))


def glow_from_alpha(fg, blur, color, gain):
    a = alpha_blur(fg.getchannel("A"), blur)
    arr = (np.asarray(a, np.float32) / 255.0 * gain)[..., None] * np.array(color, np.float32)[None, None, :]
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGB")


def bloom_from_rgb(fg, threshold, blur, tint, gain):
    arr = np.asarray(fg, np.float32) / 255.0
    rgb = arr[..., :3]
    a = arr[..., 3:4] if arr.shape[-1] == 4 else 1.0
    lum = rgb.max(-1, keepdims=True)
    m = np.clip((lum - threshold) / (1.0 - threshold), 0, 1) ** 1.4 * a
    t = m * (np.array(tint, np.float32) / 255.0)[None, None, :] * gain
    img = Image.fromarray(np.clip(t * 255, 0, 255).astype(np.uint8), "RGB")
    return img.filter(ImageFilter.GaussianBlur(blur))


def add_shadow(base, fg, offset, blur, color, opacity):
    a = fg.getchannel("A")
    sh = Image.new("L", fg.size, 0)
    sh.paste(a, offset)
    sh = sh.filter(ImageFilter.GaussianBlur(blur)).point(lambda v: int(v * opacity))
    layer = Image.new("RGBA", fg.size, color + (0,))
    layer.putalpha(sh)
    base.alpha_composite(layer)


def compose_mark(fg, mode="light", hero=False):
    """fg: transparent RGBA plate. Returns RGB composite."""
    w, h = fg.size
    if mode == "light":
        bg = radial_bg((w, h), (0.5, 0.43), LIGHT_IN, LIGHT_OUT, 1.4, 0.82)
        base = bg.convert("RGBA")
        add_shadow(base, fg, (int(0.006 * w), int(0.014 * h)), int(0.018 * w), (86, 58, 32), 0.30)
        add_shadow(base, fg, (int(0.014 * w), int(0.036 * h)), int(0.055 * w), (118, 86, 52), 0.15)
        base.alpha_composite(fg)
        out = base.convert("RGB")
        if hero:
            glow = bloom_from_rgb(fg, 0.86, int(0.025 * w), (255, 176, 104), 0.18)
            out = screen_rgb(out, glow)
        return out
    # dark
    bg = radial_bg((w, h), (0.47, 0.5), DARK_IN, DARK_OUT, 1.25, 0.9)
    base = bg.convert("RGBA")
    add_shadow(base, fg, (int(0.006 * w), int(0.016 * h)), int(0.03 * w), (0, 0, 0), 0.55)
    base.alpha_composite(fg)
    out = base.convert("RGB")
    halo = glow_from_alpha(fg, int(0.07 * w), (255, 132, 60), 0.34 if hero else 0.30)
    bloom = bloom_from_rgb(fg, 0.66, int(0.026 * w), (255, 154, 80), 0.55 if hero else 0.45)
    out = screen_rgb(screen_rgb(out, halo), bloom)
    return out


def rounded_mask(size, radius, ss=4):
    big = Image.new("L", (size * ss, size * ss), 0)
    d = ImageDraw.Draw(big)
    d.rounded_rectangle([0, 0, size * ss - 1, size * ss - 1], radius=int(radius * ss), fill=255)
    return big.resize((size, size), Image.LANCZOS)


def icon_crop(front, frac=2.36 / 2.52):
    w, h = front.size
    cw, ch = int(round(w * frac)), int(round(h * frac))
    l, t = (w - cw) // 2, (h - ch) // 2
    return front.crop((l, t, l + cw, t + ch))


def make_icon_tile(mark_square, style="cream", size=2048, mark_scale=1.0):
    """mark_square: RGBA square (icon framing). style cream: ink cover mark;
    style ink: walnut cover mark. Returns RGBA tile with transparent rounded corners."""
    mark = mark_square.resize((size, size), Image.LANCZOS)
    if style == "cream":
        bg = radial_bg((size, size), (0.5, 0.45), (252, 248, 241), (238, 228, 213), 1.35, 0.85)
    else:
        bg = radial_bg((size, size), (0.48, 0.48), (31, 34, 42), (7, 9, 14), 1.35, 0.9)
    base = bg.convert("RGBA")
    # warm light pool behind the fan
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    cx, cy = 0.37 * size, 0.5 * size
    rr = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / (0.48 * size)
    g = np.clip(1 - rr, 0, 1) ** 2.0
    if style == "cream":
        gcol = np.array((255, 176, 104), np.float32)
        gain = 0.16
    else:
        gcol = np.array((255, 142, 70), np.float32)
        gain = 0.28
    glow = np.zeros((size, size, 3), np.float32) + gcol[None, None, :] * (g * gain)[..., None]
    base = screen_rgb(base.convert("RGB"), Image.fromarray(np.clip(glow, 0, 255).astype(np.uint8), "RGB")).convert("RGBA")
    if style == "cream":
        add_shadow(base, mark, (int(0.004 * size), int(0.018 * size)), int(0.022 * size), (96, 66, 38), 0.30)
    else:
        add_shadow(base, mark, (int(0.004 * size), int(0.02 * size)), int(0.03 * size), (0, 0, 0), 0.55)
    base.alpha_composite(mark)
    if style == "ink":
        bloom = bloom_from_rgb(mark, 0.62, int(0.03 * size), (255, 150, 76), 0.50)
        base = screen_rgb(base.convert("RGB"), bloom).convert("RGBA")
        # restore alpha (mark + bg only)
    mask = rounded_mask(size, int(size * 0.225))
    base.putalpha(mask)
    return base


def icon_mark_transparent(mark_square, size=1024):
    return mark_square.resize((size, size), Image.LANCZOS)


def save_rgba(img, name):
    p = os.path.join(OUT, name)
    img.save(p, optimize=True)
    print("wrote", p)
    return p


def save_rgb(img, name):
    p = os.path.join(OUT, name)
    img.convert("RGB").save(p, optimize=True)
    print("wrote", p)
    return p


def load_work(name):
    p = os.path.join(WORK, name)
    if not os.path.exists(p):
        print("MISSING", p)
        return None
    return Image.open(p).convert("RGBA")


# ------------------------------------------------------------------ 1. logos + heroes
def do_logos():
    # transparent originals
    mapping = [
        ("final_front_walnut_neutral.png", "logo-walnut-transparent-2048.png"),
        ("final_front_ink_neutral.png", "logo-ink-transparent-2048.png"),
    ]
    for src, dst in mapping:
        im = load_work(src)
        if im is not None:
            save_rgba(im, dst)
    for finish in ("walnut", "ink"):
        for mode in ("light", "dark"):
            im = load_work("final_front_%s_%s.png" % (finish, mode))
            if im is not None:
                save_rgb(compose_mark(im, mode, hero=False), "logo-%s-%s-2048.png" % (finish, mode))
            him = load_work("final_hero_%s_%s.png" % (finish, mode))
            if him is not None:
                save_rgb(compose_mark(him, mode, hero=True), "hero-%s-%s-2048.png" % (finish, mode))
    # transparent hero (light-lit plate, no shadow)
    for finish in ("walnut", "ink"):
        him = load_work("final_hero_%s_light.png" % finish)
        if him is not None:
            save_rgba(him, "hero-%s-transparent-2048.png" % finish)


# ------------------------------------------------------------------ 2. icons
def do_icons(also_small=True):
    fw = load_work("final_front_walnut_neutral.png")
    fi = load_work("final_front_ink_neutral.png")
    if fw is None or fi is None:
        print("icons need final front plates; skipping")
        return
    icon_w = icon_crop(fw)
    icon_i = icon_crop(fi)
    # transparent square icon marks (fit to square, 90% height)
    save_rgba(icon_mark_transparent(icon_w, 1024), "icon-mark-walnut-transparent-1024.png")
    save_rgba(icon_mark_transparent(icon_i, 1024), "icon-mark-ink-transparent-1024.png")
    # cream tile, ink-lacquer cover (primary, matches vector mark)
    tile_cream = make_icon_tile(icon_i, "cream", 2048)
    save_rgba(tile_cream, "icon-cream-tile-ink-2048.png")
    save_rgba(tile_cream.resize((1024, 1024), Image.LANCZOS), "icon-cream-tile-ink-1024.png")
    save_rgba(tile_cream.resize((512, 512), Image.LANCZOS), "icon-cream-tile-ink-512.png")
    save_rgba(tile_cream.resize((38, 38), Image.LANCZOS), "icon-cream-tile-ink-38.png")
    # ink tile, walnut cover (night / app icon)
    tile_ink = make_icon_tile(icon_w, "ink", 2048)
    save_rgba(tile_ink, "icon-ink-tile-walnut-2048.png")
    save_rgba(tile_ink.resize((1024, 1024), Image.LANCZOS), "icon-ink-tile-walnut-1024.png")
    save_rgba(tile_ink.resize((512, 512), Image.LANCZOS), "icon-ink-tile-walnut-512.png")
    save_rgba(tile_ink.resize((38, 38), Image.LANCZOS), "icon-ink-tile-walnut-38.png")
    if also_small:
        try:
            small_sheet(tile_cream, tile_ink, icon_w, icon_i)
        except Exception as e:
            print("small sheet failed:", e)


# ------------------------------------------------------------------ shared drawing helpers
def paste_tile_with_shadow(canvas, tile, xy, size, shadow_color=(40, 28, 16), shadow_op=0.28, blur=10, offset=(0, 6)):
    t = tile.resize((size, size), Image.LANCZOS)
    # shadow: blurred rounded rect
    m = rounded_mask(size, int(size * 0.225))
    sh = Image.new("L", canvas.size, 0)
    sh.paste(m.point(lambda v: int(v * shadow_op)), (xy[0] + offset[0], xy[1] + offset[1]))
    sh = sh.filter(ImageFilter.GaussianBlur(blur))
    layer = Image.new("RGBA", canvas.size, shadow_color + (0,))
    layer.putalpha(sh)
    canvas.alpha_composite(layer)
    canvas.alpha_composite(t, dest=xy)


def paste_rgba(canvas, img, xy):
    canvas.alpha_composite(img, dest=xy)


def wrap(draw, text, fnt, max_w):
    words = text.split()
    lines, cur = [], ""
    for wd in words:
        test = (cur + " " + wd).strip()
        if draw.textlength(test, font=fnt) <= max_w:
            cur = test
        else:
            if cur:
                lines.append(cur)
            cur = wd
    if cur:
        lines.append(cur)
    return lines


def draw_text(draw, xy, text, fnt, fill, anchor="la"):
    draw.text(xy, text, font=fnt, fill=fill, anchor=anchor)


def rrect(draw, box, radius, fill=None, outline=None, width=1):
    draw.rounded_rectangle(box, radius=radius, fill=fill, outline=outline, width=width)


# ------------------------------------------------------------------ 3. small-size check
def small_sheet(tile_cream, tile_ink, icon_w, icon_i):
    W, H = 2440, 1280
    sheet = Image.new("RGBA", (W, H), (245, 239, 230, 255))
    d = ImageDraw.Draw(sheet)
    d.text((90, 62), "DENGUI  ·  D BOOK LAMP  ·  SMALL-SIZE CHECK", font=font(F_MONO, 25), fill=ORANGE)
    d.text((88, 102), "38 px: what survives.", font=font(F_SERIF, 84), fill=INK)
    d.text((90, 212), "Icon tiles and bare marks rendered at actual size, then 4× for inspection. The cream tile keeps ink-on-paper contrast; the ink tile carries the walnut lamp into dark UI.",
           font=font(F_SANS, 27), fill=(88, 80, 69))
    sections = [
        (70, "cream", (240, 231, 217), INK, (88, 80, 69), "Cream tile · ink-lacquer cover", tile_cream, icon_i,
         "Bare ink mark on cream — no tile, no shadow."),
        (1220, "ink", (15, 18, 24), (245, 239, 230), (172, 163, 150), "Ink tile · walnut cover", tile_ink, icon_w,
         "Bare walnut mark on dark — no tile, no shadow."),
    ]
    sy, sh_, sw = 300, 820, 1150
    for sx, kind, bg_fill, head_col, sub_col, title, tile, bare, bare_label in sections:
        rrect(d, [sx, sy, sx + sw, sy + sh_], 34, fill=bg_fill)
        d.text((sx + 60, sy + 50), title, font=font(F_SANS, 38), fill=head_col)
        d.text((sx + 60, sy + 106), "Actual size  →  ×4 zoom", font=font(F_MONO, 23), fill=sub_col)
        sizes = [128, 96, 64, 48, 38]
        x = sx + 84
        for s in sizes:
            paste_tile_with_shadow(sheet, tile, (x, sy + 200 + (128 - s) // 2), s,
                                   shadow_color=(0, 0, 0) if kind == "ink" else (70, 48, 26),
                                   shadow_op=0.38 if kind == "ink" else 0.24,
                                   blur=6 if s < 60 else 12, offset=(0, 4 if s < 60 else 10))
            d.text((x + s // 2, sy + 352), "%d" % s, font=font(F_MONO, 23), fill=sub_col, anchor="ma")
            x += s + (72 if s >= 60 else 46)
        zy = sy + 430
        z1 = tile.resize((38, 38), Image.LANCZOS).resize((152, 152), Image.NEAREST)
        sheet.alpha_composite(z1, dest=(sx + 84, zy))
        d.text((sx + 84 + 76, zy + 168), "tile ×4", font=font(F_MONO, 21), fill=sub_col, anchor="ma")
        z2 = bare.resize((38, 38), Image.LANCZOS).resize((152, 152), Image.NEAREST)
        sheet.alpha_composite(z2, dest=(sx + 310, zy))
        d.text((sx + 310 + 76, zy + 168), "bare mark ×4", font=font(F_MONO, 21), fill=sub_col, anchor="ma")
        if kind == "cream":
            note = "At 38 px the fan collapses into a warm radial glow. The straight spine, the two cover shoulders and the amber gutter carry the D."
        else:
            note = "On dark UI the walnut cover keeps the D outline visible; the amber gutter and bloom remain the only light source."
        nf = font(F_SANS, 24)
        for k, line in enumerate(wrap(d, note, nf, 520)):
            d.text((sx + 560, zy + 14 + k * 34), line, font=nf, fill=sub_col)
        d.text((sx + 60, sy + 690), bare_label, font=font(F_SANS, 25), fill=sub_col)
    d.text((90, H - 76), "Keep at 38 px:  (1) straight walnut/ink spine,  (2) both rounded cover shoulders,  (3) a clear amber gutter.   Drop:  individual page count, wood grain, brass pin detail.",
           font=font(F_SANS, 26), fill=(88, 80, 69))
    save_rgb(sheet, "small-size-check.png")


# ------------------------------------------------------------------ 4. angle study sheet
def paper_fraction(path):
    im = Image.open(path).convert("RGBA")
    arr = np.asarray(im).astype(np.float32) / 255.0
    H, W = arr.shape[:2]
    y, x = np.mgrid[0:H, 0:W]
    wx = (x - W / 2) / W * 2.36 + 0.42
    wz = -(y - H / 2) / H * 2.36
    bowl = (wx >= 0.032) & (((wx - 0.032) ** 2 + wz ** 2) <= 1.03 ** 2)
    lum = arr[..., :3].max(-1)
    paper = bowl & (lum > 0.58) & (arr[..., 3] > 0.5)
    return float(paper.sum()) / float(bowl.sum())


def angle_sheet():
    M, GAP, PANEL = 84, 28, 536
    COLS = len(ANGLES)
    W = 2 * M + COLS * PANEL + (COLS - 1) * GAP
    H = 1730
    sheet = Image.new("RGBA", (W, H), (245, 239, 230, 255))
    d = ImageDraw.Draw(sheet)
    d.text((M, 64), "DENGUI  ·  3D MARK STUDY  ·  FAN SWEEP", font=font(F_MONO, 26), fill=ORANGE)
    d.text((M - 6, 104), "Six openings of one D.", font=font(F_SERIF, 88), fill=INK)
    d.text((M, 222), "Letter-D folding book lamp · ink-lacquer D cover · 11 broad paper leaves · each panel is the mark fit to a 1:1 icon frame (90% height).",
           font=font(F_SANS, 29), fill=(88, 80, 69))
    y0 = 290
    for i, ang in enumerate(ANGLES):
        x0 = M + i * (PANEL + GAP)
        # card
        card = radial_bg((PANEL, PANEL), (0.5, 0.45), (253, 249, 243), (240, 232, 220), 1.35, 0.85).convert("RGBA")
        plate = load_work("final_study_ink_%03d.png" % ang)
        if plate is not None:
            # soft shadow inside card for a little lift
            card = card.copy()
            add_shadow(card, plate.resize((PANEL, PANEL), Image.LANCZOS), (4, 14), 14, (92, 64, 36), 0.20)
            card.alpha_composite(plate.resize((PANEL, PANEL), Image.LANCZOS))
        mask = rounded_mask(PANEL, 22)
        card.putalpha(mask)
        # drop shadow for card
        sh = Image.new("L", sheet.size, 0)
        sh.paste(mask.point(lambda v: int(v * 0.18)), (x0 + 2, y0 + 10))
        sh = sh.filter(ImageFilter.GaussianBlur(14))
        layer = Image.new("RGBA", sheet.size, (74, 50, 26, 0))
        layer.putalpha(sh)
        sheet.alpha_composite(layer)
        sheet.alpha_composite(card, dest=(x0, y0))
        if ang == 150:
            rrect(d, [x0 + 20, y0 + 20, x0 + 208, y0 + 62], 21, fill=hexc(ORANGE))
            d.text((x0 + 114, y0 + 41), "RECOMMENDED", font=font(F_MONO, 20), fill=(255, 246, 233), anchor="mm")
        elif ang == 140:
            rrect(d, [x0 + 20, y0 + 20, x0 + 190, y0 + 60], 20, fill=(245, 236, 222))
            d.text((x0 + 105, y0 + 40), "RUNNER-UP", font=font(F_MONO, 19), fill=(120, 105, 86), anchor="mm")
        # angle label
        ly = y0 + PANEL + 26
        d.text((x0 + 2, ly), "%d°" % ang, font=font(F_SERIF, 62), fill=INK)
        d.text((x0 + 118, ly + 30), "sweep", font=font(F_MONO, 24), fill=(130, 118, 100))
        try:
            frac = paper_fraction(os.path.join(WORK, "final_study_ink_%03d.png" % ang))
            ftxt = "paper fills %d%% of bowl" % round(frac * 100)
        except Exception:
            ftxt = ""
        d.text((x0 + 2, ly + 74), ftxt, font=font(F_MONO, 21), fill=(140, 126, 106))
        # note
        ny = ly + 108
        nf = font(F_SANS, 24)
        for k, line in enumerate(wrap(d, NOTES[ang], nf, PANEL - 6)):
            d.text((x0 + 2, ny + k * 33), line, font=nf, fill=(72, 66, 58))
        # 38px check
        cy = ny + 33 * 3 + 34
        d.text((x0 + 2, cy + 24), "38 px", font=font(F_MONO, 22), fill=(130, 118, 100))
        # local cream tile from this study plate
        tile = make_icon_tile(plate, "cream", 512) if plate is not None else None
        if tile is not None:
            small = tile.resize((38, 38), Image.LANCZOS)
            # light swatch
            rrect(d, [x0 + 92, cy, x0 + 168, cy + 76], 14, fill=(249, 244, 235), outline=(225, 214, 198), width=1)
            sheet.alpha_composite(small, dest=(x0 + 111, cy + 19))
            # dark swatch
            rrect(d, [x0 + 178, cy, x0 + 254, cy + 76], 14, fill=(16, 19, 25))
            sheet.alpha_composite(small, dest=(x0 + 197, cy + 19))
            d.text((x0 + 92, cy + 92), "38 px tile · light / dark", font=font(F_MONO, 18), fill=(140, 126, 106))
            # x4 nearest zoom of the tile
            big = small.resize((152, 152), Image.NEAREST)
            sheet.alpha_composite(big, dest=(x0 + PANEL - 152, cy))
            d.text((x0 + PANEL - 76, cy + 168), "×4", font=font(F_MONO, 20), fill=(140, 126, 106), anchor="ma")
    # footer band
    fy = 1370
    fx0, fx1 = M, W - M
    rrect(d, [fx0, fy, fx1, fy + 300], 28, fill=(20, 22, 27))
    d.text((fx0 + 56, fy + 44), "RECOMMENDATION", font=font(F_MONO, 24), fill=hexc(AMBER))
    d.text((fx0 + 56, fy + 86), "150°", font=font(F_SERIF, 84), fill=(251, 245, 235))
    d.text((fx0 + 292, fy + 122), "The smallest sweep that still reads as an opened book lamp.", font=font(F_SANS, 34), fill=(251, 245, 235))
    body = ("At 150° the fan fills the bowl and the 15° shoulders stay broad enough to read as a rigid D cover, not a fan. At 140° the D survives but the fan starts to feel tucked in; "
            "at 155° and 170° the shoulders thin out and the mark turns into a circular fan. 150° also matches the vector mark's 15° margins.")
    bf = font(F_SANS, 27)
    for k, line in enumerate(wrap(d, body, bf, fx1 - fx0 - 640)):
        d.text((fx0 + 56, fy + 214 + k * 36), line, font=bf, fill=(198, 189, 176))
    # small final tiles on the right of the band
    try:
        tile_i = Image.open(os.path.join(OUT, "icon-cream-tile-ink-1024.png")).convert("RGBA")
        tile_w = Image.open(os.path.join(OUT, "icon-ink-tile-walnut-1024.png")).convert("RGBA")
        tx = fx1 - 620
        sheet.alpha_composite(tile_i.resize((176, 176), Image.LANCZOS), dest=(tx, fy + 62))
        sheet.alpha_composite(tile_w.resize((176, 176), Image.LANCZOS), dest=(tx + 202, fy + 62))
        d.text((tx + 88, fy + 252), "ink / cream", font=font(F_MONO, 20), fill=(168, 160, 148), anchor="ma")
        d.text((tx + 290, fy + 252), "walnut / ink", font=font(F_MONO, 20), fill=(168, 160, 148), anchor="ma")
    except Exception as e:
        print("footer tiles skipped", e)
    save_rgb(sheet, "angle-study-sheet.png")


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "all"
    if cmd in ("logos", "all"):
        do_logos()
    if cmd in ("icons", "all"):
        do_icons()
    if cmd in ("sheet", "all"):
        angle_sheet()
    if cmd in ("small", "all"):
        # build tiles at 1024 if present
        try:
            tc = Image.open(os.path.join(OUT, "icon-cream-tile-ink-1024.png")).convert("RGBA")
            tw = Image.open(os.path.join(OUT, "icon-ink-tile-walnut-1024.png")).convert("RGBA")
            iw = Image.open(os.path.join(OUT, "icon-mark-walnut-transparent-1024.png")).convert("RGBA")
            ii = Image.open(os.path.join(OUT, "icon-mark-ink-transparent-1024.png")).convert("RGBA")
            small_sheet(tc, tw, iw, ii)
        except Exception as e:
            print("small skipped:", e)
