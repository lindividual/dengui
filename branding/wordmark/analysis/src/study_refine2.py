import sys, os
sys.path.insert(0, os.path.dirname(__file__))
import study_casing as sc
from study_refine import crescent, OUT as _o
from wordmark_core import *
INK=sc.INK; VERM=sc.VERM; AMBER=sc.AMBER
serif, serif_roman, sans = sc.serif, sc.serif_roman, sc.sans

def mixed2(name, ui_serif=True, ui_fill=INK, cres_thick=0.65, ui_serif_scale=0.90, ui_track=40, bold_ui=False):
    x=0.0; ink=[]; accent=[]; bounds=[]
    D_d,_,D_b = serif.contours('D', x); ink.append(D_d); bounds.append(D_b)
    x += serif.advance('D') - 18
    for ch,tr in [('e',-16),('n',-14),('g',0)]:
        d,_,b = serif.contours(ch, x); ink.append(d); bounds.append(b); x += serif.advance(ch)+tr
    g_right = bounds[-1][2]
    if ui_serif:
        face = serif if bold_ui else serif_roman
        base_scale = SERIF_SCALE*ui_serif_scale
        ux = g_right + 62 - 82*base_scale
        U_d,_,U_b = face.contours('U', ux, scale=base_scale)
        I_d,_,I_b = face.contours('I', U_b[2] + ui_track, scale=base_scale)
        (ink if ui_fill==INK else accent).extend([U_d, I_d])
        bounds += [U_b, I_b]
    else:
        ux = g_right + 62 - 72*sans.scale
        U_d,_,U_b = sans.contours('U', ux)
        i_left = U_b[2] + 46
        stem_w = 126*sans.scale
        i_top = BASELINE - 708*sans.scale
        I_d = f'M {num(i_left)} {num(i_top)} H {num(i_left+stem_w)} V {num(BASELINE)} H {num(i_left)} Z'
        (ink if ui_fill==INK else accent).extend([U_d, I_d])
        bounds += [U_b, (i_left,i_top,i_left+stem_w,BASELINE)]
    if cres_thick>0:
        accent.append(crescent(0.0, cres_thick))
    return name, ink, accent, union(bounds)

OUT='branding/wordmark/analysis/refine2'; os.makedirs(OUT, exist_ok=True)
variants=[]
for name, kw, crescol in [
    ('a-serifUI-ink-cres', dict(ui_fill=INK, cres_thick=0.65), AMBER),
    ('b-serifUI-verm-cres', dict(ui_fill=VERM, cres_thick=0.65), AMBER),
    ('c-serifUI-verm-nocres', dict(ui_fill=VERM, cres_thick=0.0), AMBER),
    ('d-serifUI-boldcaps-ink-cres', dict(ui_fill=INK, cres_thick=0.65, bold_ui=True, ui_serif_scale=0.82, ui_track=34), AMBER),
    ('e-serifUI-darkink-verm-nocres', dict(ui_fill=VERM, cres_thick=0.0, ui_serif_scale=0.94, ui_track=44), AMBER),
]:
    name, ink, accent, b = mixed2(name, **kw)
    sc.acc_color = crescol
    # accent may contain UI (vermilion) and crescent: separate colors
    svg_parts=[]
    if accent:
        # split: UI contour vs crescent; crescent is always last if present
        ui_parts = accent[:-1] if kw['cres_thick']>0 else accent
        if ui_parts:
            svg_parts.append(f'<path fill="{VERM}" d="{" ".join(ui_parts)}"/>')
        if kw['cres_thick']>0:
            svg_parts.append(f'<path fill="{AMBER}" d="{accent[-1]}"/>')
    x0,y0,x1,y1=b; pad=24
    vx0=x0-pad; vy0=y0-pad; w=x1-x0+2*pad; h=y1-y0+2*pad
    svg=f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{num(vx0)} {num(vy0)} {num(w)} {num(h)}" width="{num(w)}" height="{num(h)}">'
    svg+=f'<rect x="{num(vx0)}" y="{num(vy0)}" width="{num(w)}" height="{num(h)}" fill="#faf7f0"/>'
    svg+=f'<path fill="{INK}" d="{" ".join(ink)}"/>'
    svg+=''.join(svg_parts)+'</svg>'
    open(f'{OUT}/{name}.svg','w').write(svg); variants.append(name)
# add lowercase and sans from refine
for f in ['g-lower-amber-diamond','i-lower-amber-spark','f-sansUI-ink-cres065']:
    import shutil
    shutil.copy(f'branding/wordmark/analysis/refine/{f}.svg', f'{OUT}/{f}.svg'); variants.append(f)
print(variants)
