import fs from 'node:fs';
import path from 'node:path';
import { CANDS, inlineSvg } from './marks.mjs';
const HERE = path.dirname(new URL(import.meta.url).pathname);
const OUT = path.join(HERE, '..', 'build');
const WM = '../../../wordmark/wordmark/';
const list = CANDS.filter(c => c.slug === 'R1-d-fan' || c.slug === 'R1L-d-fan-layers');
let html = '<!doctype html><meta charset="utf-8"><style>html,body{margin:0;background:#fbf7ef;font:13px -apple-system,Inter,sans-serif;color:#0E1B2A}body{padding:24px;width:1200px}.grid{display:grid;grid-template-columns:repeat(2,1fr);gap:18px}.card{border:1px solid #e4e2dc;border-radius:16px;overflow:hidden;background:#fff}.hd{padding:12px 16px;font-weight:700;font-size:14px;border-bottom:1px solid #eee}.pane{display:flex;gap:14px;align-items:flex-end;padding:14px}.light{background:#fbf7ef}.dark{background:#0B111A}.big{width:260px;height:260px;flex:none}.sizes{display:flex;align-items:flex-end;gap:8px;flex-wrap:wrap}.sizes span{display:flex;flex-direction:column;align-items:center;gap:3px}.sizes em{font-size:9px;opacity:.45;font-style:normal}.hd2{padding:10px 16px 2px;font-size:11px;letter-spacing:.1em;text-transform:uppercase;opacity:.5}.lock{display:flex;align-items:center;gap:9px;padding:8px 16px 14px}.lock.l{background:#fbf7ef}.lock.d{background:#0B111A}.hdr{height:64px;display:flex;align-items:center;gap:16px;padding:0 18px;border-radius:12px;margin:0 16px 14px}.hdr.l{background:#faf9f6;border:1px solid #e4e2dc}.hdr.d{background:#0B111A;border:1px solid #2b3646}.hdr .wm{height:27px;width:auto}.hdr .nav{margin-left:auto;display:flex;gap:20px;font-size:13px;opacity:.6}</style><h2>Layered D fan (S1 simplified) — check</h2><div class="grid">';
let u = 0;
for (const c of list) {
  html += '<div class="card"><div class="hd">' + c.slug + '</div>';
  html += '<div class="hd2">light</div><div class="pane light"><div class="big">' + inlineSvg(c, 'light', 260, 'l' + (++u)) + '</div><div class="sizes">' + [128, 64, 48, 32, 24, 16].map(s => '<span>' + inlineSvg(c, 'light', s, 'l' + (++u)) + '<em>' + s + '</em></span>').join('') + '</div></div>';
  html += '<div class="hd2">night</div><div class="pane dark"><div class="big">' + inlineSvg(c, 'dark', 260, 'd' + (++u)) + '</div><div class="sizes">' + [128, 64, 48, 32, 24, 16].map(s => '<span>' + inlineSvg(c, 'dark', s, 'd' + (++u)) + '<em>' + s + '</em></span>').join('') + '</div></div>';
  html += '<div class="hd2">38px header lockup</div><div class="lock l"><div class="hdr l">' + inlineSvg(c, 'light', 38, 'hl' + (++u)) + '<img class="wm" src="' + WM + 'wordmark-lower-light.svg"><div class="nav"><span>Docs</span><span>Components</span><span>Playground</span><span>GitHub</span></div></div></div>';
  html += '<div class="lock d"><div class="hdr d">' + inlineSvg(c, 'dark', 38, 'hd' + (++u)) + '<img class="wm" src="' + WM + 'wordmark-lower-dark.svg"><div class="nav"><span>Docs</span><span>Components</span><span>Playground</span><span>GitHub</span></div></div></div>';
  html += '</div>';
}
html += '</div>';
fs.writeFileSync(path.join(OUT, 'v2-previewL.html'), html);
console.log('wrote previewL');
