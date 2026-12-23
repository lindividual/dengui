#!/usr/bin/env python3
"""DengUI final mark assets: day mark, night mark, favicon/app icon."""
import math, os

ROOT = '/Users/haolin/Documents/dengui/branding/mark'
os.makedirs(os.path.join(ROOT, 'src'), exist_ok=True)
os.makedirs(os.path.join(ROOT, 'exports'), exist_ok=True)

PIVOT_X, PIVOT_Y = 196, 256
R = 196
SPINE_X = 126
SPINE_W = 70
Y0, Y1 = 60, 452
INK = '#14263B'
INK_DEEP = '#0A1522'
PAPER = '#F7E7C7'
PAPER_LIGHT = '#FFF8E9'
AMBER = '#FFB23E'

def pol(r, deg, cx=PIVOT_X, cy=PIVOT_Y):
    a = math.radians(deg)
    return (cx + r*math.cos(a), cy + r*math.sin(a))
def fmt(p): return f'{p[0]:.2f} {p[1]:.2f}'

def d_path():
    rx = 20
    return (f'M {SPINE_X+rx} {Y0} H {PIVOT_X} A {R} {R} 0 0 1 {PIVOT_X} {Y1} '
            f'H {SPINE_X+rx} A {rx} {rx} 0 0 1 {SPINE_X} {Y1-rx} V {Y0+rx} '
            f'A {rx} {rx} 0 0 1 {SPINE_X+rx} {Y0} Z')

def blade(a0, a1, r_in, r_out, ext, corner=18.0):
    dth = math.degrees(corner / r_out)
    dth = min(dth, (a1-a0)*0.34)
    p_in0 = pol(r_in, a0 - ext)
    p_in1 = pol(r_in, a1 + ext)
    p_o0 = pol(r_out, a0)
    p_o1 = pol(r_out, a1)
    q0 = pol(r_out, a0 + dth)
    q1 = pol(r_out, a1 - dth)
    r_mid = (r_in + r_out) * 0.55
    c0 = pol(r_mid, a0 - ext * 0.55)
    c1 = pol(r_mid, a1 + ext * 0.55)
    return (f'M {fmt(p_in0)} Q {fmt(c0)} {fmt(p_o0)} '
            f'Q {fmt(p_o0)} {fmt(q0)} A {r_out} {r_out} 0 0 1 {fmt(q1)} '
            f'Q {fmt(p_o1)} {fmt(p_o1)} {fmt(p_o1)} '
            f'Q {fmt(c1)} {fmt(p_in1)} A {r_in} {r_in} 0 0 0 {fmt(p_in0)} Z')

# page geometry: 6 pages, 150 degree fan, 5 gaps, rounded outer corners
N = 6
SWEEP = 150.0
GAP = 5.5
R_IN = 28.0
R_OUT = 178.0
CORNER = 18.0
TAPER = 0.6
START = -90 + (180 - SWEEP)/2
SPAN = (SWEEP - GAP*(N-1)) / N
PAGE_RANGES = [(START + i*(SPAN + GAP), START + i*(SPAN + GAP) + SPAN) for i in range(N)]
GAP_CENTERS = [PAGE_RANGES[i][1] + GAP/2 for i in range(N-1)]

