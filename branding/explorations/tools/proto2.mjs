import fs from 'node:fs';
import path from 'node:path';
const HERE = path.dirname(new URL(import.meta.url).pathname);
const OUT = path.join(HERE, '..', 'build');
fs.mkdirSync(OUT, { recursive: true });

const INK = '#0E1B2A', PAPER = '#F4E7CE', AMBER = '#FFB13B', VERM = '#E2532A';
const H = { x: 21, y: 32 };

// ---- sampled D-bowl boundary (right of the stem) ----
const B = [];
const push = (x, y) => B.push([x, y]);
const cubic = (p0, p1, p2, p3, t) => {
  const u = 1 - t;
  return [u*u*u*p0[0] + 3*u*u*t*p1[0] + 3*u*t*t*p2[0] + t*t*t*p3[0],
          u*u*u*p0[1] + 3*u*u*t*p1[1] + 3*u*t*t*p2[1] + t*t*t*p3[1]];
};
for (let i = 0; i <= 8; i++) push(21 + 13 * i / 8, 8);
for (let i = 0; i <= 80; i++) push(...cubic([34,8],[47,8],[56,17],[56,32], i/80));
for (let i = 0; i <= 80; i++) push(...cubic([56,32],[56,47],[47,56],[34,56], i/80));
for (let i = 0; i <= 8; i++) push(34 - 13 * i / 8, 56);
for (let i = 0; i <= 8; i++) push(21, 56 - 48 * i / 8);

