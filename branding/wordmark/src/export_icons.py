#!/usr/bin/env python3
"""Rasterise the DengUI icon SVGs to PNG sizes (transparent-safe)."""
import os, subprocess
from PIL import Image
ROOT = 'branding/wordmark'
CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
TMP = f'{ROOT}/analysis/tmp/raster'
os.makedirs(TMP, exist_ok=True)

def render(svg, out, px=1024):
    html = f'<!doctype html><html><head><style>html,body{{margin:0;background:transparent}}img{{display:block;width:{px}px;height:{px}px}}</style></head><body><img src="file://{os.path.abspath(svg)}"></body></html>'
    hp = f'{TMP}/icon.html'
    open(hp, 'w').write(html)
    cmd = [CHROME, '--headless=new', '--disable-gpu', '--hide-scrollbars', '--no-sandbox',
           '--default-background-color=00000000', '--force-device-scale-factor=1',
           f'--window-size={px},{px}', f'--screenshot={os.path.abspath(out)}', 'file://' + os.path.abspath(hp)]
    subprocess.run(cmd, capture_output=True, text=True)
    assert os.path.exists(out), 'render failed ' + out

def resize(src, out, size):
    im = Image.open(src).convert('RGBA')
    im = im.resize((size, size), Image.LANCZOS)
    im.save(out, optimize=True)

base = f'{TMP}/icon_1024.png'
render(f'{ROOT}/icons/favicon.svg', base, 1024)
for s in (16, 32, 48):
    resize(base, f'{ROOT}/icons/favicon-{s}.png', s)
render(f'{ROOT}/icons/app-icon-rounded.svg', base, 1024)
for s in (1024, 512, 256, 128):
    resize(base, f'{ROOT}/icons/app-icon-rounded-{s}.png', s)
render(f'{ROOT}/icons/app-icon-square.svg', base, 1024)
resize(base, f'{ROOT}/icons/app-icon-1024.png', 1024)
resize(base, f'{ROOT}/icons/app-icon-512.png', 512)
resize(base, f'{ROOT}/icons/apple-touch-icon-180.png', 180)
resize(base, f'{ROOT}/icons/avatar-1024.png', 1024)
render(f'{ROOT}/icons/favicon.svg', base, 256)
resize(base, f'{ROOT}/icons/favicon-256.png', 256)
print('icons exported:', sorted(os.listdir(f'{ROOT}/icons')))