def day_defs():
    return f'''<defs>
  <radialGradient id="dgm-inner" cx="196" cy="256" r="165" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#FFB23E" stop-opacity="0.44"/>
    <stop offset="0.52" stop-color="#FF9D2E" stop-opacity="0.10"/>
    <stop offset="1" stop-color="#FFB23E" stop-opacity="0"/>
  </radialGradient>
  <radialGradient id="dgm-hinge" cx="191" cy="248" r="28" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#FFF9E4"/>
    <stop offset="0.46" stop-color="#FFD273"/>
    <stop offset="1" stop-color="#FFB23E"/>
  </radialGradient>
  <linearGradient id="dgm-leaf-a" x1="196" y1="256" x2="356" y2="256" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#FFCB70"/>
    <stop offset="0.30" stop-color="#F8DCA0"/>
    <stop offset="0.70" stop-color="#F8E9C9"/>
    <stop offset="1" stop-color="#FFF8E9"/>
  </linearGradient>
  <linearGradient id="dgm-leaf-b" x1="196" y1="256" x2="356" y2="256" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#FFC05B"/>
    <stop offset="0.30" stop-color="#F3D394"/>
    <stop offset="0.70" stop-color="#F2E0BA"/>
    <stop offset="1" stop-color="#FAEED8"/>
  </linearGradient>
  <linearGradient id="dgm-spine" x1="126" y1="60" x2="196" y2="452" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#2D4866"/>
    <stop offset="0.36" stop-color="#1A3049"/>
    <stop offset="0.72" stop-color="#102238"/>
    <stop offset="1" stop-color="#07111C"/>
  </linearGradient>
  <linearGradient id="dgm-slit" x1="0" y1="0" x2="1" y2="0">
    <stop offset="0" stop-color="#FFB23E" stop-opacity="0.18"/>
    <stop offset="0.55" stop-color="#FFD581" stop-opacity="0.96"/>
    <stop offset="1" stop-color="#FFB23E" stop-opacity="0.50"/>
  </linearGradient>
</defs>'''

def night_defs():
    return f'''<defs>
  <linearGradient id="dgn-cream" x1="176" y1="60" x2="392" y2="452" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#FFF9EA"/>
    <stop offset="0.55" stop-color="#F7E7C8"/>
    <stop offset="1" stop-color="#E8CDA0"/>
  </linearGradient>
  <radialGradient id="dgn-glow" cx="196" cy="256" r="140" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#FFD37A" stop-opacity="0.80"/>
    <stop offset="0.45" stop-color="#FFB23E" stop-opacity="0.22"/>
    <stop offset="1" stop-color="#FFB23E" stop-opacity="0"/>
  </radialGradient>
  <radialGradient id="dgn-hinge" cx="191" cy="248" r="27" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#FFFBE9"/>
    <stop offset="0.45" stop-color="#FFD273"/>
    <stop offset="1" stop-color="#FFB23E"/>
  </radialGradient>
</defs>'''

def day_mark():
    pages = []
    for i, (a0, a1) in enumerate(PAGE_RANGES):
        ext = GAP * TAPER
        d = blade(a0, a1, R_IN, R_OUT, ext, corner=CORNER)
        pages.append(f'<path d="{d}" fill="url(#dgm-leaf-{"a" if i%2==0 else "b"})"/>')
        edge_pts = []
        for t in (0.55, 0.78, 1.0):
            rr = R_IN + (R_OUT - R_IN)*t
            edge_pts.append(pol(rr, a1 + ext*(1-t)))
        pages.append('<path d="M ' + ' L '.join(fmt(p) for p in edge_pts) + '" fill="none" stroke="#7C441F" stroke-opacity="0.30" stroke-width="3" stroke-linecap="round"/>')
        hl = []
        for t in (0.58, 0.82, 0.98):
            rr = R_IN + (R_OUT - R_IN)*t
            hl.append(pol(rr, a0 - ext*(1-t) + 0.8))
        pages.append('<path d="M ' + ' L '.join(fmt(p) for p in hl) + '" fill="none" stroke="#FFFDF7" stroke-opacity="0.34" stroke-width="2.2" stroke-linecap="round"/>')
    d = d_path()
    spine = f'''<g>
  <rect x="{SPINE_X}" y="{Y0}" width="{SPINE_W}" height="{Y1-Y0}" rx="20" fill="url(#dgm-spine)"/>
  <rect x="{SPINE_X+5}" y="{Y0+7}" width="{SPINE_W-10}" height="{Y1-Y0-14}" rx="15" fill="none" stroke="#FFFFFF" stroke-opacity="0.10" stroke-width="1.5"/>
  <rect x="{SPINE_X+14}" y="{Y0+24}" width="2.2" height="{Y1-Y0-48}" rx="1.1" fill="#FFFFFF" opacity="0.10"/>
  <rect x="{PIVOT_X-7}" y="{Y0+16}" width="6" height="{Y1-Y0-32}" rx="3" fill="url(#dgm-slit)"/>
  <circle cx="{SPINE_X+26}" cy="{Y0+38}" r="4.2" fill="#FFC15A"/>
  <circle cx="{SPINE_X+26}" cy="{Y1-38}" r="4.2" fill="#FFC15A"/>
  <path d="M {SPINE_X+26} {Y0+58} V {Y1-58}" stroke="#FFC15A" stroke-opacity="0.22" stroke-width="2.2" stroke-linecap="round"/>
</g>'''
    return f'''<g id="dengui-mark-day">
  <path d="{d}" fill="{INK}"/>
  <path d="M 196 60 A 196 196 0 0 1 196 452" fill="none" stroke="#FFD9A0" stroke-opacity="0.18" stroke-width="2"/>
  <circle cx="196" cy="256" r="118" fill="url(#dgm-inner)"/>
  <circle cx="196" cy="256" r="25" fill="url(#dgm-hinge)"/>
  {''.join(pages)}
  {spine}
</g>'''

