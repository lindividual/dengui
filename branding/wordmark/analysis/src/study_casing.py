import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from wordmark_core import *
from fontTools.ttLib import TTFont

serif = Face(SERIF, SERIF_IDX, SERIF_SCALE)
serif_roman = Face(SERIF, 0, SERIF_SCALE)
sans = Face(SANS, SANS_IDX, SANS_SCALE)

INK='#15202e'; VERM='#c8421c'; AMBER='#c47a17'; AMBER_LIGHT='#f1b64c'

def crescent_contour(dx, thickness=1.0):
    """Amber ember arc inside the D counter (Iowan font units -> design)."""
    # outer from T to B, inner back, in font units around the D counter
    cx0, cx1 = 640, 1230
    cy = 714; half = 480
    # thickness control: inner right x
    inner_x = 1230 - 140*thickness
    top = cy + half; bot = cy - half
    pts = [
        ('M', cx0, top),
        ('C', 900, top, 1230, 1020, 1230, cy),
        ('C', 1230, 408, 900, bot, cx0, bot),
        ('C', 870, bot+50, inner_x, 474, inner_x, cy),
        ('C', inner_x, 954, 870, top-50, cx0, top),
        ('Z',),
    ]
    out=[]
    for p in pts:
        if p[0]=='Z': out.append('Z')
        else:
            out.append(p[0]+' '.join(num((dx + v*SERIF_SCALE) if i%2==0 else (BASELINE - v*SERIF_SCALE)) for i,v in enumerate(p[1:])))
    return ' '.join(out)

def compose_mixed(ui='sans', ui_fill=INK, cres=True, ui_scale=0.86, d_track=-18, ui_gap=62, ui_track=46, ui_serif_scale=0.90, ui_serif_track=0, ui_track_after_u=None):
    x=0.0
    ink=[]; accent=[]; bounds=[]
    D_d, D_parts, D_b = serif.contours('D', x)
    ink.append(D_d); bounds.append(D_b); D_x = x
    d_right = D_b[2]
    x += serif.advance('D') + d_track
    for ch,tr in [('e',-16),('n',-14),('g',0)]:
        d,parts,b = serif.contours(ch, x)
        ink.append(d); bounds.append(b); x += serif.advance(ch) + tr
    g_right = bounds[-1][2]
    # UI
    if ui=='sans':
        ux = g_right + ui_gap - 72*sans.scale
        sc = ui_scale/0.86 * SANS_SCALE
        D_d2, U_parts, U_b = sans.contours('U', ux, scale=sc)
        ub = U_b
        # I is a plain stem at x = U right + gap; equal cap height, stem width from Avenir I
        i_left = U_b[2] + ui_track
        stem_w = 126*sans.scale*(ui_scale/0.86)
        i_top = BASELINE - 708*sans.scale*(ui_scale/0.86)
        i_b = (i_left, i_top, i_left+stem_w, BASELINE)
        i_path = f'M {num(i_left)} {num(i_top)} H {num(i_left+stem_w)} V {num(BASELINE)} H {num(i_left)} Z'
        acc = []
        if ui_fill==INK:
            ink += [D_d2, i_path]
        else:
            accent += [D_d2, i_path]
        bounds += [U_b, i_b]
    elif ui=='serif':
        # Iowan Roman caps, tracked, scaled so cap height reads as suffix
        base_scale = SERIF_SCALE*ui_serif_scale
        ux = g_right + ui_gap - 82*base_scale
        D_d2, U_parts, U_b = serif_roman.contours('U', ux, scale=base_scale)
        ix = U_b[2] + ui_track
        I_d, I_parts, I_b = serif_roman.contours('I', ix, scale=base_scale)
        if ui_fill==INK: ink += [D_d2, I_d]
        else: accent += [D_d2, I_d]
        bounds += [U_b, I_b]
    if cres:
        accent.append(crescent_contour(D_x))
    return ink, accent, union(bounds)

def compose_lower(tittle_fill=AMBER, tittle_scale=1.0, tracking=None, weight='bold', tittle_override=None):
    face = serif if weight=='bold' else serif_roman
    tracking = tracking or [('d',-12),('e',-14),('n',-12),('g',-12),('u',-10),('i',0)]
    x=0.0; ink=[]; accent=[]; bounds=[]
    for ch,tr in tracking:
        d,parts,b = face.contours(ch, x)
        if ch=='i':
            # contour 0 = tittle, contour 1 = stem
            is_tittle = parts[0]
            if tittle_fill:
                accent.append(is_tittle)
                ink.append(parts[1])
            else:
                ink.append(d)
        else:
            ink.append(d)
        bounds.append(b)
        x += face.advance(ch) + tr
    if tittle_override:
        accent.append(tittle_override(face, x))
    return ink, accent, union(bounds)

def svg(ink, accent, bounds, pad=24, bg=None, extra=''):
    x0,y0,x1,y1 = bounds
    vx0=x0-pad; vy0=y0-pad; w=(x1-x0)+2*pad; h=(y1-y0)+2*pad
    out=[f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{num(vx0)} {num(vy0)} {num(w)} {num(h)}" width="{num(w)}" height="{num(h)}">']
    if bg: out.append(f'<rect x="{num(vx0)}" y="{num(vy0)}" width="{num(w)}" height="{num(h)}" fill="{bg}"/>')
    if ink: out.append(f'<path fill="{INK}" d="{" ".join(ink)}"/>')
    if accent: out.append(f'<path fill="{acc_color}" d="{" ".join(accent)}"/>')
    out.append('</svg>')
    return '\n'.join(out)

OUT='branding/wordmark/analysis/studies'
os.makedirs(OUT, exist_ok=True)
variants=[]
# mixed studies
for name, kw, acc_color, fill in [
    ('m1-sans-ink-crescent', dict(ui='sans', ui_fill=INK, cres=True), AMBER, None),
    ('m2-sans-vermilion-crescent', dict(ui='sans', ui_fill=VERM, cres=True), AMBER, None),
    ('m3-serif-caps-ink-crescent', dict(ui='serif', ui_fill=INK, cres=True, ui_serif_scale=0.90, ui_track=40), AMBER, None),
    ('m4-serif-caps-vermilion', dict(ui='serif', ui_fill=VERM, cres=True, ui_serif_scale=0.90, ui_track=40), AMBER, None),
    ('m5-sans-ink-nocrescent', dict(ui='sans', ui_fill=INK, cres=False), AMBER, None),
    ('m6-sans-small-ink', dict(ui='sans', ui_fill=INK, cres=True, ui_scale=0.74, ui_gap=70, ui_track=42), AMBER, None),
]:
    ink, accent, b = compose_mixed(**kw)
    acc_color = acc_color
    variants.append((name, svg(ink, accent, b, bg='#faf7f0')))
# lowercase studies
for name, kw, acc_color in [
    ('l1-bold-amber-tittle', dict(tittle_fill=AMBER, weight='bold'), AMBER),
    ('l2-bold-vermilion-tittle', dict(tittle_fill=VERM, weight='bold'), VERM),
    ('l3-bold-amberlight-tittle', dict(tittle_fill=AMBER_LIGHT, weight='bold'), AMBER_LIGHT),
    ('l4-roman-amber-tittle', dict(tittle_fill=AMBER, weight='roman'), AMBER),
]:
    ink, accent, b = compose_lower(**kw)
    variants.append((name, svg(ink, accent, b, bg='#faf7f0')))
for name, s in variants:
    open(f'{OUT}/{name}.svg','w').write(s)
print('wrote',len(variants))
