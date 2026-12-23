import fs from 'node:fs';
import path from 'node:path';
const HERE = path.dirname(new URL(import.meta.url).pathname);
const OUT = path.join(HERE, '..', 'build');

const ink = '#0E1B2A';
const amber = '#FFB13B';
const paper = '#F4E7CE';

// ---------- geometry ----------
const H = { x: 21, y: 32 };
const bowlBoundary = [];
const push = (x, y) => bowlBoundary.push([x, y]);
const cubic = (p0, p1, p2, p3, t) => {
  const u = 1 - t;
  return [
    u*u*u*p0[0] + 3*u*u*t*p1[0] + 3*u*t*t*p2[0] + t*t*t*p3[0],
    u*u*u*p0[1] + 3*u*u*t*p1[1] + 3*u*t*t*p2[1] + t*t*t*p3[1],
  ];
};
for (let i = 0; i <= 10; i++) push(21 + 13 * i / 10, 8);
for (let i = 0; i <= 60; i++) push(...cubic([34,8],[47,8],[56,17],[56,32], i/60));
for (let i = 0; i <= 60; i++) push(...cubic([56,32],[56,47],[47,56],[34,56], i/60));
for (let i = 0; i <= 10; i++) push(34 - 13 * i / 10, 56);
// left edge back up
for (let i = 0; i <= 10; i++) push(21, 56 - 48 * i / 10);

function rayHit(theta) {
  const dx = Math.cos(theta), dy = Math.sin(theta);
  let best = -1;
  for (let i = 0; i < bowlBoundary.length - 1; i++) {
    const [ax, ay] = bowlBoundary[i], [bx, by] = bowlBoundary[i+1];
    const ex = bx - ax, ey = by - ay;
    const den = dx * ey - dy * ex;
    if (Math.abs(den) < 1e-9) continue;
    const t = ((ax - H.x) * ey - (ay - H.y) * ex) / den;
    const u = ((ax - H.x) * dy - (ay - H.y) * dx) / den;
    if (t > 1e-4 && u >= -1e-6 && u <= 1 + 1e-6 && t > best) best = t;
  }
  return best;
}
const pt = (theta, t) => [H.x + Math.cos(theta) * t, H.y + Math.sin(theta) * t];
const n = (v) => Math.round(v * 100) / 100;

function cutPath(thetaDeg, halfDeg, rim) {
  const th = thetaDeg * Math.PI / 180, a = halfDeg * Math.PI / 180;
  const t1 = rayHit(th - a) - rim;
  const t2 = rayHit(th + a) - rim;
  const tm = rayHit(th) - rim * 0.35;
  const p1 = pt(th - a, t1), p2 = pt(th + a, t2), pm = pt(th, tm);
  return 'M' + H.x + ' ' + H.y + 'L' + n(p1[0]) + ' ' + n(p1[1]) + 'Q' + n(pm[0]) + ' ' + n(pm[1]) + ' ' + n(p2[0]) + ' ' + n(p2[1]) + 'Z';
}

function fanD(opts) {
  const { cuts, rim = 0, core = 3.2, bowlFill = ink, spineFill = ink, glow = amber, ids = 'x', glowFx = false, coreColor = glow, spineDetail = '' } = opts;
  let defs = '';
  let body = '';
  if (glowFx) {
    defs += '<radialGradient id="g' + ids + '" gradientUnits="userSpaceOnUse" cx="21" cy="32" r="34"><stop offset="0" stop-color="#FFE9BC"/><stop offset=".22" stop-color="#FFC766"/><stop offset=".6" stop-color="#FFB13B"/><stop offset="1" stop-color="#F0912A"/></radialGradient>';
  }
  const fill = glowFx ? 'url(#g' + ids + ')' : glow;
  const bowl = 'M34 8C47 8 56 17 56 32C56 47 47 56 34 56L21 56L21 8Z';
  if (glowFx) {
    // a soft halo for hero variants
    defs += '<filter id="halo' + ids + '" x="-40%" y="-40%" width="180%" height="180%"><feGaussianBlur stdDeviation="2.4"/></filter>';
    body += '<circle cx="24" cy="32" r="15" fill="#FFB13B" opacity=".40" filter="url(#halo' + ids + ')"/>';
  }
  body += '<rect x="8" y="8" width="13" height="48" rx="3.5" fill="' + spineFill + '"/>';
  body += spineDetail;
  body += '<path d="' + bowl + '" fill="' + bowlFill + '"/>';
  for (const c of cuts) body += '<path d="' + cutPath(c[0], c[1], rim) + '" fill="' + fill + '"/>';
  if (core > 0) body += '<circle cx="21" cy="32" r="' + core + '" fill="' + coreColor + '"/>';
  return { defs, body };
}

