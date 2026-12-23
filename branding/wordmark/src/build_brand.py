#!/usr/bin/env python3
"""Build the DengUI wordmark + lockup system (all outlined SVG, no font dependency).

Mark: lead-owned branding/mark/dengui-mark.svg (day) and dengui-mark-night.svg (night),
normalised into a 64-unit-high mark slot. Wordmark: Iowan Old Style Bold outlines.
Run: PYTHONPATH=/tmp/ftlib python3 branding/wordmark/src/build_brand.py
"""
import os, sys, json, shutil, re
sys.path.insert(0, os.path.dirname(__file__))
from wordmark_core import *
import placeholder_mark as ph

ROOT = 'branding/wordmark'
WORDMARK_DIR = f'{ROOT}/wordmark'
LOCKUP_DIR = f'{ROOT}/lockup'
MARK_DIR = f'{ROOT}/mark'
ICON_DIR = f'{ROOT}/icons'
TOKEN_DIR = f'{ROOT}/tokens'
FINAL_DIR = f'{MARK_DIR}/final'
PLACEHOLDER_DIR = f'{MARK_DIR}/placeholder'
ACTIVE_DIR = f'{MARK_DIR}/active'
MODE = os.environ.get('DG_MARK', 'oblique')
SRC_JSON = f'{ROOT}/mark/oblique/sources.json'
_META = json.load(open(SRC_JSON)) if MODE == 'oblique' and os.path.exists(SRC_JSON) else None
if _META:
    MARK_INPUT = {k: _META['sources'][k]['path'] for k in ('light', 'dark')}
    MARK_BBOX = {k: _META['sources'][k]['bbox'] for k in ('light', 'dark')}
    MARK_KIND = _META.get('kind', 'oblique')
else:
    MARK_INPUT = {'light': 'branding/mark/dengui-mark.svg', 'dark': 'branding/mark/dengui-mark-night.svg'}
    MARK_BBOX = {'light': (126.0, 60.0, 392.0, 452.0), 'dark': (126.0, 60.0, 392.0, 452.0)}
    MARK_KIND = 'flat'

serif = Face(SERIF, SERIF_IDX, SERIF_SCALE)

# ---------------------------------------------------------------- palette
PALETTE = {
    'paper':      '#FAF9F6',  # page / light background (site --paper)
    'wash':       '#FBF7EF',  # hero wash (site --wash)
    'parchment':  '#F3E9D6',  # warm cards, paper surfaces
    'ink':        '#14263B',  # deep ink navy, matched to the final D mark
    'night':      '#0B111A',  # deep night background (site dark --paper)
    'night-panel':'#121B28',  # raised dark surfaces (site dark --panel)
    'cream':      '#F6EAD5',  # text / wordmark on night; matched to the night mark
    'amber':      '#F5C878',  # lamp glow, dark-mode tittle
    'honey':      '#B8741A',  # amber tittle on light paper (3.59:1)
    'vermilion':  '#C8421C',  # UI accent on light (4.69:1)
    'ember':      '#D74C20',  # site --action, big graphics only on light
    'clay':       '#B33A16',  # AA small text on light (5.64:1)
    'peach':      '#FF9A63',  # accent on night (9.06:1)
    'walnut':     '#7C441F',  # 3D model walnut cover; wood / editorial accent
    'cobalt':     '#1F51CC',  # legacy blue, optional code/info
    'green':      '#197161',  # success (site --green)
}

THEMES = {
    'light': {'ink': PALETTE['ink'], 'lower_accent': PALETTE['honey'], 'mixed_accent': PALETTE['vermilion']},
    'dark':  {'ink': PALETTE['cream'], 'lower_accent': PALETTE['amber'], 'mixed_accent': PALETTE['peach']},
    'solid': {'ink': PALETTE['ink'], 'lower_accent': PALETTE['ink'], 'mixed_accent': PALETTE['ink']},
}

# ---------------------------------------------------------------- wordmark geometry
LOWER_TRACK = [('d', -8), ('e', -16), ('n', -12), ('g', -6), ('u', -17), ('i', -2)]
MIXED_TRACK = [('D', -18), ('e', -16), ('n', -14), ('g', 0)]
MIXED_UI = dict(scale=0.84, gap=58, track=34)

