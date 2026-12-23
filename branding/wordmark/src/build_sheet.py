#!/usr/bin/env python3
"""Build the DengUI visual brand sheet (HTML) and render it to PNG."""
import os, subprocess, sys, json
ROOT = 'branding/wordmark'
CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
MOCK = f'{ROOT}/mockup'

_MK = {}
try:
    _MK = json.load(open(f'{ROOT}/mark/oblique/sources.json'))
except Exception:
    pass
FINAL = _MK.get('kind') == 'final'
MARK_NOTE = 'Final mark · S1 opened D book' if FINAL else 'Provisional S1 book mark — final SVGs pending'

def lum(h):
    h = h.lstrip('#'); r, g, b = [int(h[i:i+2], 16) / 255 for i in (0, 2, 4)]
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return .2126*f(r) + .7152*f(g) + .0722*f(b)
def cr(a, b):
    la, lb = lum(a), lum(b); hi, lo = max(la, lb), min(la, lb)
    return round((hi + .05) / (lo + .05), 2)

INK = '#14263B'; PAPER = '#FAF9F6'; CREAM = '#F6EAD5'; WALNUT = '#7C441F'; NIGHT = '#0B111A'; HONEY = '#B8741A'; AMBER = '#F5C878'
VERM = '#C8421C'; EMBER = '#D74C20'; CLAY = '#B33A16'; PEACH = '#FF9A63'; COBALT = '#1F51CC'; GREEN = '#197161'; WALNUT = '#7C441F'
WASH = '#FBF7EF'; PARCH = '#F3E9D6'; PANEL = '#121B28'

