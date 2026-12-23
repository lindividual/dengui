#!/usr/bin/env python3
"""Render website-header and README mockups for the DengUI brand system."""
import os, subprocess, sys
ROOT = 'branding/wordmark'
MOCK = f'{ROOT}/mockup'
CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'

ICON_SYMBOLS = '''
<svg width="0" height="0" style="position:absolute" aria-hidden="true">
  <symbol id="i-github" viewBox="0 0 24 24"><path fill="currentColor" stroke="none" d="M12 .6A11.7 11.7 0 0 0 8.3 23.4c.6.1.8-.25.8-.57v-2.2c-3.3.73-4-1.39-4-1.39-.53-1.38-1.31-1.75-1.31-1.75-1.07-.74.08-.72.08-.72 1.18.08 1.8 1.22 1.8 1.22 1.05 1.8 2.75 1.28 3.43.98.1-.76.41-1.28.75-1.57-2.62-.3-5.37-1.31-5.37-5.84 0-1.29.46-2.35 1.22-3.17-.12-.3-.53-1.5.12-3.12 0 0 1-.32 3.24 1.21a11.25 11.25 0 0 1 5.91 0C17.2 4.95 18.2 5.27 18.2 5.27c.65 1.62.24 2.82.12 3.12a4.58 4.58 0 0 1 1.22 3.17c0 4.54-2.77 5.54-5.4 5.83.43.37.8 1.09.8 2.19v3.25c0 .32.22.68.81.57A11.7 11.7 0 0 0 12 .6Z"/></symbol>
  <symbol id="i-sun" viewBox="0 0 24 24"><circle cx="12" cy="12" r="4"/><path d="M12 1v3m0 16v3M1 12h3m16 0h3M4 4l2 2m12 12 2 2M4 20l2-2M18 6l2-2"/></symbol>
  <symbol id="i-moon" viewBox="0 0 24 24"><path d="M20.8 14A9.2 9.2 0 0 1 10 3.2 9.1 9.1 0 1 0 20.8 14Z"/></symbol>
  <symbol id="i-menu" viewBox="0 0 24 24"><path d="M4 7h16M4 12h16M4 17h16"/></symbol>
  <symbol id="i-play" viewBox="0 0 24 24"><path d="M6 4a1 1 0 0 1 1.5-.9l13 8a1 1 0 0 1 0 1.8l-13 8A1 1 0 0 1 6 20Z"/></symbol>
  <symbol id="i-book" viewBox="0 0 24 24"><path d="M12 6C9 4 6 4 2 5v14c4-1 7-1 10 1 3-2 6-2 10-1V5c-4-1-7-1-10 1v14"/></symbol>
  <symbol id="i-web" viewBox="0 0 24 24"><circle cx="12" cy="12" r="9.5"/><ellipse cx="12" cy="12" rx="4.5" ry="9.5"/><path d="M3 9h18M3 15h18"/></symbol>
  <symbol id="i-ios" viewBox="0 0 24 24"><path fill="currentColor" stroke="none" d="M16.8 1c.1 1.6-.6 3-1.4 3.9-.8.9-2.1 1.6-3.5 1.5-.1-1.3.5-2.7 1.4-3.7.9-1 2.3-1.6 3.5-1.7Zm3.4 7.6c-3.1 2-2.7 6.6.8 8.2-.6 1.7-1.6 3.4-2.6 4.5-1.8 2.1-3.2.2-5.8.2-2.4 0-3.8 1.9-5.6-.1C3.9 18 1.5 11.6 4.5 8.3c1.8-2.1 4-2.2 6.1-1.4 1.6.6 1.9.7 3.1.7 1.1 0 2.6-.8 4.6-.3 1.2.3 2.3 1.3 1.9 1.3Z"/></symbol>
  <symbol id="i-android" viewBox="0 0 24 24"><path d="m7 10-3-5m13 5 3-5"/><path fill="currentColor" stroke="none" fill-rule="evenodd" d="M1 18a11 10 0 0 1 22 0Zm5-4a1.1 1.1 0 1 0 2.2 0A1.1 1.1 0 0 0 6 14Zm10 0a1.1 1.1 0 1 0 2.2 0A1.1 1.1 0 0 0 16 14Z"/></symbol>
  <symbol id="i-mac" viewBox="0 0 24 24"><rect x="2" y="4" width="20" height="13" rx="2"/><path d="M12 17v4m-5 0h10"/></symbol>
</svg>'''

