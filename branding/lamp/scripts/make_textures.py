"""Generate tileable walnut + cream paper textures for the DengUI D book lamp.
Run with the bundled Python (Pillow + numpy):
  python make_textures.py
"""
import os
import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(HERE), "textures")
os.makedirs(OUT, exist_ok=True)
S = 1024


def pnoise(shape, rx, ry, rng):
    """Periodic (tileable) bilinear value noise on an (H, W) grid."""
    H, W = shape
    rx = max(1, int(rx)); ry = max(1, int(ry))
    grid = rng.random((ry, rx))
    gy = np.linspace(0, ry, H, endpoint=False)
    gx = np.linspace(0, rx, W, endpoint=False)
    y0 = np.floor(gy).astype(int); x0 = np.floor(gx).astype(int)
    fy = (gy - y0)[:, None]; fx = (gx - x0)[None, :]
    fy = fy * fy * (3 - 2 * fy); fx = fx * fx * (3 - 2 * fx)
    y1 = (y0 + 1) % ry; x1 = (x0 + 1) % rx
    a = grid[y0][:, x0]; b = grid[y0][:, x1]
    c = grid[y1][:, x0]; d = grid[y1][:, x1]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def pfbm(shape, rx, ry, octaves=4, rng=None, gain=0.5):
    out = np.zeros(shape); amp = 1.0; total = 0.0
    for o in range(octaves):
        out += amp * pnoise(shape, rx * 2 ** o, ry * 2 ** o, rng)
        total += amp; amp *= gain
    return out / total


def lerp_color(t, dark, light):
    t = np.clip(t, 0, 1)[..., None]
    return np.array(dark, float) * (1 - t) + np.array(light, float) * t


# ---------------------------------------------------------------- wood
rng = np.random.default_rng(20261223)
shape = (S, S)
Y, X = np.mgrid[0:S, 0:S] / S
# slow warp of the grain lines (periodic in Y)
warp = 0.55 * np.sin(2 * np.pi * (Y * 1.0 + 0.30 * np.sin(2 * np.pi * X)))
warp += 0.30 * np.sin(2 * np.pi * (Y * 2.0 + 0.65 + 0.20 * np.cos(2 * np.pi * X * 2)))
# grain bands across X, warped along Y
stripes = (0.55 * np.sin(2 * np.pi * (X * 4.0 + 0.85 * warp))
           + 0.24 * np.sin(2 * np.pi * (X * 7.0 - 0.55 * warp) + 1.3)
           + 0.12 * np.sin(2 * np.pi * (X * 13.0 + 0.35 * warp) + 0.4)
           + 0.06 * np.sin(2 * np.pi * (X * 23.0 + 0.2 * warp) + 2.1))
bands = pfbm(shape, 8, 2, 4, rng) - 0.5          # long gentle tonal bands
fibers = pfbm(shape, 96, 4, 3, rng) - 0.5        # fine long fibers
pores = pfbm(shape, 220, 24, 2, rng) - 0.5
t = 0.54 + 0.25 * stripes + 0.34 * bands + 0.26 * fibers + 0.07 * pores
t = np.clip(t, 0, 1)
dark = (60, 35, 20)
light = (160, 104, 60)
wood = lerp_color(t, light, dark)  # high t = darker grain
# warm sheen on the lighter figure
sheen = np.clip((t - 0.46) * 1.6, 0, 1)[..., None]
wood = wood * (1 - 0.24 * sheen) + np.array((205, 150, 96)) * (0.24 * sheen)
wood = np.clip(wood, 0, 255).astype(np.uint8)
Image.fromarray(wood, "RGB").save(os.path.join(OUT, "wood_walnut.png"))

# ---------------------------------------------------------------- paper
rng = np.random.default_rng(7)
fib_hi = pfbm(shape, 220, 220, 3, rng) - 0.5
fib_lo = pfbm(shape, 8, 8, 4, rng) - 0.5
fib_dir = pfbm(shape, 160, 50, 3, rng) - 0.5
grain = 0.55 * fib_hi + 0.30 * fib_dir + 0.60 * fib_lo
base = np.array((245, 231, 204), float)
paper = base[None, None, :] + grain[..., None] * np.array((24, 22, 17))[None, None, :]
# warm transmitted-light tint near the gutter (U = x -> 0)
warm = np.clip((0.50 - X) / 0.50, 0, 1) ** 1.5
paper = paper * (1 - 0.75 * warm[..., None]) + np.array((255, 213, 158))[None, None, :] * (0.75 * warm[..., None])
# slight darkening toward the page side edges (V edges) and the tip (U=1)
edge = np.clip(np.minimum(Y, 1 - Y) / 0.035, 0, 1)
paper *= (0.92 + 0.08 * edge)[..., None]
tip = np.clip((X - 0.93) / 0.07, 0, 1)
paper *= (1 - 0.07 * tip)[..., None]
# tiny speckles
speck = (rng.random(shape) > 0.9975).astype(float)
speck = np.asarray(Image.fromarray((speck * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6)), float) / 255
paper *= (1 - 0.24 * np.clip(speck * 2.5, 0, 1))[..., None]
paper = np.clip(paper, 0, 255).astype(np.uint8)
Image.fromarray(paper, "RGB").save(os.path.join(OUT, "paper_cream.png"))

# emission map: warm amber glow strongest at the gutter (U=0), fading by U~0.80
fall = np.clip((0.78 - X) / 0.78, 0, 1) ** 1.75
core = np.clip((0.26 - X) / 0.26, 0, 1)
emit_rgb = np.zeros(shape + (3,))
emit_rgb[..., 0] = 1.0
emit_rgb[..., 1] = 0.40 + 0.10 * (1 - core)
emit_rgb[..., 2] = 0.08 + 0.10 * (1 - core)
noise = pfbm(shape, 9, 9, 3, rng) - 0.5
inten = fall * (0.80 + 0.28 * noise)
inten = np.clip(inten, 0, 1)
emit = np.clip(emit_rgb * inten[..., None], 0, 1)
Image.fromarray((emit * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, "paper_glow.png"))

print("wrote", OUT)
print("wood mean", wood.reshape(-1, 3).mean(0))
print("paper mean", paper.reshape(-1, 3).mean(0))