CSS = r'''
*{box-sizing:border-box}
body{margin:0;background:#FAF9F6;color:#14263B;font-family:Inter,-apple-system,BlinkMacSystemFont,"Helvetica Neue","PingFang SC","Microsoft YaHei",sans-serif;-webkit-font-smoothing:antialiased}
.sheet{width:1440px;margin:0 auto;padding:0 100px 64px}
.serif{font-family:"Iowan Old Style","Palatino Linotype",Palatino,"Book Antiqua",Georgia,serif}
.mono{font-family:"SF Mono",ui-monospace,Menlo,Consolas,monospace}
.top{display:flex;align-items:center;justify-content:space-between;padding:30px 0 20px;border-bottom:1px solid #E7E2D8}
.top img{height:28px;width:auto;display:block}
.top .meta{font-size:11px;letter-spacing:.14em;text-transform:uppercase;color:#8C8676;display:flex;gap:26px;align-items:center}
.cover{padding:58px 0 22px}
.eyebrow{font-size:11px;letter-spacing:.18em;text-transform:uppercase;color:#8C8676;margin-bottom:22px;display:flex;gap:12px;align-items:center}
.eyebrow::before{content:"";width:26px;height:1px;background:#B8741A;display:inline-block}
h1{font-family:"Iowan Old Style",Palatino,Georgia,serif;font-weight:700;font-size:88px;line-height:1.02;letter-spacing:-.028em;margin:0 0 26px;max-width:980px}
h1 em{font-style:italic;color:#B8741A}
.cover .lead{font-size:19px;line-height:1.62;color:#4F5A67;max-width:840px;margin:0 0 12px}
.cover .cn{font-family:"Iowan Old Style","Songti SC","STSong",serif;font-size:21px;color:#7A6F5B;margin:0 0 34px;letter-spacing:.02em}
.coverpanel{position:relative;border:1px solid #E7E2D8;border-radius:24px;padding:54px 58px 46px;overflow:hidden;background:linear-gradient(90deg,rgba(250,249,246,.96) 0%,rgba(251,247,239,.86) 48%,rgba(251,247,239,.5) 100%),url("../../website/public/day.png") center 68%/cover no-repeat}
.coverpanel .k{font-size:11px;letter-spacing:.16em;text-transform:uppercase;color:#6C6454;margin-bottom:26px;display:flex;justify-content:space-between}
.coverpanel img.lock{display:block;width:800px;max-width:100%;height:auto}
.coverpanel .note{font-size:12px;color:#6C6454;margin-top:24px;display:flex;justify-content:space-between;align-items:center}
.pills{display:grid;grid-template-columns:repeat(3,1fr);gap:16px;margin:28px 0 8px}
.pill{background:#fffdf9;border:1px solid #E7E2D8;border-radius:16px;padding:22px 24px}
.pill b{display:block;font-size:11px;letter-spacing:.15em;text-transform:uppercase;color:#B8741A;margin-bottom:9px}
.pill strong{display:block;font-family:"Iowan Old Style",Palatino,Georgia,serif;font-size:23px;margin-bottom:5px}
.pill span{font-size:13.5px;line-height:1.55;color:#5E6A78}
.sect{padding:66px 0 8px;border-top:1px solid #E7E2D8;margin-top:56px}
.kicker{font-size:11px;letter-spacing:.18em;text-transform:uppercase;color:#8C8676;margin-bottom:14px;display:flex;gap:12px;align-items:center}
.kicker::before{content:"";width:26px;height:1px;background:#B8741A;display:inline-block}
h2{font-family:"Iowan Old Style",Palatino,Georgia,serif;font-weight:700;font-size:52px;line-height:1.08;letter-spacing:-.02em;margin:0 0 12px;max-width:1020px}
.sub{font-size:16.5px;line-height:1.65;color:#5E6A78;max-width:840px;margin:0 0 30px}
.h3{font-size:11px;letter-spacing:.16em;text-transform:uppercase;color:#8C8676;margin:38px 0 14px}
.grid2{display:grid;grid-template-columns:1fr 1fr;gap:22px}
.grid3{display:grid;grid-template-columns:repeat(3,1fr);gap:20px}
.grid4{display:grid;grid-template-columns:repeat(4,1fr);gap:18px}
.card{background:#fffdf9;border:1px solid #E7E2D8;border-radius:18px;padding:26px 28px}
.card.dark{background:#0B111A;border-color:#22303f;color:#F6EAD5}
.card .lab{font-size:10.5px;letter-spacing:.15em;text-transform:uppercase;color:#8C8676;margin-bottom:18px;display:flex;justify-content:space-between;gap:10px}
.card.dark .lab{color:#8494a8}
.card .lab i{font-style:normal;letter-spacing:.04em;text-transform:none;font-size:11px;color:#A39A8A}
.card.dark .lab i{color:#6E7F93}
.card img.asset{display:block;max-width:100%;height:auto}
.spec{list-style:none;margin:0;padding:0;display:flex;flex-direction:column;gap:14px}
.spec li{display:grid;grid-template-columns:118px 1fr;gap:16px;font-size:13.5px;line-height:1.55;color:#4F5A67}
.spec li b{font-size:10.5px;letter-spacing:.13em;text-transform:uppercase;color:#9A8F7B;font-weight:600;padding-top:2px}
.spec li code{font-family:"SF Mono",ui-monospace,Menlo,monospace;font-size:12.5px;background:#F3EEE3;border:1px solid #EAE2D3;border-radius:5px;padding:1px 5px;color:#3D4652}
.alt-note{font-size:13px;line-height:1.6;color:#6C6454;margin-top:18px;display:flex;gap:10px;align-items:flex-start}
.alt-note::before{content:"↳";color:#B8741A;font-size:15px;line-height:1.4}
.scale{display:flex;gap:36px;align-items:center;flex-wrap:wrap}
.scale .item{display:flex;flex-direction:column;gap:10px;align-items:flex-start}
.scale .item span{font-size:10.5px;letter-spacing:.1em;text-transform:uppercase;color:#9A8F7B}
.scale img{display:block}
.clearbox{display:inline-block;border:1.5px dashed #C99A54;background:#FFFCF5;padding:36px 38px;border-radius:6px;position:relative}
.clearbox img{display:block;height:86px;width:auto}
.clearbox .cl{position:absolute;font-size:10px;letter-spacing:.12em;text-transform:uppercase;color:#B17C2E;background:#FFFCF5;padding:0 6px}
.clearbox .tl{top:-8px;left:24px}.clearbox .tr{top:-8px;right:24px}.clearbox .bl{bottom:-8px;left:24px}
.mini-row{display:flex;align-items:flex-end;gap:26px;flex-wrap:wrap}
.mini-row .mi{display:flex;flex-direction:column;gap:8px;align-items:flex-start}
.mini-row .mi span{font-size:10px;letter-spacing:.1em;text-transform:uppercase;color:#9A8F7B}
.mini-row img{display:block}
.iconrow{display:flex;align-items:center;gap:24px;flex-wrap:wrap}
.iconrow img{display:block;border-radius:22.3%}
.iconrow .b{display:flex;flex-direction:column;align-items:center;gap:7px}
.iconrow .b span{font-size:10px;letter-spacing:.08em;color:#9A8F7B}
.swwrap{display:grid;grid-template-columns:repeat(5,1fr);gap:14px}
.sw{border:1px solid #E7E2D8;border-radius:14px;overflow:hidden;background:#fffdf9}
.sw .chip{height:84px;display:flex;align-items:flex-end;justify-content:flex-end;padding:8px 10px;font-family:"SF Mono",ui-monospace,monospace;font-size:10px;letter-spacing:.02em}
.sw .info{padding:11px 13px 13px}
.sw .info b{display:block;font-size:13px;font-weight:650;margin-bottom:3px}
.sw .info span{display:block;font-size:11px;line-height:1.45;color:#6C6454}
table{border-collapse:collapse;width:100%;font-size:13px}
th{text-align:left;font-size:10.5px;letter-spacing:.12em;text-transform:uppercase;color:#9A8F7B;font-weight:600;padding:0 14px 10px 0;border-bottom:1px solid #E7E2D8}
td{padding:11px 14px 11px 0;border-bottom:1px solid #EEEAE2;color:#4F5A67;vertical-align:middle}
td.swatchcell{width:32px}
td .dot{width:16px;height:16px;border-radius:5px;display:inline-block;border:1px solid rgba(21,32,46,.12)}
td b{color:#14263B;font-weight:620}
.tag{display:inline-block;font-size:10px;letter-spacing:.06em;text-transform:uppercase;padding:3px 7px;border-radius:999px;background:#EAF3EC;color:#197161;font-weight:650}
.tag.warn{background:#FBEFE3;color:#A5541A}
.tag.gray{background:#F0EDE6;color:#7A7262}
.pair{display:grid;grid-template-columns:1.1fr .9fr;gap:22px;align-items:stretch}
.typebox{padding:30px 34px}
.typebox .ta{font-family:"Iowan Old Style",Palatino,Georgia,serif;font-size:38px;line-height:1.16;letter-spacing:-.015em;margin:0 0 14px}
.typebox .tb{font-size:15px;line-height:1.7;color:#5E6A78;margin:0}
.typebox .lab2{font-size:10.5px;letter-spacing:.14em;text-transform:uppercase;color:#9A8F7B;margin-bottom:14px}
.dodont{display:grid;grid-template-columns:1fr 1fr;gap:22px}
.dd h4{font-size:11px;letter-spacing:.14em;text-transform:uppercase;margin:0 0 12px}
.dd ul{margin:0;padding-left:18px;font-size:13.5px;line-height:1.78;color:#4F5A67}
.dd.do h4{color:#197161}.dd.dont h4{color:#B33A16}
pre{margin:0;background:#0F1B2A;color:#DCE7F3;border-radius:14px;padding:20px 22px;font-family:"SF Mono",ui-monospace,Menlo,monospace;font-size:12px;line-height:1.7;overflow:hidden;white-space:pre-wrap}
pre .c{color:#8FA3B8}
.two{display:grid;grid-template-columns:1fr 1fr;gap:22px}
.mockrow{display:grid;grid-template-columns:1fr 1fr;gap:20px;margin-top:18px}
.mockrow img{display:block;width:100%;height:auto;border:1px solid #E7E2D8;border-radius:14px}
.foot{display:flex;justify-content:space-between;align-items:flex-end;gap:30px;border-top:1px solid #E7E2D8;margin-top:58px;padding-top:22px;font-size:11.5px;line-height:1.7;color:#8C8676}
.foot b{color:#14263B;font-weight:600}
.rulequote{font-family:"Iowan Old Style",Palatino,Georgia,serif;font-style:italic;font-size:28px;line-height:1.3;color:#5E6A78;margin:8px 0 0;max-width:900px}
'''

