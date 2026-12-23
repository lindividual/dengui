import sys, os, importlib.util
sys.path.insert(0, os.path.dirname(__file__))
import study_casing as sc
from wordmark_core import *

INK=sc.INK; VERM=sc.VERM; AMBER=sc.AMBER; AMBER_LIGHT=sc.AMBER_LIGHT
AMBER_DEEP='#b9711a'
serif, sans = sc.serif, sc.sans

def crescent(dx, thickness=0.65):
    cx0=640; cy=714; half=480; outer=1230; inner=outer-140*thickness
    top=cy+half; bot=cy-half
    pts=[('M',cx0,top),('C',900,top,outer,1020,outer,cy),('C',outer,408,900,bot,cx0,bot),
         ('C',870,bot+50,inner,474,inner,cy),('C',inner,954,870,top-50,cx0,top),('Z',)]
    out=[]
    for p in pts:
        if p[0]=='Z': out.append('Z')
        else:
            out.append(p[0]+' '.join(num((dx+v*SERIF_SCALE) if i%2==0 else (BASELINE-v*SERIF_SCALE)) for i,v in enumerate(p[1:])))
    return ' '.join(out)

def mixed(name, ui, ui_fill, cres_thick=0.0, cres_fill=AMBER, ui_serif_scale=0.90, ui_track=40):
    ink, accent, b = sc.compose_mixed(ui=ui, ui_fill=ui_fill, cres=False, ui_serif_scale=ui_serif_scale, ui_track=ui_track)
    # dx of D is 0 in compose_mixed
    if cres_thick>0:
        accent=[crescent(0.0, cres_thick)]
    else:
        accent=[]
    svg=sc.svg(ink, accent, b, bg='#faf7f0')
    globals()['sc'].acc_color = cres_fill
    svg=svg.replace('fill="'+AMBER+'"', 'fill="'+cres_fill+'"')
    return name, svg, b

def spark(cx, cy, r):
    # four-point concave spark, design coords
    k=r*0.22
    return (f'M {num(cx)} {num(cy-r)} Q {num(cx+k)} {num(cy-k)} {num(cx+r)} {num(cy)} '
            f'Q {num(cx+k)} {num(cy+k)} {num(cx)} {num(cy+r)} Q {num(cx-k)} {num(cy+k)} {num(cx-r)} {num(cy)} '
            f'Q {num(cx-k)} {num(cy-k)} {num(cx)} {num(cy-r)} Z')

def flame(cx, cy, r):
    # teardrop: tip up, round bottom, design coords
    return (f'M {num(cx+2)} {num(cy-r*1.05)} C {num(cx+r*0.32)} {num(cy-r*0.42)} {num(cx+r*0.78)} {num(cy-r*0.1)} {num(cx+r*0.78)} {num(cy+r*0.22)} '
            f'C {num(cx+r*0.78)} {num(cy+r*0.66)} {num(cx+r*0.42)} {num(cy+r*0.86)} {num(cx)} {num(cy+r*0.86)} '
            f'C {num(cx-r*0.42)} {num(cy+r*0.86)} {num(cx-r*0.78)} {num(cy+r*0.66)} {num(cx-r*0.78)} {num(cy+r*0.22)} '
            f'C {num(cx-r*0.78)} {num(cy-r*0.1)} {num(cx-r*0.32)} {num(cy-r*0.42)} {num(cx+2)} {num(cy-r*1.05)} Z')

def lower(name, weight='bold', mode='amber-diamond'):
    ink, accent, b = sc.compose_lower(tittle_fill=None, weight=weight)
    # locate i: origin x after advances
    face = serif if weight=='bold' else sc.serif_roman
    x=0.0
    for ch,tr in [('d',-12),('e',-14),('n',-12),('g',-12),('u',-10),('i',0)]:
        if ch=='i': i_x=x
        x+=face.advance(ch)+tr
    # dot bbox design: font (158..475,1200..1526)
    cx = i_x + (158+475)/2*SERIF_SCALE
    cy = BASELINE - (1200+1526)/2*SERIF_SCALE
    r = (475-158)/2*SERIF_SCALE
    col = AMBER
    if mode=='amber-diamond':
        ink2, accent2, b2 = sc.compose_lower(tittle_fill=AMBER, weight=weight)
        return name, sc.svg(ink2, accent2, b2, bg='#faf7f0'), b
    if mode=='vermilion-diamond':
        ink2, accent2, b2 = sc.compose_lower(tittle_fill=VERM, weight=weight)
        return name, sc.svg(ink2, accent2, b2, bg='#faf7f0'), b
    if mode=='spark': accent.append(spark(cx, cy, r*1.12))
    elif mode=='flame': accent.append(flame(cx, cy, r*1.0))
    elif mode=='flame-verm': accent.append(flame(cx, cy, r*1.0)); col=VERM
    svg=sc.svg(ink, accent, b, bg='#faf7f0')
    return name, svg, b

OUT='branding/wordmark/analysis/refine'; os.makedirs(OUT, exist_ok=True)
items=[]
items.append(mixed('a-serifUI-ink-cres065', 'serif', INK, 0.65))
items.append(mixed('b-serifUI-verm-cres065', 'serif', VERM, 0.65))
items.append(mixed('c-serifUI-verm-nocres', 'serif', VERM, 0.0))
items.append(mixed('d-serifUI-ink-cres08', 'serif', INK, 0.80))
items.append(mixed('e-serifUI-ink-nocres', 'serif', INK, 0.0))
items.append(mixed('f-sansUI-ink-cres065', 'sans', INK, 0.65))
items.append(lower('g-lower-amber-diamond', 'bold', 'amber-diamond'))
items.append(lower('h-lower-verm-diamond', 'bold', 'vermilion-diamond'))
items.append(lower('i-lower-amber-spark', 'bold', 'spark'))
items.append(lower('j-lower-amber-flame', 'bold', 'flame'))
items.append(lower('k-lower-amber-flame-only', 'bold', 'flame'))
for name, svg, b in items:
    open(f'{OUT}/{name}.svg','w').write(svg)
print('wrote',len(items), [i[0] for i in items])