function rayHit(theta) {
  const dx = Math.cos(theta), dy = Math.sin(theta);
  let best = -1;
  for (let i = 0; i < B.length - 1; i++) {
    const [ax, ay] = B[i], [bx, by] = B[i+1];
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
const P = (theta, t) => { const p = pt(theta, t); return n(p[0]) + ' ' + n(p[1]); };
const D2R = Math.PI / 180;

// cut / wedge path with apex at hinge; rim = ink margin left at the outer end
function wedge(thetaDeg, halfDeg, rim, bulge = 1.18) {
  const th = thetaDeg * D2R, a = halfDeg * D2R;
  const t1 = rayHit(th - a) - rim;
  const t2 = rayHit(th + a) - rim;
  const tm = rayHit(th) - rim * 0.25;
  return 'M21 32L' + P(th - a, t1) + 'Q' + P(th, tm * bulge) + ' ' + P(th + a, t2) + 'Z';
}

// blade region between two angles, from hub radius r0 to the D boundary
function blade(theta1Deg, theta2Deg, r0 = 0, inset = 0) {
  const t1 = theta1Deg * D2R, t2 = theta2Deg * D2R;
  const steps = 10;
  let d = '';
  const pStart = P(t1, r0);
  d += 'M' + pStart;
  // outer boundary arc
  for (let i = 1; i <= steps; i++) {
    const th = t1 + (t2 - t1) * i / steps;
    d += 'L' + P(th, rayHit(th) - inset);
  }
  // back to hub along theta2 then close
  d += 'L' + P(t2, r0) + 'Z';
  return d;
}

function defsCommon(id, opts = {}) {
  return '<radialGradient id="g' + id + '" gradientUnits="userSpaceOnUse" cx="21" cy="32" r="34">' +
    '<stop offset="0" stop-color="' + (opts.s0 || '#FFE9BC') + '"/><stop offset=".2" stop-color="' + (opts.s1 || '#FFC766') + '"/>' +
    '<stop offset=".55" stop-color="' + (opts.s2 || '#FFB13B') + '"/><stop offset="1" stop-color="' + (opts.s3 || '#EF9129') + '"/></radialGradient>';
}

const BOWL = 'M34 8C47 8 56 17 56 32C56 47 47 56 34 56L21 56L21 8Z';
const SPINE = '<rect x="8" y="8" width="13" height="48" rx="3.5" fill="' + INK + '"/>';

function glowCircle(id, r = 16, o = .55) {
  return '<circle cx="21" cy="32" r="' + r + '" fill="url(#g' + id + ')" opacity="' + o + '"/>';
}

function baseFan(id, cuts, cup = {}) {
  const { rim = 0, core = 3.2, coreFill = 'url(#g' + id + ')', bowlFill = INK, spineFill = INK, halfMul = 1 } = cup;
  let s = '';
  s += '<path d="' + BOWL + '" fill="' + bowlFill + '"/>';
  for (const [th, half, r = rim] of cuts) s += '<path d="' + wedge(th, half * halfMul, r) + '" fill="' + (cup.cutFill || 'url(#g' + id + ')') + '"/>';
  if (core > 0) s += '<circle cx="21" cy="32" r="' + core + '" fill="' + coreFill + '"/>';
  return s;
}

const experiments = [];
function add(name, desc, dark, light) { experiments.push({ name, desc, dark, light }); }

// 1 Gutter Fan
{
  const id = 'e1';
  let defs = defsCommon(id);
  let light = SPINE + baseFan(id, [[-58,2.5],[-20,2.5],[20,2.5],[58,2.5]], { core: 3.4 });
  let dark = '<rect x="8" y="8" width="13" height="48" rx="3.5" fill="' + PAPER + '"/>' + baseFan(id, [[-58,2.5],[-20,2.5],[20,2.5],[58,2.5]], { core: 3.4, bowlFill: PAPER, cutFill: '#F0912A' });
  add('1 · Gutter Fan', 'Solid ink D, 4 amber cuts from hinge, glowing core', { defs, body: dark }, { defs, body: light });
}
// 2 Fan with central open wedge
{
  const id = 'e2';
  let defs = defsCommon(id);
  let cuts = [[0,6.2],[-40,2.2],[40,2.2],[-68,2.0],[68,2.0]];
  let light = SPINE + baseFan(id, cuts, { core: 3.2 });
  let dark = '<rect x="8" y="8" width="13" height="48" rx="3.5" fill="' + PAPER + '"/>' + baseFan(id, cuts, { core: 3.2, bowlFill: PAPER, cutFill: '#F0912A' });
  add('2 · Open Wedge Fan', 'Wider central opening; pages fanned around it', { defs, body: dark }, { defs, body: light });
}
// 3 Crack of Light (narrow fan of pages at gutter)
{
  const id = 'e3';
  let defs = defsCommon(id);
  let cuts = [[-8,1.5],[-4,1.5],[0,1.5],[4,1.5],[8,1.5]];
  let light = SPINE + baseFan(id, cuts, { core: 3.0 });
  let dark = '<rect x="8" y="8" width="13" height="48" rx="3.5" fill="' + PAPER + '"/>' + baseFan(id, cuts, { core: 3.0, bowlFill: PAPER, cutFill: '#F0912A' });
  add('3 · Crack of Light', 'Book barely open: narrow 5-page fan of light at gutter', { defs, body: dark }, { defs, body: light });
}
// 4 Crack wider
{
  const id = 'e4';
  let defs = defsCommon(id);
  let cuts = [[-16,1.8],[-8,1.8],[0,1.8],[8,1.8],[16,1.8]];
  let light = SPINE + baseFan(id, cuts, { core: 3.2 });
  let dark = '<rect x="8" y="8" width="13" height="48" rx="3.5" fill="' + PAPER + '"/>' + baseFan(id, cuts, { core: 3.2, bowlFill: PAPER, cutFill: '#F0912A' });
  add('4 · Open Folio', 'Wider ±16° opening: 5 lit page slivers', { defs, body: dark }, { defs, body: light });
}
// 5 Fold Glow (amber bowl, ink cuts)
{
  const id = 'e5';
  let defs = defsCommon(id, { s0: '#FFF6E3', s1: '#FFE0A3', s2: '#FFC05C', s3: '#FFA932' });
  let body = '<path d="' + BOWL + '" fill="url(#g' + id + ')"/>';
  body += '<path d="' + wedge(-58, 2.6, 0) + '" fill="' + INK + '"/><path d="' + wedge(-20, 2.6, 0) + '" fill="' + INK + '"/><path d="' + wedge(20, 2.6, 0) + '" fill="' + INK + '"/><path d="' + wedge(58, 2.6, 0) + '" fill="' + INK + '"/>';
  body += '<circle cx="21" cy="32" r="3.4" fill="#FFF3D8"/>';
  let light = SPINE + body;
  let dark = '<rect x="8" y="8" width="13" height="48" rx="3.5" fill="' + PAPER + '"/>' + body;
  add('5 · Fold Glow', 'Lit amber bowl, thin ink creases, dark cover', { defs, body: dark }, { defs, body: light });
}
// 6 Unbound blades (transparent gaps + glow behind)
{
  const id = 'e6';
  let defs = defsCommon(id);
  // amber glow blob behind hub
  let back = '<circle cx="21" cy="32" r="17" fill="url(#g' + id + ')" opacity=".95"/>';
  // ink D with angular gaps cut out (mask)
  let gaps = [[-55,4],[-19,4],[19,4],[55,4]];
  let mask = '<mask id="m' + id + '"><rect width="64" height="64" fill="white"/><path d="' + BOWL + '" fill="white"/>';
  for (const [th, half] of gaps) mask += '<path d="' + wedge(th, half, 0) + '" fill="black"/>';
  mask += '</mask>';
  defs = defs + mask;
  let body = back + SPINE + '<path d="' + BOWL + '" fill="' + INK + '" mask="url(#m' + id + ')"/>';
  // glowing hub dot on top
  body += '<circle cx="21" cy="32" r="3.2" fill="url(#g' + id + ')"/>';
  let light = body;
  let darkBody = back + '<rect x="8" y="8" width="13" height="48" rx="3.5" fill="' + PAPER + '"/>' + '<path d="' + BOWL + '" fill="' + PAPER + '" mask="url(#m' + id + ')"/>' + '<circle cx="21" cy="32" r="3.2" fill="' + AMBER + '"/>';
  add('6 · Unbound', 'D bowl split into separate ink blades; light between pages', { defs, body: darkBody }, { defs, body: light });
}
// 7 Card fan: amber D behind, ink page cards on top
{
  const id = 'e7';
  let defs = defsCommon(id);
  let back = '<path d="' + BOWL + '" fill="url(#g' + id + ')"/>';
  let cards = '';
  const angles = [-72, -36, 0, 36, 72];
  for (const th of angles) {
    const L = rayHit(th * D2R) - 1.2;
    const w = 9.6;
    cards += '<rect x="' + n(H.x + 1.0) + '" y="' + n(H.y - w / 2) + '" width="' + n(L - 1.0) + '" height="' + w + '" rx="2.6" fill="' + INK + '" transform="rotate(' + th + ' ' + H.x + ' ' + H.y + ')"/>';
  }
  let light = SPINE + back + cards + '<circle cx="21" cy="32" r="3.4" fill="url(#g' + id + ')"/>';
  let darkC = '';
  for (const th of angles) {
    const L = rayHit(th * D2R) - 1.2;
    const w = 9.6;
    darkC += '<rect x="' + n(H.x + 1.0) + '" y="' + n(H.y - w / 2) + '" width="' + n(L - 1.0) + '" height="' + w + '" rx="2.6" fill="' + PAPER + '" transform="rotate(' + th + ' ' + H.x + ' ' + H.y + ')"/>';
  }
  let dark = '<rect x="8" y="8" width="13" height="48" rx="3.5" fill="' + PAPER + '"/>' + back + darkC + '<circle cx="21" cy="32" r="3.4" fill="url(#g' + id + ')"/>';
  add('7 · Card Fan', 'Ink page cards fanned over an amber D; rounded page tips', { defs, body: dark }, { defs, body: light });
}

function svgOf(exp, mode, size = 0) {
  // mode 'light' uses cream bg for transparent gaps; 'dark' uses navy bg
  const bg = mode === 'light' ? '#fbf7ef' : '#0B111A';
  const body = mode === 'light' ? exp.light.body : exp.dark.body;
  const defs = mode === 'light' ? exp.light.defs : exp.dark.defs;
  const sizeAttr = size ? ' width="' + size + '" height="' + size + '"' : '';
  return '<svg xmlns="http://www.w3.org/2000/svg"' + sizeAttr + ' viewBox="0 0 64 64"><defs>' + defs + '</defs>' + (size ? '' : '') + body + '</svg>';
}

function page(mode) {
  let html = '<!doctype html><meta charset="utf-8"><style>' +
    'body{margin:0;background:' + (mode === 'light' ? '#fbf7ef' : '#0B111A') + ';font:13px -apple-system,Inter,sans-serif;color:' + (mode === 'light' ? INK : PAPER) + ';padding:24px}' +
    'h2{margin:0 0 16px;font-size:18px;font-weight:650;letter-spacing:-.02em}' +
    '.grid{display:grid;grid-template-columns:repeat(3,1fr);gap:16px}' +
    '.card{background:' + (mode === 'light' ? '#fff' : '#121B28') + ';border:1px solid ' + (mode === 'light' ? '#e4e2dc' : '#2b3646') + ';border-radius:14px;padding:14px 16px 16px}' +
    '.name{font-weight:650;font-size:13.5px;margin-bottom:2px}.desc{opacity:.65;font-size:11.5px;margin-bottom:10px;height:15px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}' +
    '.row{display:flex;align-items:center;gap:18px}.big{flex:none}.sizes{display:flex;align-items:flex-end;gap:10px;flex-wrap:wrap}' +
    '.sizes > span{display:inline-flex;flex-direction:column;align-items:center;gap:3px}.sizes em{font-style:normal;font-size:9px;opacity:.45}' +
    '</style><h2>DengUI book-lamp D — construction experiments (' + mode + ')</h2><div class="grid">';
  for (const e of experiments) {
    const big = svgOf(e, mode, 150);
    const small = [64, 48, 32, 24, 16].map(px => '<span>' + svgOf(e, mode, px) + '<em>' + px + '</em></span>').join('');
    html += '<div class="card"><div class="name">' + e.name + '</div><div class="desc">' + e.desc + '</div><div class="row"><div class="big">' + big + '</div><div class="sizes">' + small + '</div></div></div>';
  }
  html += '</div>';
  return html;
}
fs.writeFileSync(path.join(OUT, 'proto2-light.html'), page('light'));
fs.writeFileSync(path.join(OUT, 'proto2-dark.html'), page('dark'));
console.log('wrote proto2 pages');