MOCK_CSS = r'''
*{box-sizing:border-box}
html{color-scheme:light}
html[data-theme=dark]{color-scheme:dark}
:root{
  --paper:#faf9f6;--wash:#fbf7ef;--line:#e4e2dc;--panel:#fff;--pale:#f6f5f1;
  --ink:#14263b;--muted:#5d6876;--faint:#8b95a1;--action:#d74c20;--action-ink:#fff;
  --bar:72px;--width:min(1160px,86vw);
  --landscape:url("../../../website/public/day.png");
  --kw:#a33669;--num:#b44e13;--fn:#2058ad;--str:#127163;--comment:#65717a;
}
html[data-theme=dark]{
  --paper:#0b111a;--wash:#0a1019;--line:#2b3646;--panel:#121b28;--pale:#161f2d;
  --ink:#f1efe8;--muted:#9baabf;--faint:#7e8ca0;--action:#ff9761;--action-ink:#1a1210;
  --landscape:url("../../../website/public/night.png");
  --kw:#d4a1ff;--num:#ffac7d;--fn:#98c8ff;--str:#8cdec7;--comment:#9baabf;
}
body{margin:0;background:var(--paper);color:var(--ink);font-family:Inter,-apple-system,BlinkMacSystemFont,"Helvetica Neue","PingFang SC","Microsoft YaHei",sans-serif;-webkit-font-smoothing:antialiased}
.icon{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round;flex:none}
a{text-decoration:none;color:inherit}
.top{position:sticky;top:0;z-index:20;height:var(--bar);display:grid;grid-template-columns:1fr auto 1fr;align-items:center;padding-inline:calc((100% - var(--width))/2);background:color-mix(in srgb,var(--paper) 95%,transparent);backdrop-filter:blur(18px);border-bottom:1px solid var(--line)}
.brand{display:flex;align-items:center;justify-self:start}
.brand img{display:block;height:38px;width:auto}
nav{display:flex;align-items:center;gap:32px}
nav a{min-height:46px;display:inline-flex;align-items:center;color:var(--muted);font-size:.97rem;font-weight:520;white-space:nowrap}
nav a[aria-current],nav a:hover{color:var(--action)}
.tools{display:flex;align-items:center;gap:8px;justify-self:end}
.icon-btn{width:44px;height:44px;display:inline-flex;align-items:center;justify-content:center;border:0;background:none;color:var(--muted)}
.icon-btn:hover{background:var(--pale)}
.github{display:inline-flex;align-items:center;gap:7px;margin-left:14px;padding-left:22px;border-left:1px solid var(--line);font-size:.94rem;font-weight:620;color:var(--ink);min-height:46px}
.github .icon{width:18px;height:18px;fill:currentColor;stroke:none}
.menu{display:none}
.hero-band{position:relative;overflow:hidden;background:var(--wash);min-height:620px;display:grid;align-items:center}
.hero-band::before{content:"";position:absolute;inset:0;background:var(--landscape) center center / 100% 100% no-repeat}
.hero-band::after{content:"";position:absolute;inset:0;background:linear-gradient(90deg,var(--wash) 5%,color-mix(in srgb,var(--wash) 92%,transparent) 23%,transparent 60%),linear-gradient(0deg,var(--paper),transparent 14%)}
.hero{position:relative;z-index:1;width:var(--width);margin:auto;padding:48px 0 54px}
.release{font:560 .84rem/1.5 ui-monospace,"SF Mono",monospace;display:flex;align-items:center;gap:9px;color:var(--muted);margin-bottom:16px}
.release::before{content:"";width:8px;height:8px;background:var(--action);border-radius:100%}
h1{margin:0;font-size:clamp(3.25rem,4.8vw,4.65rem);font-weight:800;line-height:1.18;letter-spacing:-.055em;color:var(--ink)}
h1 em{font-style:normal;color:var(--action)}
.desc{max-width:485px;font-size:clamp(1.02rem,1.3vw,1.19rem);line-height:1.85;color:var(--muted);margin:20px 0 28px}
.cta{display:flex;align-items:center;gap:15px;flex-wrap:wrap}
.btn{min-height:49px;padding:0 21px;border-radius:10px;font-size:1rem;font-weight:600;display:inline-flex;align-items:center;gap:9px}
.btn.primary{background:var(--action);color:var(--action-ink)}
.btn.ghost{border:1px solid color-mix(in srgb,var(--ink) 24%,transparent);background:color-mix(in srgb,var(--panel) 58%,transparent);color:var(--ink)}
.btn .icon{width:15px;height:15px;fill:currentColor;stroke:none}
.platforms{display:flex;align-items:center;gap:26px;margin-top:26px;color:var(--muted);font-size:.94rem;font-weight:520}
.platforms span{display:inline-flex;align-items:center;gap:7px}
.platforms .icon{width:19px;height:19px}
.after{background:var(--paper)}
.wrap{width:var(--width);margin:auto;padding:34px 0 0}
.pghead{display:flex;align-items:center;justify-content:space-between;gap:16px;flex-wrap:wrap;margin-bottom:16px}
.pghead h2{display:flex;align-items:center;gap:10px;margin:0;font-size:clamp(1.5rem,2.4vw,2rem);font-weight:720;letter-spacing:-.035em;color:var(--ink)}
.pghead h2 .icon{width:30px;height:30px;color:var(--action);stroke-width:2.2}
.tabs{display:flex;gap:4px;align-items:center}
.tabs span{padding:9px 14px;border-radius:9px;font-size:.9rem;color:var(--muted);min-height:40px;display:inline-flex;align-items:center}
.tabs span.on{background:color-mix(in srgb,var(--action) 14%,transparent);color:var(--action);font-weight:650}
.work{display:grid;grid-template-columns:1.05fr .95fr;border:1px solid var(--line);border-radius:17px 17px 0 0;background:var(--panel);overflow:hidden;min-height:190px}
.code{padding:18px 22px;border-right:1px solid var(--line);font:.91rem/1.78 "SFMono-Regular",Consolas,monospace;color:var(--ink);white-space:pre;overflow:hidden}
.code .kw{color:var(--kw)}.code .fn{color:var(--fn)}.code .num{color:var(--num)}.code .str{color:var(--str)}.code .comment{color:var(--comment)}
.preview{display:grid;place-items:center;padding:18px;background:var(--panel)}
.preview .cardlet{width:78%;max-width:330px;border:1px solid var(--line);border-radius:14px;padding:16px 18px;background:var(--pale);display:flex;flex-direction:column;gap:10px}
.preview .cardlet strong{font-size:1rem}
.preview .cardlet small{color:var(--muted);font-size:.82rem}
.preview .bar{height:34px;border-radius:9px;background:var(--action);display:flex;align-items:center;justify-content:center;color:var(--action-ink);font-size:.86rem;font-weight:600}
@media(max-width:800px){
  :root{--bar:62px;--width:90vw}
  .top{grid-template-columns:1fr auto;padding-inline:5vw}
  nav{display:none}
  .brand img{height:33px}
  .menu{display:inline-flex}
  .github{border:0;padding-left:0;margin-left:0;padding:0 6px;font-size:.88rem}
  .hero-band{min-height:0}
  .hero{padding:30px 0 34px}
  h1{font-size:clamp(2.2rem,9.7vw,3.25rem)}
  .after{display:none}
}
'''