def lower_shapes(theme):
    t = THEMES[theme]
    x = 0.0
    ink, accent, bounds = [], [], []
    for ch, tr in LOWER_TRACK:
        d, parts, b = serif.contours(ch, x)
        if ch == 'i':
            accent.append(parts[0])
            ink.append(parts[1])
        else:
            ink.append(d)
        bounds.append(b)
        x += serif.advance(ch) + tr
    return {'ink': ' '.join(ink), 'accent': ' '.join(accent),
            'ink_fill': t['ink'], 'accent_fill': t['lower_accent'],
            'bounds': union(bounds)}

def mixed_shapes(theme):
    t = THEMES[theme]
    x = 0.0
    ink, bounds = [], []
    for ch, tr in MIXED_TRACK:
        d, _, b = serif.contours(ch, x)
        ink.append(d); bounds.append(b)
        x += serif.advance(ch) + tr
    g_right = bounds[-1][2]
    base = SERIF_SCALE * MIXED_UI['scale']
    ux = g_right + MIXED_UI['gap'] - 68 * base
    U_d, _, U_b = serif.contours('U', ux, scale=base)
    I_d, _, I_b = serif.contours('I', U_b[2] + MIXED_UI['track'], scale=base)
    accent = [U_d, I_d]
    bounds += [U_b, I_b]
    return {'ink': ' '.join(ink), 'accent': ' '.join(accent),
            'ink_fill': t['ink'], 'accent_fill': t['mixed_accent'],
            'bounds': union(bounds)}

def wordmark_svg(case, theme, pad=26, title=None):
    sh = lower_shapes(theme) if case == 'lower' else mixed_shapes(theme)
    x0, y0, x1, y1 = sh['bounds']
    vx, vy, w, h = x0 - pad, y0 - pad, (x1 - x0) + 2 * pad, (y1 - y0) + 2 * pad
    label = title or ('dengui wordmark' if case == 'lower' else 'DengUI wordmark')
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{num(vx)} {num(vy)} {num(w)} {num(h)}" width="{num(w)}" height="{num(h)}" role="img" aria-label="{label}">']
    out.append('  <g id="wordmark">')
    out.append(f'    <path fill="{sh["ink_fill"]}" d="{sh["ink"]}"/>')
    out.append(f'    <path fill="{sh["accent_fill"]}" d="{sh["accent"]}"/>')
    out.append('  </g>')
    out.append('</svg>')
    return '\n'.join(out) + '\n', sh

# ---------------------------------------------------------------- mark layers
def svg_parts(src):
    m = re.search(r'<svg[^>]*>(.*)</svg>', src, re.S)
    inner = m.group(1)
    inner = re.sub(r'<title>.*?</title>', '', inner, flags=re.S)
    defs_m = re.search(r'<defs>.*?</defs>', inner, re.S)
    defs = defs_m.group(0) if defs_m else ''
    content = inner.replace(defs, '', 1).strip() if defs_m else inner.strip()
    return defs.strip(), content.strip()

def final_layer(kind):
    defs, content = svg_parts(open(MARK_INPUT[kind]).read())
    b = MARK_BBOX[kind]
    return {'defs': defs, 'content': content, 'x0': b[0], 'y0': b[1], 'h': b[3] - b[1], 'w': b[2] - b[0],
            'aspect': (b[2] - b[0]) / (b[3] - b[1]), 'origin': 'final'}

def placeholder_layer(kind):
    p = f'{PLACEHOLDER_DIR}/layer-{kind}.svg'
    src = open(p).read()
    defs, content = svg_parts(src)
    vb = [float(v) for v in re.search(r'viewBox="([^"]+)"', src).group(1).split()]
    return {'defs': defs, 'content': content, 'x0': vb[0], 'y0': vb[1], 'w': vb[2], 'h': vb[3],
            'aspect': vb[2] / vb[3], 'origin': 'placeholder'}