def swatch(name, hexv, role, dark_text=True, border=False):
    fg = '#14263B' if dark_text else '#F6EAD5'
    return f'<div class="sw"><div class="chip" style="background:{hexv};color:{fg}">{hexv}</div><div class="info"><b>{name}</b><span>{role}</span></div></div>'

def spec_row(label, body):
    return f'<li><b>{label}</b><div>{body}</div></li>'

def build():
    mock_final = '' if FINAL else ' <span style="color:#B8741A">· placeholder mark</span>'
    html = []
    html.append(f'''<!doctype html>
<html lang="en"><head><meta charset="utf-8"><title>DengUI — brand foundations</title><style>{CSS}</style></head>
<body><div class="sheet">

<div class="top">
  <img src="lockup/lockup-horizontal-light.svg" alt="dengui">
  <div class="meta"><span>Brand foundations</span><span>v2.0 · December 2026</span><span>wordmark · lockups · colour</span></div>
</div>

<div class="cover">
  <div class="eyebrow">DengUI — a light for the page</div>
  <h1>A book that opens<br>into a <em>lamp.</em></h1>
  <p class="lead">DengUI is a MoonBit UI framework: one page, rendered natively on Web, iOS, Android and macOS. Its new primary mark is a D-shaped book opened like a lamp: thick ink covers joined at a vertical spine, seven D-cut pages fanning between them, seen from a raised three-quarter view — lean 12°, elevation 38°, yaw 26°. Covers and pages form the D together, and the gutter glows amber. The wordmark follows the same story: a warm old-style serif, set tight and calm, with a single amber ember at the i. The old flat D is kept as the micro mark and favicon.</p>
  <p class="cn">书页沿书脊展开，灯光围成一个 D。</p>
  <div class="coverpanel">
    <div class="k"><span>Primary lockup · horizontal · light</span><span>{MARK_NOTE}</span></div>
    <img class="lock" src="lockup/lockup-horizontal-light.svg" alt="dengui lockup">
    <div class="note"><span>Outlined vector only — no font dependency at runtime</span><span>mark / cap height = 1.25</span></div>
  </div>
  <div class="pills">
    <div class="pill"><b>Dimensional</b><strong>An opened D book</strong><span>Ink covers with real thickness meet at a vertical spine; seven D-cut leaves fan between them and jointly draw the D. It reads as a lamp you can walk around.</span></div>
    <div class="pill"><b>Luminous</b><strong>Amber, twice</strong><span>The wordmark’s diamond i-tittle is honey amber (#B8741A); the lamp adds the amber gutter glow. Warmth appears only where there is light.</span></div>
    <div class="pill"><b>Engineered</b><strong>Built to ship</strong><span>Every glyph and every page is a path. One self-contained SVG per lockup, light and dark; no font files, no external images, no kerning drift.</span></div>
  </div>
</div>

<div class="sect">
  <div class="kicker">01 — Wordmark</div>
  <h2>dengui, set like a book title.</h2>
  <p class="sub">The primary wordmark is lowercase, matching every existing surface (header, README, footer, page title). It is the old brand's lowercase habit kept, with the heavy neutral sans replaced by a warm literary serif and one ember of colour.</p>
  <div class="grid2">
    <div class="card">
      <div class="lab"><span>Primary wordmark</span><i>lowercase · light</i></div>
      <img class="asset" src="wordmark/wordmark-lower-light.svg" style="width:100%" alt="dengui">
      <div class="alt-note">The tittle is the original Iowan diamond, not a new shape. It is the only accent; there is no crescent, second typeface or ribbon in the wordmark.</div>
    </div>
    <div class="card">
      <div class="lab"><span>Specification</span><i>em = 1000 units</i></div>
      <ul class="spec">
        {spec_row('Skeleton', 'Iowan Old Style Bold (macOS system face). Outlined with fontTools; final SVGs contain paths only.')}
        {spec_row('Tracking', '<code>d −8</code> <code>e −16</code> <code>n −12</code> <code>g −6</code> <code>u −17</code> <code>i −2</code> — tighter than the font default, tuned optically.')}
        {spec_row('Proportions', 'ascender 757 · x-height 500 · descender 255 · ink width 3.13 em · ink height 1.012 em.')}
        {spec_row('Tittle', 'Honey <code>#B8741A</code> on light (3.59:1 on paper, above the 3:1 graphics floor) · Amber <code>#F5C878</code> on night (12.0:1).')}
        {spec_row('Accent rule', 'Only the tittle may carry colour. Solid / one-colour version sets the tittle in ink.')}
        {spec_row('Minimum', '88 px wide for the wordmark alone; below that use the solid version and keep ≥ 22 px ink height.')}
      </ul>
    </div>
  </div>

  <div class="h3">Alternate casing · held for comparison</div>
  <div class="grid2">
    <div class="card">
      <div class="lab"><span>Alternate wordmark</span><i>DengUI · light</i></div>
      <img class="asset" src="wordmark/wordmark-mixed-light.svg" style="width:100%" alt="DengUI">
      <div class="alt-note">One family, two voices: Iowan Bold “Deng” with Iowan Bold caps “UI” at 84% cap height, UI in vermilion <code>#C8421C</code>. Use only if the product must be written DengUI; the lowercase primary is recommended for continuity with the site and README.</div>
    </div>
    <div class="card dark">
      <div class="lab"><span>Dark variants</span><i>cream · amber · peach</i></div>
      <img class="asset" src="wordmark/wordmark-lower-dark.svg" style="width:100%" alt="dengui dark">
      <div style="height:22px"></div>
      <img class="asset" src="wordmark/wordmark-mixed-dark.svg" style="width:100%" alt="DengUI dark">
      <div class="alt-note" style="color:#93A3B5">On night, letters become warm cream <code style="background:#1B2838;border-color:#2E3D4F;color:#DCE7F3">#F6EAD5</code>, the tittle turns amber, and “UI” turns peach <code style="background:#1B2838;border-color:#2E3D4F;color:#DCE7F3">#FF9A63</code>.</div>
    </div>
  </div>
</div>

<div class="sect">
  <div class="kicker">02 — Lockups</div>
  <h2>One mark, two casings, two layouts.</h2>
  <p class="sub">Horizontal is the default for the sticky website header and README. Stacked is for square or centred contexts (social cards, covers, slides). Because the S1 book mark is a thicker 2.5D object, the mark sits at 1.25× the wordmark cap height horizontally (gap 0.22× mark height) and 1.60× when stacked. The book mark is used bare on both themes; the old flat D tile is reserved for micro and favicon.</p>

  <div class="grid4">
    <div class="card">
      <div class="lab"><span>Horizontal · primary</span><i>light</i></div>
      <img class="asset" src="lockup/lockup-horizontal-light.svg" style="height:86px;width:auto" alt="dengui">
    </div>
    <div class="card dark">
      <div class="lab"><span>Horizontal · primary</span><i>dark</i></div>
      <img class="asset" src="lockup/lockup-horizontal-dark.svg" style="height:86px;width:auto" alt="dengui">
    </div>
    <div class="card">
      <div class="lab"><span>Horizontal · alternate</span><i>light</i></div>
      <img class="asset" src="lockup/lockup-horizontal-alt-light.svg" style="height:86px;width:auto" alt="DengUI">
    </div>
    <div class="card dark">
      <div class="lab"><span>Horizontal · alternate</span><i>dark</i></div>
      <img class="asset" src="lockup/lockup-horizontal-alt-dark.svg" style="height:86px;width:auto" alt="DengUI">
    </div>
    <div class="card">
      <div class="lab"><span>Stacked · primary</span><i>light</i></div>
      <img class="asset" src="lockup/lockup-stacked-light.svg" style="height:132px;width:auto" alt="dengui">
    </div>
    <div class="card dark">
      <div class="lab"><span>Stacked · primary</span><i>dark</i></div>
      <img class="asset" src="lockup/lockup-stacked-dark.svg" style="height:132px;width:auto" alt="dengui">
    </div>
    <div class="card">
      <div class="lab"><span>Stacked · alternate</span><i>light</i></div>
      <img class="asset" src="lockup/lockup-stacked-alt-light.svg" style="height:132px;width:auto" alt="DengUI">
    </div>
    <div class="card dark">
      <div class="lab"><span>Stacked · alternate</span><i>dark</i></div>
      <img class="asset" src="lockup/lockup-stacked-alt-dark.svg" style="height:132px;width:auto" alt="DengUI">
    </div>
  </div>

  <div class="h3">Clear space, gap & minimum sizes</div>
  <div class="grid2">
    <div class="card">
      <div class="lab"><span>Clear space</span><i>0.5 × mark height</i></div>
      <div style="padding:8px 0 16px"><div class="clearbox"><span class="cl tl">0.5× mark height</span><span class="cl tr">clear</span><img src="lockup/lockup-horizontal-light.svg" alt="dengui clear space"></div></div>
      <ul class="spec">
        {spec_row('Clear space', 'Leave at least 0.5 × mark height free on all sides. In tight layouts 0.25 × is the absolute floor; never crowd the tittle.')}
        {spec_row('Inner gap', 'Mark edge to first letter = 0.22 × mark height (14 units at mark height 64).')}
        {spec_row('Ratio', 'Horizontal mark = 1.25 × cap (ascender) height · stacked mark = 1.60 × (optically re-checked for the thicker S1 mark).')}
      </ul>
    </div>
    <div class="card">
      <div class="lab"><span>Minimum sizes</span><i>digital · verify on screen</i></div>
      <div class="mini-row" style="padding:14px 0 22px;align-items:flex-end">
        <div class="mi"><img src="lockup/lockup-horizontal-light.svg" style="width:160px" alt="dengui 160"><span>160 px</span></div>
        <div class="mi"><img src="lockup/lockup-horizontal-light.svg" style="width:120px" alt="dengui 120"><span>120 px · min</span></div>
        <div class="mi"><img src="wordmark/wordmark-lower-solid.svg" style="width:88px" alt="dengui solid 88"><span>88 px · wordmark</span></div>
      </div>
      <ul class="spec">
        {spec_row('Horizontal', '120 px wide minimum (≈ 32 px tall; mark ≈ 25 px, wordmark em ≈ 28 px). Below this use the mark alone.')}
        {spec_row('Stacked', '96 px wide minimum. Wordmark alone: 88 px wide; use the solid version under 120 px so the amber tittle does not become a speck.')}
        {spec_row('Mark', '20 px bare minimum; 16 px favicon uses the flat micro tile. Never redraw the tittle smaller than 3 px.')}
        {spec_row('Print', 'Horizontal ≥ 30 mm wide; clear space ≥ 15 mm at that size.')}
      </ul>
    </div>
  </div>

  <div class="h3">Container, app icon & favicon</div>
  <div class="grid2">
    <div class="card">
      <div class="lab"><span>Micro & favicon</span><i>the old flat D — never the primary</i></div>
      <div class="iconrow">
        <div class="b"><img src="icons/app-icon-rounded.svg" width="128" height="128" alt="app icon"><span>App icon · 1024</span></div>
        <div class="b"><img src="icons/app-icon-rounded.svg" width="72" height="72" alt="app icon"><span>72</span></div>
        <div class="b"><img src="icons/favicon.svg" width="40" height="40" alt="favicon"><span>32–40</span></div>
        <div class="b"><img src="icons/favicon.svg" width="24" height="24" alt="favicon"><span>24</span></div>
        <div class="b"><img src="icons/favicon.svg" width="16" height="16" alt="favicon"><span>16</span></div>
      </div>
      <div class="alt-note">The flat 150° D tile is retained as the micro mark and favicon (16–40 px), where the S1 book’s covers, leaves and glow would collapse into noise. It is a companion icon, not the primary logo.</div>
    </div>
    <div class="card">
      <div class="lab"><span>Light & dark behaviour</span><i>swap files, never recolour</i></div>
      <div class="two">
        <div style="background:#FAF9F6;border:1px solid #E7E2D8;border-radius:12px;padding:18px 20px">
          <div class="lab" style="margin-bottom:14px"><span>Light surfaces</span></div>
          <img src="lockup/lockup-horizontal-light.svg" style="height:56px;width:auto;display:block" alt="light lockup">
          <p style="font-size:12.5px;line-height:1.6;color:#5E6A78;margin:14px 0 0">S1 opened D book: thick ink covers, warm D-cut leaves, amber gutter glow, honey tittle. Bare on paper — no tile.</p>
        </div>
        <div style="background:#0B111A;border:1px solid #22303f;border-radius:12px;padding:18px 20px">
          <div class="lab" style="margin-bottom:14px;color:#8494a8"><span>Night surfaces</span></div>
          <img src="lockup/lockup-horizontal-dark.svg" style="height:56px;width:auto;display:block" alt="dark lockup">
          <p style="font-size:12.5px;line-height:1.6;color:#9BAABF;margin:14px 0 0">Dedicated night mark: luminous cream covers with ink page grooves and amber hinge, soft halo. Cream wordmark, amber tittle. No tile, no badge.</p>
        </div>
      </div>
      <div class="alt-note">Header rule: the dark header uses the night S1 book mark (cream covers, ink grooves, amber hinge) — never the flat-D tile and never a recoloured day mark. The flat tile lives only in the micro/favicon family.</div>
    </div>
  </div>
</div>

<div class="sect">
  <div class="kicker">03 — Colour</div>
  <h2>Paper, ink, and one lit ember.</h2>
  <p class="sub">The palette starts from the site's existing tokens — paper, ink, vermilion — and adds the lamp's amber. Ground and text do almost all the work; colour is reserved for light and for the single action accent. Current blue survives only as an optional utility token, not as a brand colour.</p>
  <div class="h3">Ground & ink</div>
  <div class="swwrap">
    {swatch('Paper', PAPER, 'Page, light background', True)}
    {swatch('Wash', WASH, 'Hero wash, warm surfaces', True)}
    {swatch('Parchment', PARCH, 'Cards, paper insets', True)}
    {swatch('Ink', INK, 'Text, cover, spine', False)}
    {swatch('Night', NIGHT, 'Dark background', False)}
  </div>
  <div class="h3">The lamp</div>
  <div class="swwrap">
    {swatch('Cream', CREAM, 'Text on night', True)}
    {swatch('Amber', AMBER, 'Glow; dark-mode tittle', True)}
    {swatch('Honey', HONEY, 'Tittle on light; graphics only', False)}
    {swatch('Walnut', WALNUT, '3D walnut cover; wood / editorial', False)}
    {swatch('Night panel', PANEL, 'Raised dark surfaces', False)}
  </div>
  <div class="h3">The site accent & optional utility</div>
  <div class="swwrap">
    {swatch('Vermilion', VERM, 'UI accent on light; links', False)}
    {swatch('Ember', EMBER, 'Site action; large graphics only', False)}
    {swatch('Clay', CLAY, 'AA small text accent on light', False)}
    {swatch('Peach', PEACH, 'Accent on night', True)}
    {swatch('Cobalt · optional', COBALT, 'Legacy blue → code / info only', False)}
  </div>
  <div class="h3">Contrast, measured</div>
  <table>
    <thead><tr><th></th><th>Pair</th><th>Ratio</th><th>Use</th></tr></thead>
    <tbody>
      <tr><td class="swatchcell"><span class="dot" style="background:{INK}"></span></td><td><b>Ink</b> #14263B on <b>Paper</b> #FAF9F6</td><td>{cr(INK, PAPER)}:1</td><td><span class="tag">AAA</span> body, wordmark</td></tr>
      <tr><td class="swatchcell"><span class="dot" style="background:{CREAM}"></span></td><td><b>Cream</b> #F6EAD5 on <b>Night</b> #0B111A</td><td>{cr(CREAM, NIGHT)}:1</td><td><span class="tag">AAA</span> body, dark wordmark</td></tr>
      <tr><td class="swatchcell"><span class="dot" style="background:{VERM}"></span></td><td><b>Vermilion</b> #C8421C on <b>Paper</b></td><td>{cr(VERM, PAPER)}:1</td><td><span class="tag">AA</span> links, UI accent, “UI”</td></tr>
      <tr><td class="swatchcell"><span class="dot" style="background:{CLAY}"></span></td><td><b>Clay</b> #B33A16 on <b>Paper</b></td><td>{cr(CLAY, PAPER)}:1</td><td><span class="tag">AA</span> small text accent</td></tr>
      <tr><td class="swatchcell"><span class="dot" style="background:{WALNUT}"></span></td><td><b>Walnut</b> #7C441F on <b>Paper</b></td><td>{cr(WALNUT, PAPER)}:1</td><td><span class="tag">AA</span> 3D cover reference, editorial accents</td></tr>
      <tr><td class="swatchcell"><span class="dot" style="background:{EMBER}"></span></td><td><b>Ember</b> #D74C20 on <b>Paper</b></td><td>{cr(EMBER, PAPER)}:1</td><td><span class="tag warn">large / graphics</span> site action, not body</td></tr>
      <tr><td class="swatchcell"><span class="dot" style="background:{HONEY}"></span></td><td><b>Honey</b> #B8741A on <b>Paper</b></td><td>{cr(HONEY, PAPER)}:1</td><td><span class="tag warn">graphic only</span> tittle, keys</td></tr>
      <tr><td class="swatchcell"><span class="dot" style="background:{AMBER}"></span></td><td><b>Amber</b> #F5C878 on <b>Night</b></td><td>{cr(AMBER, NIGHT)}:1</td><td><span class="tag">AAA</span> dark tittle, glow</td></tr>
      <tr><td class="swatchcell"><span class="dot" style="background:{PEACH}"></span></td><td><b>Peach</b> #FF9A63 on <b>Night</b></td><td>{cr(PEACH, NIGHT)}:1</td><td><span class="tag">AAA</span> dark UI accent</td></tr>
      <tr><td class="swatchcell"><span class="dot" style="background:{AMBER}"></span></td><td><b>Amber</b> #F5C878 on <b>Paper</b></td><td>{cr(AMBER, PAPER)}:1</td><td><span class="tag gray">decorative</span> glow / illustration only</td></tr>
      <tr><td class="swatchcell"><span class="dot" style="background:{COBALT}"></span></td><td><b>Cobalt</b> #1F51CC on <b>Paper</b></td><td>{cr(COBALT, PAPER)}:1</td><td><span class="tag">AA</span> optional code / info</td></tr>
    </tbody>
  </table>
</div>

<div class="sect">
  <div class="kicker">04 — Type & voice</div>
  <h2>Two voices: book and interface.</h2>
  <p class="sub">The brand voice is literary, warm, modern and quietly technical — a framework that feels made by readers. Display and brand material lean on the serif; documentation, navigation and UI stay in a clean sans. Never use the outlined wordmark as a substitute for body text, and never re-set “dengui” in the header with another display face.</p>
  <div class="pair">
    <div class="card typebox">
      <div class="lab2">Editorial voice · Iowan Old Style</div>
      <p class="ta">Write once. Let the page glow on every screen.</p>
      <p class="tb">Use Iowan Old Style Bold for short display headings and Regular for pull quotes and long-form editorial moments. It is a macOS system face; for shipped web copy use the fallback stack below or outline a specific headline.</p>
      <div class="alt-note" style="margin-top:16px">Fallback stack: <code style="font-family:monospace">"Iowan Old Style", "Palatino Linotype", Palatino, "Book Antiqua", Georgia, serif</code></div>
    </div>
    <div class="card typebox">
      <div class="lab2">Interface voice · Inter / system + PingFang SC</div>
      <p class="tb" style="font-size:16px">用 MoonBit 共享应用逻辑与界面，由 SwiftUI、Jetpack Compose 和浏览器分别渲染。Navigation, labels, documentation and code chrome stay in the site's existing interface stack so the product still feels like software.</p>
      <div class="h3" style="margin-top:24px">Voice words</div>
      <div style="font-family:'Iowan Old Style',Georgia,serif;font-size:25px;line-height:1.45;color:#14263B">literary · warm · modern · clear · quietly technical</div>
      <p class="tb" style="margin-top:10px;font-size:14px">书卷气 · 暖 · 现代 · 克制 · 有光</p>
    </div>
  </div>
  <div class="two" style="margin-top:22px">
    <div class="card">
      <div class="lab"><span>Option A — outlined SVG lockup</span><i>recommended</i></div>
      <ul class="spec">
        {spec_row('Pros', 'Pixel-exact on every OS; no font licence; crisp at any size; one light + one dark file; lockup proportions and the amber tittle are guaranteed.')}
        {spec_row('Cons', 'Not selectable text (supply alt/aria-label); any wordmark change requires re-exporting a vector; no automatic language/localization swapping.')}
        {spec_row('Use for', 'Website header, README, social, docs, press, decals — every logo surface.')}
      </ul>
    </div>
    <div class="card">
      <div class="lab"><span>Option B — live font stack</span><i>fallback only</i></div>
      <ul class="spec">
        {spec_row('Pros', 'Selectable, translatable text; no image request; easy to animate.')}
        {spec_row('Cons', 'Iowan Old Style ships only with macOS and cannot be redistributed as a web font; Windows/Linux fall back to Palatino/Georgia, losing the single-storey g, the diamond tittle and the tuned spacing. Kerning and tittle colour cannot be reproduced reliably.')}
        {spec_row('Use for', 'Editorial headlines and body only — never the logo lockup.')}
      </ul>
    </div>
  </div>
</div>

<div class="sect">
  <div class="kicker">05 — In place</div>
  <h2>The header, by daylight and lamplight.</h2>
  <p class="sub">The same 38 px-tall lockup — S1 book mark, wordmark and ember tittle in one self-contained SVG — sits in the real site's 72 px header over the warm landscape hero. The primary lowercase lockup is shown on light and night; the alternate casing is shown beside it for comparison.</p>
  <div class="mockrow">
    <div>
      <div class="lab" style="font-size:10.5px;letter-spacing:.15em;text-transform:uppercase;color:#8C8676;margin-bottom:8px">Primary · light · 1440 × 900</div>
      <img src="mockup/header-light-lower.png" alt="Header mockup, light, lowercase">
    </div>
    <div>
      <div class="lab" style="font-size:10.5px;letter-spacing:.15em;text-transform:uppercase;color:#8C8676;margin-bottom:8px">Primary · night · 1440 × 900</div>
      <img src="mockup/header-dark-lower.png" alt="Header mockup, dark, lowercase">
    </div>
  </div>
  <div class="h3">Alternate casing in the same header</div>
  <div class="mockrow" style="margin-top:0">
    <div>
      <div class="lab" style="font-size:10.5px;letter-spacing:.15em;text-transform:uppercase;color:#8C8676;margin-bottom:8px">Alternate · light</div>
      <img src="mockup/header-light-mixed.png" alt="Header mockup, light, DengUI">
    </div>
    <div>
      <div class="lab" style="font-size:10.5px;letter-spacing:.15em;text-transform:uppercase;color:#8C8676;margin-bottom:8px">Alternate · night</div>
      <img src="mockup/header-dark-mixed.png" alt="Header mockup, dark, DengUI">
    </div>
  </div>
  <div class="h3">README lockup · 240 px</div>
  <img src="mockup/readme-lockup.png" style="width:100%;height:auto;border:1px solid #E7E2D8;border-radius:14px;display:block" alt="README light and dark lockups">

  <div class="h3">Usage rules</div>
  <div class="dodont">
    <div class="dd do">
      <h4>Do</h4>
      <ul>
        <li>Use the outlined horizontal lockup in the header at 38 px tall (mark ≈ 32 px, wordmark em ≈ 34 px); swap to the dark file (night S1 mark) when the night theme is active.</li>
        <li>Use the 240 px-wide lockup in the README with <code>&lt;picture&gt;</code> and a <code>prefers-color-scheme</code> dark source.</li>
        <li>Keep the amber tittle as the only accent on “dengui”; keep the logo clear space of 0.5 × mark height.</li>
        <li>Keep the old flat D tile for favicon, app icon and social avatar; it is the only mark meant for 16–40 px.</li>
        <li>Pair the mark with the wordmark at the fixed ratio; give the mark its own light- and dark-surface treatment.</li>
      </ul>
    </div>
    <div class="dd dont">
      <h4>Don't</h4>
      <ul>
        <li>Don't add a crescent, a second icon, page tabs or a ribbon to the S1 lockups; don't revert the primary mark to the old flat D.</li>
        <li>Don't set the wordmark in another typeface, add outlines, shadows, gradients or extra tracking to the header text.</li>
        <li>Don't recolour the tittle blue or tie it to the legacy cobalt brand.</li>
        <li>Don't wrap the book mark in the flat-D badge tile in the header; on night use the dedicated S1 night mark, not a recoloured day mark.</li>
        <li>Don't place the wordmark over busy parts of the landscape; keep it on the wash side of the hero or on paper.</li>
      </ul>
    </div>
  </div>

  <div class="h3">Drop-in snippets</div>
  <div class="two">
    <pre><span class="c">&lt;!-- website header: one image replaces icon + text --&gt;
&lt;a id="logo" href="#home"&gt;
  &lt;img src="/dengui-lockup-light.svg" alt="dengui" height="38"&gt;
&lt;/a&gt;
&lt;!-- dark theme: /dengui-lockup-dark.svg --&gt;</span></pre>
    <pre><span class="c">&lt;!-- README: light + dark at 240 px wide --&gt;
&lt;picture&gt;
  &lt;source media="(prefers-color-scheme: dark)"
          srcset="./dengui-lockup-dark.svg"&gt;
  &lt;img src="./dengui-lockup-light.svg" width="240" alt="dengui"&gt;
&lt;/picture&gt;</span></pre>
  </div>
</div>

<div class="foot">
  <div><b>DengUI brand foundations · v2.0</b><br>{MARK_NOTE}. S1 opened D book is the primary mark; the old flat D (v1, 150°) is archived and kept as micro/favicon.<br>Wordmark, lockups, palette, lockup specs and applications live under <b>branding/wordmark/</b>. See README.md for the full file map, measurements, integration and accessibility notes.</div>
  <div style="text-align:right">Outlined vector system · v2.0<br>Mark / wordmark ratios: 1.25 horizontal · 1.60 stacked<br>Primary casing: lowercase “dengui” · micro: flat D</div>
</div>

</div></body></html>''')
    open(f'{ROOT}/brand-sheet.html', 'w').write(html[0])
    print('brand-sheet.html written')

def render():
    out = f'{ROOT}/brand-sheet.png'
    cmd = [CHROME, '--headless=new', '--disable-gpu', '--hide-scrollbars', '--no-sandbox',
           '--force-device-scale-factor=1.5', '--window-size=1440,12000', f'--screenshot={os.path.abspath(out)}',
           'file://' + os.path.abspath(f'{ROOT}/brand-sheet.html')]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if not os.path.exists(out):
        print('sheet screenshot failed', r.stderr[-500:]); return
    # trim bottom paper rows
    from PIL import Image
    im = Image.open(out).convert('RGB')
    w, h = im.size
    bg = (250, 249, 246)
    px = im.load()
    last = h - 1
    # scan from bottom, sample several columns
    for y in range(h - 1, 0, -4):
        row_diff = False
        for x in range(0, w, 37):
            p = px[x, y]
            if abs(p[0]-bg[0]) + abs(p[1]-bg[1]) + abs(p[2]-bg[2]) > 8:
                row_diff = True; break
        if row_diff:
            last = y + 10
            break
    im = im.crop((0, 0, w, min(h, last)))
    im.save(out, optimize=True)
    print('brand-sheet.png', im.size)

if __name__ == '__main__':
    build()
    render()