def header_html(theme, case):
    dark = theme == 'dark'
    lockup = f'../lockup/lockup-horizontal' + ('' if case == 'lower' else '-alt') + f'-{theme}.svg'
    label = 'dengui' if case == 'lower' else 'DengUI'
    moon_or_sun = 'i-sun' if dark else 'i-moon'
    icon_btn_label = '切换到浅色' if dark else '切换到深色'
    return f'''<!doctype html>
<html lang="zh-CN" data-theme="{theme}">
<head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>DengUI — header mockup ({theme}, {label})</title>
<style>{MOCK_CSS}</style>
</head>
<body>
{ICON_SYMBOLS}
<header class="top">
  <a class="brand" href="#" aria-label="DengUI 首页"><img src="{lockup}" alt="{label}"></a>
  <nav aria-label="主导航">
    <a href="#" aria-current="page">首页</a><a href="#">Playground</a><a href="#">框架特性</a><a href="#">示例</a><a href="#">文档</a>
  </nav>
  <div class="tools">
    <button class="icon-btn" aria-label="{icon_btn_label}"><svg class="icon" aria-hidden="true"><use href="#{moon_or_sun}"/></svg></button>
    <a class="github" href="#"><svg class="icon" aria-hidden="true"><use href="#i-github"/></svg>GitHub</a>
    <button class="icon-btn menu" aria-label="导航菜单"><svg class="icon" aria-hidden="true"><use href="#i-menu"/></svg></button>
  </div>
</header>
<section class="hero-band">
  <div class="hero">
    <div class="release">v0.8.0-rc.1</div>
    <h1>一次编写，<br><em>四端原生体验</em></h1>
    <p class="desc">用 MoonBit 共享应用逻辑与界面，由 SwiftUI、Jetpack Compose 和浏览器分别渲染。</p>
    <div class="cta">
      <a class="btn primary" href="#">快速开始<svg class="icon" aria-hidden="true"><use href="#i-play"/></svg></a>
      <a class="btn ghost" href="#">打开 Playground</a>
    </div>
    <div class="platforms">
      <span><svg class="icon" aria-hidden="true"><use href="#i-web"/></svg>Web</span>
      <span><svg class="icon" aria-hidden="true"><use href="#i-ios"/></svg>iOS</span>
      <span><svg class="icon" aria-hidden="true"><use href="#i-android"/></svg>Android</span>
      <span><svg class="icon" aria-hidden="true"><use href="#i-mac"/></svg>macOS</span>
    </div>
  </div>
</section>
<section class="after">
  <div class="wrap">
    <div class="pghead">
      <h2><svg class="icon" aria-hidden="true"><use href="#i-play"/></svg>Playground</h2>
      <div class="tabs"><span class="on">Counter</span><span>Reading Journal</span><span>Settings</span><span>Chart</span></div>
    </div>
    <div class="work">
      <div class="code"><span class="comment">// write once — runs on Web, iOS, Android and macOS</span>
<span class="kw">fn</span> <span class="fn">counter</span>() -> @ui.Ui {{
  <span class="kw">let</span> count = <span class="num">0</span>
  @ui.<span class="fn">button</span>(<span class="str">"Count"</span>, on_click=<span class="kw">fn</span>() {{ count += <span class="num">1</span> }})
}}</div>
      <div class="preview"><div class="cardlet"><strong>Live preview</strong><small>Rendered by the host: SwiftUI · Compose · HTML</small><div class="bar">Count: 3</div></div></div>
    </div>
  </div>
</section>
</body>
</html>
'''