const variants = [
  { name: 'a — 4 cuts, open to edge, 5 blades', cuts: [[-58,2.5],[-20,2.5],[20,2.5],[58,2.5]], rim: 0, core: 3.4, glowFx: true },
  { name: 'b — 4 cuts, closed (2.2 rim)', cuts: [[-58,2.5],[-20,2.5],[20,2.5],[58,2.5]], rim: 2.2, core: 3.4, glowFx: true },
  { name: 'c — central open wedge + side slits', cuts: [[0,6.5],[-40,2.2],[40,2.2],[-68,2.0],[68,2.0]], rim: 0, core: 3.2, glowFx: true },
  { name: 'd — central wedge, closed rim', cuts: [[0,6.5],[-40,2.2],[40,2.2],[-68,2.0],[68,2.0]], rim: 2.4, core: 3.2, glowFx: true },
  { name: 'e — 3 cuts, open (4 blades)', cuts: [[-45,3],[-15,2.5],[15,2.5],[45,3]], rim: 0, core: 3.6, glowFx: true },
  { name: 'f — 4 cuts open, no core circle', cuts: [[-58,2.5],[-20,2.5],[20,2.5],[58,2.5]], rim: 0, core: 0, glowFx: true },
  { name: 'g — 4 cuts closed, flat amber', cuts: [[-58,2.5],[-20,2.5],[20,2.5],[58,2.5]], rim: 2.2, core: 3.0, glowFx: false },
  { name: 'h — central wedge open, 3 cuts only', cuts: [[0,6],[-52,2.2],[52,2.2]], rim: 0, core: 3.2, glowFx: true },
];

function svg(v, i, bg) {
  const { defs, body } = fanD({ ...v, ids: 'v' + i });
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><defs>' + defs + '</defs>' + body + '</svg>';
}

let html = '<!doctype html><meta charset="utf-8"><style>body{margin:0;background:#fbf7ef;font:13px -apple-system,Inter,sans-serif;color:#0E1B2A;padding:28px}h3{margin:0 0 10px;font-weight:600} .grid{display:grid;grid-template-columns:repeat(4,1fr);gap:24px}.card{background:#fff;border:1px solid #e4e2dc;border-radius:14px;padding:16px}.row{display:flex;align-items:center;gap:14px}.big{width:160px;height:160px}.sizes{display:flex;align-items:flex-end;gap:12px}.sizes svg{display:block} .dark{background:#0B111A;color:#F4E7CE;border-color:#2b3646}</style><h2>Gutter Fan geometry variants</h2><div class="grid">';
variants.forEach((v, i) => {
  const s = svg(v, i);
  html += '<div class="card"><h3>' + v.name + '</h3><div class="row"><div class="big">' + s.replace('<svg ', '<svg width="160" height="160" ') + '</div><div class="sizes">' + [64,48,32,24,16].map(px => s.replace('<svg ', '<svg width="' + px + '" height="' + px + '" ')).join('') + '</div></div></div>';
});
html += '</div>';
fs.writeFileSync(path.join(OUT, 'proto-fan.html'), html);
fs.writeFileSync(path.join(OUT, 'proto-fan.json'), JSON.stringify(variants, null, 2));
console.log('wrote proto-fan.html');