def active_layers():
    os.makedirs(ACTIVE_DIR, exist_ok=True)
    use_final = os.path.exists(MARK_INPUT['light']) and os.path.exists(MARK_INPUT['dark']) and MARK_KIND == 'final'
    layers = {}
    for kind in ('light', 'dark'):
        layers[kind] = final_layer(kind) if use_final else (placeholder_layer(kind) if MARK_KIND == 'placeholder' else final_layer(kind))
        layers[kind]['origin'] = MARK_KIND
        l = layers[kind]
        s = 64.0 / l['h']; w = l['w'] * s
        layer_svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {num(w)} 64" width="{num(w)}" height="64">\n'
                     f'{l["defs"]}\n<g transform="translate({num(-l["x0"] * s)} {num(-l["y0"] * s)}) scale({num(s)})">\n{l["content"]}\n</g>\n</svg>\n')
        open(f'{ACTIVE_DIR}/layer-{kind}.svg', 'w').write(layer_svg)
    # provenance copies (read-only copies of the lead-owned sources)
    if use_final:
        os.makedirs(FINAL_DIR, exist_ok=True)
        shutil.copyfile(MARK_INPUT['light'], f'{FINAL_DIR}/mark-day-source.svg')
        shutil.copyfile(MARK_INPUT['dark'], f'{FINAL_DIR}/mark-night-source.svg')
    return layers

# ---------------------------------------------------------------- lockups
H_MARK = 64.0
GAP = float(os.environ.get('DG_GAP', '14'))
CAP_EM = {'lower': 0.757, 'mixed': 0.7002}
H_CAP_RATIO = float(os.environ.get('DG_HCAP', '1.25'))
S_CAP_RATIO = float(os.environ.get('DG_SCAP', '1.60'))
STACK_H = 104.0

def lockup_svg(case, theme, layout='horizontal'):
    mk = LAYERS['dark'] if theme == 'dark' else LAYERS['light']
    sh = lower_shapes(theme) if case == 'lower' else mixed_shapes(theme)
    x0, y0, x1, y1 = sh['bounds']
    if layout == 'horizontal':
        H = H_MARK
        cap_ratio = H_CAP_RATIO
        s = H / (CAP_EM[case] * cap_ratio) / EM
        mark_w = H * mk['aspect']
        wm_w = (x1 - x0) * s
        ink_left = mark_w + GAP
        tx = ink_left - x0 * s
        ty = H / 2 - ((y0 + y1) / 2) * s
        bx0, by0 = 0, min(0, ty + y0 * s)
        bx1, by1 = ink_left + wm_w, max(H, ty + y1 * s)
        slot_x = 0.0
    else:
        H = STACK_H
        cap_ratio = S_CAP_RATIO
        s = H / (CAP_EM[case] * cap_ratio) / EM
        mark_w = H * mk['aspect']
        wm_w = (x1 - x0) * s
        W = max(mark_w, wm_w)
        slot_x = (W - mark_w) / 2
        tx = (W - wm_w) / 2 - x0 * s
        ty = H + 24 - y0 * s
        bx0, by0 = 0, 0
        bx1, by1 = W, ty + y1 * s
    pad = 4.0
    vx, vy = bx0 - pad, by0 - pad
    vw, vh = (bx1 - bx0) + 2 * pad, (by1 - by0) + 2 * pad
    title = ('dengui' if case == 'lower' else 'DengUI') + ' lockup'
    s_mark = H / mk['h']
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{num(vx)} {num(vy)} {num(vw)} {num(vh)}" width="{num(vw)}" height="{num(vh)}" role="img" aria-label="{title}">']
    if mk['defs']:
        out.append('  ' + mk['defs'].replace('\n', '\n  '))
    out.append(f'  <!-- mark: {mk["origin"]} {theme} mark, fitted to a {num(H)}-unit-high slot -->')
    out.append(f'  <g id="mark-slot" transform="translate({num(slot_x)} 0) scale({num(s_mark)}) translate({num(-mk["x0"])} {num(-mk["y0"])})">')
    out.append('    ' + mk['content'].replace('\n', '\n    '))
    out.append('  </g>')
    out.append('  <!-- wordmark: outlined Iowan Old Style Bold, no font dependency -->')
    out.append(f'  <g id="wordmark" transform="translate({num(tx)} {num(ty)}) scale({num(s)})">')
    out.append(f'    <path fill="{sh["ink_fill"]}" d="{sh["ink"]}"/>')
    out.append(f'    <path fill="{sh["accent_fill"]}" d="{sh["accent"]}"/>')
    out.append('  </g>')
    out.append('</svg>')
    meta = {'layout': layout, 'case': case, 'theme': theme,
            'viewBox': [round(vx, 2), round(vy, 2), round(vw, 2), round(vh, 2)],
            'mark_height': H, 'mark_content_height': mk['h'], 'mark_content_width': round(mark_w, 2),
            'em': round(EM * s, 2), 'mark_cap_ratio': cap_ratio,
            'wordmark_width': round(wm_w, 2), 'width_over_height': round(vw / vh, 3)}
    return '\n'.join(out) + '\n', meta

