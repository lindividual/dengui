#!/usr/bin/env python3
"""Build mockup/header-compare.png from the four header mockup screenshots."""
import os, subprocess
from PIL import Image
ROOT='branding/wordmark'; MOCK=f'{ROOT}/mockup'; TMP=f'{ROOT}/analysis/tmp/compare'
CHROME='/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
os.makedirs(TMP, exist_ok=True)

for theme in ('light','dark'):
    for case in ('lower','mixed'):
        src=f'{MOCK}/header-{theme}-{case}.png'
        if not os.path.exists(src):
            continue
        im=Image.open(src).convert('RGB')
        crop=im.crop((0,0,im.width,730))
        crop.save(f'{TMP}/crop-{theme}-{case}.png')
        crop.save(f'{MOCK}/_crop-{theme}-{case}.png')

html='''<!doctype html><html><head><meta charset="utf-8"><style>
*{box-sizing:border-box}body{margin:0;background:#FAF9F6;font-family:Inter,-apple-system,"PingFang SC",sans-serif;color:#14263B;padding:36px 36px 30px}
h1{font-family:'Iowan Old Style',Georgia,serif;font-size:34px;margin:0 0 4px;letter-spacing:-.02em}
p.sub{font-size:13px;color:#6C6454;margin:0 0 24px;max-width:1260px;line-height:1.6}
.row{display:grid;grid-template-columns:1fr 1fr;gap:22px;margin-bottom:26px}
.cell .lab{font-size:10.5px;letter-spacing:.13em;text-transform:uppercase;color:#8C8676;margin-bottom:8px;display:flex;justify-content:space-between}
.cell .lab b{color:#14263B;font-weight:650}
.cell img{display:block;width:100%;height:auto;border:1px solid #E0D8C8;border-radius:12px}
.note{font-size:12px;color:#8C8676;border-top:1px solid #E7E2D8;padding-top:14px;line-height:1.6}
</style></head><body>
<h1>Header comparison — S1 opened-book mark, same 38 px height</h1>
<p class="sub">Real site header over the day.png / night.png hero. Lockup height 38 px (S1 book mark ≈ 32 px, wordmark em ≈ 34 px). Same mark slot, same wordmark; only casing and the alternate’s vermilion “UI” differ. The old flat D is not used here — it is the micro/favicon only.</p>
<div class="row">
  <div class="cell"><div class="lab"><span>Primary</span><b>lowercase · dengui · light</b></div><img src="_crop-light-lower.png"></div>
  <div class="cell"><div class="lab"><span>Alternate</span><b>DengUI · light</b></div><img src="_crop-light-mixed.png"></div>
</div>
<div class="row">
  <div class="cell"><div class="lab"><span>Primary</span><b>lowercase · dengui · night</b></div><img src="_crop-dark-lower.png"></div>
  <div class="cell"><div class="lab"><span>Alternate</span><b>DengUI · night</b></div><img src="_crop-dark-mixed.png"></div>
</div>
<div class="note">Recommendation: lowercase “dengui” — it matches every existing surface (header, README, footer, page title) and keeps the single amber diamond tittle as the wordmark’s only colour accent. “DengUI” is complete and usable as a secondary casing but needs a global copy change and adds the vermilion accent. Primary mark: S1 opened D book (7 D-card leaves, vertical spine, 100° fan); micro/favicon: the old flat D tile.</div>
</body></html>'''
open(f'{MOCK}/_compare.html','w').write(html)

out=f'{MOCK}/header-compare.png'
cmd=[CHROME,'--headless=new','--disable-gpu','--hide-scrollbars','--no-sandbox','--force-device-scale-factor=2',
     '--window-size=1440,980',f'--screenshot={os.path.abspath(out)}','file://'+os.path.abspath(f'{MOCK}/_compare.html')]
subprocess.run(cmd, capture_output=True, text=True)
# trim bottom whitespace
im=Image.open(out).convert('RGB'); w,h=im.size; px=im.load(); bg=px[5,h-5]
last=h-1
for y in range(h-1,0,-2):
    if any(sum(abs(px[x,y][i]-bg[i]) for i in range(3))>10 for x in range(0,w,23)):
        last=min(h,y+36); break
im.crop((0,0,w,last)).save(out, optimize=True)
print('header-compare', im.crop((0,0,w,last)).size)
