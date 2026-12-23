import sys, os
sys.path.insert(0, os.path.dirname(__file__))
import study_casing as sc
from wordmark_core import *
INK=sc.INK; VERM=sc.VERM; AMBER='#B8741A'
serif=sc.serif

def lower_ink(tr):
    x=0.0; ink=[]; accent=[]; bounds=[]
    for ch,t in tr:
        d,parts,b = serif.contours(ch, x)
        if ch=='i':
            accent.append(parts[0]); ink.append(parts[1])
        else:
            ink.append(d)
        bounds.append(b); x += serif.advance(ch)+t
    return ink, accent, union(bounds)

def mixed_bold(ui_scale=0.84, ui_gap=58, ui_track=34, ui_fill=INK):
    x=0.0; ink=[]; accent=[]; bounds=[]
    for ch,t in [('D',-18),('e',-16),('n',-14),('g',0)]:
        d,_,b=serif.contours(ch,x); ink.append(d); bounds.append(b); x+=serif.advance(ch)+t
    g_right=bounds[-1][2]
    base=SERIF_SCALE*ui_scale
    ux=g_right+ui_gap-68*base
    U_d,_,U_b=serif.contours('U',ux,scale=base)
    I_d,_,I_b=serif.contours('I',U_b[2]+ui_track,scale=base)
    (ink if ui_fill==INK else accent).extend([U_d,I_d])
    bounds += [U_b,I_b]
    return ink, accent, union(bounds)

OUT='branding/wordmark/analysis/finalists'; os.makedirs(OUT,exist_ok=True)
variants=[]
for name,tr in [
    ('lower-A',[('d',-10),('e',-16),('n',-14),('g',-6),('u',-18),('i',0)]),
    ('lower-B',[('d',-8),('e',-16),('n',-12),('g',-8),('u',-16),('i',0)]),
    ('lower-C',[('d',-12),('e',-14),('n',-12),('g',-12),('u',-10),('i',0)]),
    ('lower-D',[('d',-6),('e',-14),('n',-12),('g',-6),('u',-18),('i',-4)]),
]:
    ink,acc,b=lower_ink(tr)
    sc.acc_color=AMBER
    variants.append((name, sc.svg(ink,acc,b,bg='#faf7f0')))
for name,kw,fill in [
    ('mixed-ink-84',dict(ui_scale=0.84,ui_fill=INK),AMBER),
    ('mixed-verm-84',dict(ui_scale=0.84,ui_fill=VERM),AMBER),
    ('mixed-ink-80',dict(ui_scale=0.80,ui_fill=INK),AMBER),
    ('mixed-ink-88',dict(ui_scale=0.88,ui_fill=INK),AMBER),
]:
    ink,acc,b=mixed_bold(**kw)
    # render ink + accent separately
    x0,y0,x1,y1=b; pad=24; vx0=x0-pad; vy0=y0-pad; w=x1-x0+2*pad; h=y1-y0+2*pad
    svg=f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{num(vx0)} {num(vy0)} {num(w)} {num(h)}" width="{num(w)}" height="{num(h)}"><rect x="{num(vx0)}" y="{num(vy0)}" width="{num(w)}" height="{num(h)}" fill="#faf7f0"/><path fill="{INK}" d="{" ".join(ink)}"/>'+ (f'<path fill="{fill}" d="{" ".join(acc)}"/>' if acc else '') + '</svg>'
    variants.append((name,svg))
for name,s in variants: open(f'{OUT}/{name}.svg','w').write(s)
# gallery
html='''<!doctype html><html><head><meta charset="utf-8"><style>body{margin:0;background:#faf7f0;font-family:-apple-system,sans-serif;color:#5b5145}.g{display:grid;grid-template-columns:1fr;gap:12px;padding:20px}.c{background:#fffdf8;border:1px solid #e7dfd2;border-radius:12px;padding:10px 16px}.l{font-size:11px;color:#8a7b67;margin-bottom:4px}.c img{width:100%;display:block}</style></head><body><div class="g">'''
for name,_ in variants:
    html+=f'<div class="c"><div class="l">{name}</div><img src="{name}.svg"></div>'
html+='</div></body></html>'
open(f'{OUT}/gallery.html','w').write(html)
# small strip
h='''<!doctype html><html><head><meta charset="utf-8"><style>body{margin:0;background:#faf7f0;font-family:-apple-system,sans-serif;color:#5b5145}.row{display:flex;align-items:center;gap:30px;padding:8px 22px;border-bottom:1px solid #ece4d6}.n{width:130px;font-size:11px;color:#8a7b67}.z{display:flex;gap:26px;align-items:center}.z img{display:block}</style></head><body>'''
for name,_ in variants:
    h+=f'<div class="row"><div class="n">{name}</div><div class="z"><img src="{name}.svg" width="200"><img src="{name}.svg" width="120"><img src="{name}.svg" width="90"><img src="{name}.svg" width="64"></div></div>'
h+='</body></html>'
open(f'{OUT}/small.html','w').write(h)
print([v[0] for v in variants])