# ---------------------------------------------------------------- tokens
def tokens_json(metrics):
    return {
        "name": "DengUI brand tokens",
        "version": "1.0.0",
        "color": {
            "paper": {"value": PALETTE['paper'], "type": "color", "role": "page, light background"},
            "wash": {"value": PALETTE['wash'], "type": "color", "role": "hero wash, warm surfaces"},
            "parchment": {"value": PALETTE['parchment'], "type": "color", "role": "cards, paper insets"},
            "ink": {"value": PALETTE['ink'], "type": "color", "role": "primary text, cover, spine — matched to final mark"},
            "night": {"value": PALETTE['night'], "type": "color", "role": "deep night background"},
            "night-panel": {"value": PALETTE['night-panel'], "type": "color", "role": "raised dark surfaces"},
            "cream": {"value": PALETTE['cream'], "type": "color", "role": "text / wordmark on night — matched to night mark"},
            "amber": {"value": PALETTE['amber'], "type": "color", "role": "lamp glow; dark-mode tittle"},
            "honey": {"value": PALETTE['honey'], "type": "color", "role": "amber tittle on light paper; graphic accent only"},
            "vermilion": {"value": PALETTE['vermilion'], "type": "color", "role": "UI accent on light; links, emphasis"},
            "ember": {"value": PALETTE['ember'], "type": "color", "role": "site action; large graphics / buttons only on light"},
            "clay": {"value": PALETTE['clay'], "type": "color", "role": "AA small text accent on light"},
            "peach": {"value": PALETTE['peach'], "type": "color", "role": "accent on night"},
            "walnut": {"value": PALETTE['walnut'], "type": "color", "role": "3D model walnut cover; wood / editorial accent"},
            "cobalt": {"value": PALETTE['cobalt'], "type": "color", "role": "optional legacy blue; code/info"},
            "green": {"value": PALETTE['green'], "type": "color", "role": "success"},
        },
        "wordmark": {
            "lower": {"ink": PALETTE['ink'], "inkDark": PALETTE['cream'], "tittle": {"light": PALETTE['honey'], "dark": PALETTE['amber']}},
            "mixed": {"ink": PALETTE['ink'], "inkDark": PALETTE['cream'], "UI": {"light": PALETTE['vermilion'], "dark": PALETTE['peach']}},
            "sourceFace": "Iowan Old Style Bold (outlined; not required at runtime)",
            "tittle": "Iowan's diamond tittle, recoloured; the only colour accent on the lowercase wordmark",
        },
        "lockup": metrics['lockup'],
        "clearSpace": {"rule": "0.5 × mark height around the lockup; 0.25 × mark height is the absolute floor", "markGap": "0.22 × mark height (14 units at mark height 64)", "markToCapHeight": "1.25 horizontal / 1.60 stacked"},
        "minimumSize": {"horizontal": "120 px wide (digital) / 30 mm (print)", "stacked": "96 px wide", "wordmarkOnly": "88 px wide (solid)", "mark": "20 px; 16 px favicon uses the icon tile"},
        "header": {"markHeightPx": 32, "lockupHeightPx": 38, "wordmarkEmPx": 34, "targetWidthPx": 140, "mobileHeightPx": 33, "footerHeightPx": 30},
    }

def tokens_css():
    lines = [':root {']
    names = ['paper', 'wash', 'parchment', 'ink', 'night', 'night-panel', 'cream', 'amber', 'honey', 'vermilion',
             'ember', 'clay', 'peach', 'walnut', 'cobalt', 'green']
    for k in names:
        lines.append(f'  --dg-{k}: {PALETTE[k]};')
    lines += [
        '  --dg-font-brand: "Iowan Old Style", "Palatino Linotype", Palatino, "Book Antiqua", Georgia, serif;',
        '  --dg-font-ui: Inter, "PingFang SC", "Microsoft YaHei", "Noto Sans CJK SC", system-ui, sans-serif;',
        '  --dg-wordmark-accent: var(--dg-honey);',
        '  --dg-lockup-gap: 0.25em;',
        '}',
        '[data-dg-theme="dark"] {',
        '  --dg-wordmark-accent: var(--dg-amber);',
        '  --dg-ui-accent: var(--dg-peach);',
        '}',
    ]
    return '\n'.join(lines) + '\n'