README_CSS = r'''
*{box-sizing:border-box}
body{margin:0;background:#dfe5ec;font-family:-apple-system,BlinkMacSystemFont,"Segoe UI","Helvetica Neue","PingFang SC",sans-serif}
.sheet{width:1440px;height:900px;display:grid;grid-template-columns:1fr 1fr}
.half{padding:44px 56px;display:flex;flex-direction:column}
.half.light{background:#ffffff;color:#1f2328}
.half.dark{background:#0d1117;color:#e6edf3}
.k{font-size:12px;letter-spacing:.14em;text-transform:uppercase;font-weight:650;color:#7d8590}
.readme{margin:auto;width:100%;max-width:1040px;display:flex;flex-direction:column;align-items:center;text-align:center;gap:0}
.readme .lock{width:240px;height:auto;display:block}
.readme .tag{font-size:26px;font-weight:650;line-height:1.35;margin:30px 0 14px;letter-spacing:-.01em}
.readme .links{font-size:17px;color:#57606a;display:flex;gap:10px;align-items:center;font-weight:420}
.dark .readme .links{color:#8b949e}
.readme .links a{color:#0969da;text-decoration:none;font-weight:520}
.dark .readme .links a{color:#4493f8}
.readme .rule{width:100%;height:1px;background:#d0d7de;margin:26px 0 0}
.dark .readme .rule{background:#30363d}
.readme .body{font-size:16px;line-height:1.7;color:#57606a;text-align:left;margin-top:22px;max-width:820px}
.dark .readme .body{color:#8b949e}
.note{font-size:12px;letter-spacing:.06em;color:#8b949e;margin-top:26px}
.half.light .note{color:#9aa2ad}
'''

