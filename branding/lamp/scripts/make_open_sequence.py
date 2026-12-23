"""Composite the fan-opening plates into renders/open-sequence.gif.
    python scripts/make_open_sequence.py
"""
import glob
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import compose as cp

ROOT = cp.ROOT
ANIM = os.path.join(ROOT, "work", "anim")
OUT = os.path.join(ROOT, "renders")


def frame_composite(path):
    fg = Image.open(path).convert("RGBA")
    w, h = fg.size
    bg = cp.radial_bg((w, h), (0.5, 0.43), cp.LIGHT_IN, cp.LIGHT_OUT, 1.4, 0.82).convert("RGBA")
    cp.add_shadow(bg, fg, (int(0.006 * w), int(0.014 * h)), int(0.018 * w), (86, 58, 32), 0.30)
    cp.add_shadow(bg, fg, (int(0.014 * w), int(0.036 * h)), int(0.055 * w), (118, 86, 52), 0.15)
    bg.alpha_composite(fg)
    out = bg.convert("RGB")
    glow = cp.bloom_from_rgb(fg, 0.86, int(0.025 * w), (255, 176, 104), 0.18)
    return cp.screen_rgb(out, glow)


paths = sorted(glob.glob(os.path.join(ANIM, "frame_*.png")))
print("frames:", len(paths))
if not paths:
    raise SystemExit("no animation frames")
imgs = []
for p in paths:
    im = frame_composite(p)
    im.save(p.replace("frame_", "comp_").replace(".png", ".jpg"), quality=92)
    imgs.append(im.convert("P", palette=Image.ADAPTIVE, colors=128))
gif_path = os.path.join(OUT, "open-sequence.gif")
imgs[0].save(gif_path, save_all=True, append_images=imgs[1:], duration=83, loop=0, optimize=True, disposal=2)
print("wrote", gif_path, round(os.path.getsize(gif_path) / 1e6, 2), "MB")