# ---------------------------------------------------------------- main
def main():
    for d in (WORDMARK_DIR, LOCKUP_DIR, PLACEHOLDER_DIR, ACTIVE_DIR, ICON_DIR, TOKEN_DIR):
        os.makedirs(d, exist_ok=True)
    global LAYERS
    LAYERS = active_layers()
    metrics = {'wordmark': {}, 'lockup': {}, 'marks': {'layerSource': LAYERS['light']['origin'],
               'markInputs': MARK_INPUT, 'markBBox': MARK_BBOX, 'markHeightInLockup': H_MARK, 'markKind': MARK_KIND, 'mode': MODE, 'autoBBox': _META.get('bboxThresholdAlpha') if _META else None}}
    for case in ('lower', 'mixed'):
        for theme in ('light', 'dark', 'solid'):
            svg, sh = wordmark_svg(case, theme)
            name = f'wordmark-{case}-{theme}.svg'
            open(f'{WORDMARK_DIR}/{name}', 'w').write(svg)
            x0, y0, x1, y1 = sh['bounds']
            metrics['wordmark'][f'{case}-{theme}'] = {'file': f'wordmark/{name}',
                'inkBounds': [round(v, 1) for v in sh['bounds']],
                'inkHeightEm': round((y1 - y0) / EM, 3), 'inkWidthEm': round((x1 - x0) / EM, 3),
                'colors': [sh['ink_fill'], sh['accent_fill']]}
    for case in ('lower', 'mixed'):
        for theme in ('light', 'dark'):
            for layout in ('horizontal', 'stacked'):
                svg, meta = lockup_svg(case, theme, layout)
                name = f'lockup-{layout}' + ('' if case == 'lower' else '-alt') + f'-{theme}.svg'
                open(f'{LOCKUP_DIR}/{name}', 'w').write(svg)
                meta['file'] = f'lockup/{name}'
                metrics['lockup'][f'{case}-{theme}-{layout}'] = meta
    # icons: the lead's final tile artwork (favicon = rounded, app icon = square for OS masking)
    icon_map = {
        'favicon.svg': 'branding/mark/dengui-icon.svg',
        'app-icon-rounded.svg': 'branding/mark/dengui-icon.svg',
        'badge.svg': 'branding/mark/dengui-icon.svg',
        'app-icon.svg': 'branding/mark/dengui-icon-square.svg',
        'app-icon-square.svg': 'branding/mark/dengui-icon-square.svg',
    }
    if MODE != 'oblique' or MARK_KIND == 'flat':
        for dst, src in icon_map.items():
            shutil.copyfile(src, f'{ICON_DIR}/{dst}')
    metrics['marks']['iconFiles'] = list(icon_map)
    # micro mark = old flat day/night D (kept as favicon/micro; not primary)
    micro = f'{ROOT}/micro'
    os.makedirs(micro, exist_ok=True)
    for dst, src in (('micro-day.svg', 'branding/mark/dengui-mark.svg'), ('micro-night.svg', 'branding/mark/dengui-mark-night.svg'), ('micro-icon.svg', 'branding/mark/dengui-icon.svg')):
        if os.path.exists(src):
            shutil.copyfile(src, f'{micro}/{dst}')
    for stale in ('app-icon-maskable.svg',):
        p = f'{ICON_DIR}/{stale}'
        if os.path.exists(p):
            os.remove(p)
    metrics['palette'] = PALETTE
    metrics['type'] = {'em': EM, 'source': 'Iowan Old Style Bold (outlined; exploration also used Avenir Next Demi, not in final assets).',
                       'lower': {'tracking': LOWER_TRACK, 'tittle': 'recoloured diamond contour'},
                       'mixed': {'tracking': MIXED_TRACK, 'ui': MIXED_UI}}
    open(f'{ROOT}/metrics.json', 'w').write(json.dumps(metrics, indent=2) + '\n')
    open(f'{TOKEN_DIR}/dengui.tokens.json', 'w').write(json.dumps(tokens_json(metrics), indent=2) + '\n')
    open(f'{TOKEN_DIR}/dengui.tokens.css', 'w').write(tokens_css())
    print('Built wordmarks:', len(metrics['wordmark']), '| lockups:', len(metrics['lockup']), '| mark layer:', LAYERS['light']['origin'])
    for k, m in metrics['lockup'].items():
        print(' ', k, m['viewBox'], 'aspect', m['width_over_height'])

if __name__ == '__main__':
    main()