def night_mark():
    d = d_path()
    cuts = []
    for a in GAP_CENTERS:
        r0, r1 = 28.0, R - 20.0
        hi, ho = 1.5, 2.9
        p1=pol(r0,a-hi); p2=pol(r1,a-ho); p3=pol(r1,a+ho); p4=pol(r0,a+hi)
        cuts.append(f'M {fmt(p1)} L {fmt(p2)} A {r1} {r1} 0 0 1 {fmt(p3)} L {fmt(p4)} A {r0} {r0} 0 0 0 {fmt(p1)} Z')
    return f'''<g id="dengui-mark-night">
  <path d="{d}" fill="url(#dgn-cream)"/>
  <path d="{d}" fill="none" stroke="#FFF3D7" stroke-opacity="0.72" stroke-width="2.6"/>
  <circle cx="196" cy="256" r="140" fill="url(#dgn-glow)"/>
  {''.join(f'<path d="{c}" fill="#12253A"/>' for c in cuts)}
  <path d="M 196 78 V 434" stroke="#12253A" stroke-opacity="0.50" stroke-width="4.5" fill="none"/>
  <circle cx="196" cy="256" r="22" fill="#12253A"/>
  <circle cx="196" cy="256" r="18.5" fill="url(#dgn-hinge)"/>
  <circle cx="196" cy="256" r="8.5" fill="#FFF8E7"/>
  <circle cx="152" cy="98" r="4" fill="#7A4A22" opacity="0.55"/>
  <circle cx="152" cy="414" r="4" fill="#7A4A22" opacity="0.55"/>
</g>'''

