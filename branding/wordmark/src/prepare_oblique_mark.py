#!/usr/bin/env python3
"""Prepare the primary book-lamp mark: normalise day/night sources, measure the solid D bbox.
Priority: env DG_MARK_DAY/DG_MARK_NIGHT > branding/explorations/perspective-v2/final/*.svg
> provisional R1 icon extracted from branding/explorations/perspective-v2/build/v2-preview.html.
"""
import os, re, json, subprocess, sys
from PIL import Image
ROOT='branding/wordmark'; OUT=f'{ROOT}/mark/oblique'; TMP=f'{ROOT}/analysis/tmp/markprep'
FINAL_DIR='branding/explorations/perspective-v2/final'
V2_PREVIEW='branding/explorations/perspective-v2/build/v2-preview.html'
CHROME='/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
os.makedirs(OUT, exist_ok=True); os.makedirs(TMP, exist_ok=True)

def provisional_r1():
    s=open(V2_PREVIEW).read()
    a=s.index('R1-d-fan'); b=s.index('R2-d-fan-ajar')
    svgs=re.findall(r'<svg[^>]*>.*?</svg>', s[a:b], re.S)
    big=[x for x in svgs if re.search(r'width="(220|230)"', x[:160])]
    light=[x for x in big if 'id="l' in x[:400]]
    night=[x for x in big if 'id="d' in x[:400]]
    if not (light and night):
        light=[big[0]]; night=[big[-1]]
    dp=f'{OUT}/provisional-s1-day.svg'; np=f'{OUT}/provisional-s1-night.svg'
    open(dp,'w').write(light[0]); open(np,'w').write(night[0])
    return {'light': dp, 'dark': np}, 'provisional'

def final_paths():
    if os.environ.get('DG_MARK_DAY') and os.environ.get('DG_MARK_NIGHT'):
        return {'light': os.environ['DG_MARK_DAY'], 'dark': os.environ['DG_MARK_NIGHT']}, 'final'
    if not os.path.isdir(FINAL_DIR): return None
    files=sorted(f for f in os.listdir(FINAL_DIR) if f.lower().endswith('.svg'))
    exact=[]
    for theme in ('day','night'):
        for f in files:
            if f.lower() in (f'mark-{theme}.svg', f'dengui-mark-{theme}.svg', f'mark-{theme}-book.svg'):
                exact.append((theme, f))
    ex=dict(exact)
    if 'day' in ex and 'night' in ex:
        return {'light': f'{FINAL_DIR}/{ex["day"]}', 'dark': f'{FINAL_DIR}/{ex["night"]}'}, 'final'
    cand=[f for f in files if not any(k in f.lower() for k in ('icon','badge','tile','glow','micro','lockup','mock'))]
    if not cand:
        cand=files
    if not cand: return None
    def pick(keys, exclude=()):
        for f in cand:
            lf=f.lower()
            if any(k in lf for k in keys) and not any(x in lf for x in exclude):
                return f'{FINAL_DIR}/{f}'
        return None
    night=pick(['night','dark'])
    day=pick(['day','light'], exclude=['night','dark'])
    if not (day and night):
        if len(cand)==2:
            day, night = f'{FINAL_DIR}/{cand[0]}', f'{FINAL_DIR}/{cand[1]}'
        else:
            return None
    return {'light': day, 'dark': night}, 'final'

def bbox(path, thr=200):
    svg=os.path.abspath(path)
    vb=[float(v) for v in re.search(r'viewBox="([^"]+)"', open(path).read()).group(1).split()]
    # fit the SVG into a 640 square preserving its aspect (like object-fit: contain)
    w,h=vb[2],vb[3]
    scale=min(640.0/w, 640.0/h)
    dw,dh=w*scale,h*scale; ox,oy=(640-dw)/2,(640-dh)/2
    html=f'<html><body style="margin:0;background:transparent"><img src="file://{svg}" style="position:absolute;left:{ox}px;top:{oy}px;width:{dw}px;height:{dh}px"></body></html>'
    hp=f'{TMP}/bbox.html'; open(hp,'w').write(html); png=f'{TMP}/bbox.png'
    subprocess.run([CHROME,'--headless=new','--disable-gpu','--hide-scrollbars','--no-sandbox','--default-background-color=00000000','--force-device-scale-factor=1','--window-size=640,640',f'--screenshot={os.path.abspath(png)}','file://'+os.path.abspath(hp)],capture_output=True)
    im=Image.open(png).convert('RGBA'); a=im.getchannel('A')
    bb=a.point(lambda v: 255 if v>thr else 0).getbbox()
    if not bb: raise RuntimeError('empty render for '+path)
    # map pixel bbox back to svg units
    x0=vb[0]+(bb[0]-ox)/scale; y0=vb[1]+(bb[1]-oy)/scale
    x1=vb[0]+(bb[2]-ox)/scale; y1=vb[1]+(bb[3]-oy)/scale
    return [round(x0,2), round(y0,2), round(x1,2), round(y1,2)], vb

def main():
    fp=final_paths()
    paths, kind = fp if fp else provisional_r1()
    meta={'kind': kind, 'sources': {}}
    bj=f'{FINAL_DIR}/bbox.json'
    if kind == 'final' and os.path.exists(bj):
        b=json.load(open(bj)); sb=b.get('solidBBox')
        if sb:
            for theme in ('light','dark'):
                p=os.path.abspath(paths[theme])
                meta['sources'][theme]={'path': p, 'file': os.path.basename(p), 'bbox': [sb['x0'], sb['y0'], sb['x1'], sb['y1']], 'viewBox': [0,0,64,64]}
                print(theme, os.path.basename(p), 'bbox', meta['sources'][theme]['bbox'], 'w/h', round(sb['w']/sb['h'],3))
            meta['bboxSource']=bj; meta['bboxThresholdAlpha']=None
            open(f'{OUT}/sources.json','w').write(json.dumps(meta, indent=2)+'\n')
            print('kind:', kind)
            return
    for theme in ('light','dark'):
        p=os.path.abspath(paths[theme]); bb, vb=bbox(p)
        pad=0.5
        bboxp=[round(bb[0]-pad,2), round(bb[1]-pad,2), round(bb[2]+pad,2), round(bb[3]+pad,2)]
        meta['sources'][theme]={'path': p, 'file': os.path.basename(p), 'bbox': bboxp, 'viewBox': vb}
        print(theme, os.path.basename(p), 'bbox', bboxp, 'w/h', round((bboxp[2]-bboxp[0])/(bboxp[3]-bboxp[1]),3))
    meta['pad']=0.5; meta['bboxThresholdAlpha']=200
    open(f'{OUT}/sources.json','w').write(json.dumps(meta, indent=2)+'\n')
    print('kind:', kind)

if __name__=='__main__': main()