def readme_html(theme):
    lockup = f'../lockup/lockup-horizontal-{theme}.svg'
    return f'''<!doctype html><html lang="en"><head><meta charset="utf-8"><title>README lockup — {theme}</title><style>{README_CSS}</style></head>
<body><div class="sheet">
  <div class="half light">
    <div class="k">README · light</div>
    <div class="readme">
      <img class="lock" src="{lockup}" alt="dengui">
      <div class="tag">One MoonBit UI for Web, iOS, Android and macOS</div>
      <div class="links"><a href="#">Quick start</a> · <a href="#">Guides</a> · <a href="#">Playground</a> · <a href="#">Road to 1.0</a></div>
      <div class="rule"></div>
      <div class="body">Write the model, events and page once in MoonBit. Dengui renders the page with SwiftUI on Apple platforms, Jetpack Compose on Android and HTML on the Web.</div>
    </div>
    <div class="note">Outlined SVG lockup at 240 px wide · dark variant via prefers-color-scheme</div>
  </div>
  <div class="half dark">
    <div class="k">README · dark</div>
    <div class="readme">
      <img class="lock" src="../lockup/lockup-horizontal-dark.svg" alt="dengui">
      <div class="tag">One MoonBit UI for Web, iOS, Android and macOS</div>
      <div class="links"><a href="#">Quick start</a> · <a href="#">Guides</a> · <a href="#">Playground</a> · <a href="#">Road to 1.0</a></div>
      <div class="rule"></div>
      <div class="body">Write the model, events and page once in MoonBit. Dengui renders the page with SwiftUI on Apple platforms, Jetpack Compose on Android and HTML on the Web.</div>
    </div>
    <div class="note">Lockup at 240 px wide · cream wordmark, amber tittle, dark mark</div>
  </div>
</div></body></html>
'''

def shot(html, png, w, h, scale=2, transparent=False):
    cmd = [CHROME, '--headless=new', '--disable-gpu', '--hide-scrollbars', '--no-sandbox',
           f'--force-device-scale-factor={scale}', f'--window-size={w},{h}',
           f'--screenshot={os.path.abspath(png)}']
    if transparent:
        cmd.append('--default-background-color=00000000')
    cmd.append('file://' + os.path.abspath(html))
    r = subprocess.run(cmd, capture_output=True, text=True)
    if not os.path.exists(png):
        print('SCREENSHOT FAILED', html, r.stderr[-400:])

def main():
    os.makedirs(MOCK, exist_ok=True)
    for theme in ('light', 'dark'):
        for case in ('lower', 'mixed'):
            hp = f'{MOCK}/_header-{theme}-{case}.html'
            open(hp, 'w').write(header_html(theme, case))
            shot(hp, f'{MOCK}/header-{theme}-{case}.png', 1440, 900)
    open(f'{MOCK}/_readme.html', 'w').write(readme_html('light'))
    shot(f'{MOCK}/_readme.html', f'{MOCK}/readme-lockup.png', 1440, 900)
    print('mockups rendered')

if __name__ == '__main__':
    main()