def wrap_svg(defs, body, viewbox='112 48 294 420', w=None, h=None, title='DengUI mark', extra=''):
    dims = (f' width="{w}" height="{h}"' if w else '')
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="{viewbox}"{dims} role="img" aria-label="{title}"{extra}>
<title>{title}</title>
{defs}
{body}
</svg>
'''

# ---- write marks
open(os.path.join(ROOT, 'dengui-mark.svg'), 'w').write(wrap_svg(day_defs(), day_mark(), title='DengUI mark'))
open(os.path.join(ROOT, 'dengui-mark-night.svg'), 'w').write(wrap_svg(night_defs(), night_mark(), title='DengUI night mark'))
# A padded glow version for dark hero/marketing use (day mark, on a transparent field, with halo)
glow_defs = day_defs().replace('</defs>', '<filter id="dgm-halo" x="-60%" y="-60%" width="220%" height="220%"><feGaussianBlur stdDeviation="26"/></filter></defs>')
glow_body = f'<g filter="url(#dgm-halo)" opacity="0.38"><path d="{d_path()}" fill="#FFB23E"/></g>\n' + day_mark()
open(os.path.join(ROOT, 'dengui-mark-glow.svg'), 'w').write(wrap_svg(glow_defs, glow_body, viewbox='84 20 360 476', title='DengUI mark with glow'))

# ---- favicon / app icon: ink tile + cream D with 5 ink cuts
def icon_defs(prefix='dgi'):
    return f'''<defs>
  <linearGradient id="{prefix}-tile" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0" stop-color="#1A3148"/><stop offset="0.55" stop-color="#0C1A2B"/><stop offset="1" stop-color="#070F18"/>
  </linearGradient>
  <radialGradient id="{prefix}-glow" cx="0.42" cy="0.48" r="0.55">
    <stop offset="0" stop-color="#FFB23E" stop-opacity="0.38"/><stop offset="1" stop-color="#FFB23E" stop-opacity="0"/>
  </radialGradient>
  <linearGradient id="{prefix}-cream" x1="16" y1="8" x2="48" y2="56" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="#FFF8E9"/><stop offset="0.55" stop-color="#F8E7C7"/><stop offset="1" stop-color="#EBD0A0"/>
  </linearGradient>
</defs>'''

def icon_body(rounded=True, px_round=14):
    # 64 grid, D with cream silhouette, 5 ink cuts, amber hinge
    cx, cy = 25, 32; Rr = 23; top, bottom = 9, 55; spine_x, spine_w = 12, 11
    d = (f'M {spine_x+4} {top} H {cx} A {Rr} {Rr} 0 0 1 {cx} {bottom} H {spine_x+4} '
         f'A 4 4 0 0 1 {spine_x} {bottom-4} V {top+4} A 4 4 0 0 1 {spine_x+4} {top} Z')
    cuts = []
    for ang, span, r0, r1 in [(-62,4.6,20,23),(-30,4.2,15,23),(0,4.0,13,23),(30,4.2,15,23),(62,4.6,20,23)]:
        a0=ang-span; a1=ang+span
        p1=pol(r0,a0,cx=cx,cy=cy); p2=pol(r1,a0,cx=cx,cy=cy); p3=pol(r1,a1,cx=cx,cy=cy); p4=pol(r0,a1,cx=cx,cy=cy)
        cuts.append(f'M {fmt(p1)} L {fmt(p2)} A {r1} {r1} 0 0 1 {fmt(p3)} L {fmt(p4)} A {r0} {r0} 0 0 0 {fmt(p1)} Z')
    tile = f'<rect x="0" y="0" width="64" height="64" rx="{px_round if rounded else 0}" fill="url(#dgi-tile)"/>'
    ring = '' if not rounded else f'<rect x="0.7" y="0.7" width="62.6" height="62.6" rx="{max(px_round-0.7,0)}" fill="none" stroke="#F6D596" stroke-opacity="0.22" stroke-width="1.4"/>'
    return f'''{tile}
{ring}
<circle cx="27" cy="32" r="28" fill="url(#dgi-glow)"/>
<path d="{d}" fill="url(#dgi-cream)"/>
{''.join(f'<path d="{c}" fill="#0D1B2B"/>' for c in cuts)}
<circle cx="25" cy="32" r="3.0" fill="#FFC15A"/>
<circle cx="25" cy="32" r="2.0" fill="#FFF5D6"/>'''

def icon_svg(rounded=True, prefix='dgi', title='DengUI app icon'):
    return wrap_svg(icon_defs(prefix), icon_body(rounded), viewbox='0 0 64 64', title=title)

open(os.path.join(ROOT, 'dengui-icon.svg'), 'w').write(icon_svg(True, title='DengUI icon'))
open(os.path.join(ROOT, 'dengui-icon-square.svg'), 'w').write(icon_svg(False, title='DengUI app icon'))

print('wrote marks to', ROOT)
print('page ranges:', [(round(a,2), round(b,2)) for a,b in PAGE_RANGES])
print('gap centers:', [round(c,2) for c in GAP_CENTERS])
