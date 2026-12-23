import fs from 'node:fs';
import path from 'node:path';
import { SCANDS, build } from './s1.mjs';
const HERE = path.dirname(new URL(import.meta.url).pathname);
const ROOT = path.resolve(HERE, '..');
const FINAL = path.join(ROOT, 'final');
fs.mkdirSync(path.join(FINAL, 'alt'), { recursive: true });
const D2R = Math.PI / 180;
const primary = SCANDS[1]; // S1B
const alt = SCANDS[0];     // S1A

function sampleBBox(o) {
  var pts = [];
  o.layers.forEach(function (L) {
    for (var a = -90; a <= 90; a += 4) {
      var r = L.R + L.arc / 2;
      var x = 36 + Math.cos(a * D2R) * r, y = 100 + Math.sin(a * D2R) * r;
      var X = (x - 36) * L.sx;
      var yy = y + X * Math.tan(L.sh * D2R) + L.dy;
      pts.push([36 + X + L.dx, yy]);
    }
    pts.push([36 + L.dx, 100 - L.R + L.dy], [36 + L.dx, 100 + L.R + L.dy]);
  });
  [[0, -4], [20, -4], [0, 202], [20, 202], [7, -12], [27, -12], [22, 6], [36, 6], [22, 194], [36, 194], [43, -2], [43, 192], [14, -10], [34, -10]].forEach(function (p) { pts.push(p); });
  var c = Math.cos(o.rot * D2R), sn = Math.sin(o.rot * D2R), x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
  pts.forEach(function (p) {
    var dx = (p[0] - 69) * o.s, dy = (p[1] - 100) * o.s;
    var x = o.tx + dx * c - dy * sn, y = o.ty + dx * sn + dy * c;
    x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y);
  });
  return { x0: +x0.toFixed(2), y0: +y0.toFixed(2), x1: +x1.toFixed(2), y1: +y1.toFixed(2), w: +(x1 - x0).toFixed(2), h: +(y1 - y0).toFixed(2) };
}
const BB = sampleBBox(primary.opt);
const BBA = sampleBBox(alt.opt);
const info = { viewBox: '0 0 64 64', primary: 'S1B', solidBBox: BB, aspect: +(BB.w / BB.h).toFixed(3), clearSpace: +(BB.h * 0.5).toFixed(2), altS1A: BBA };
fs.writeFileSync(path.join(FINAL, 'bbox.json'), JSON.stringify(info, null, 2));
console.log(JSON.stringify(info));

// preserve previous R1L face-on pair as alt/d-fan
['mark-day.svg', 'mark-night.svg'].forEach(function (f) {
  var old = path.join(FINAL, f);
  if (fs.existsSync(old)) fs.renameSync(old, path.join(FINAL, 'alt', 'dfan-' + f));
});

function rootSvg(cand, day, uid) {
  var mode = day === 'day' ? 'light' : 'dark';
  var t = mode === 'light' ? null : null;
  // import themes indirectly: use s1Svg via dynamic? replicate: build needs theme; use s1Svg export instead
  return null;
}
// use s1Svg exported helper for standalone files
var s1mod = fs.readFileSync(path.join(HERE, 's1.mjs'), 'utf8');
if (!s1mod.includes('export function s1Svg')) throw new Error('s1Svg missing');
var m = await import('./s1.mjs');
['day', 'night'].forEach(function (day) {
  var mode = day === 'day' ? 'light' : 'dark';
  var svg = m.s1Svg(primary, mode, 64, 'dg_s1_' + day);
  svg = svg.replace('<svg ', '<svg role="img" aria-label="DengUI mark — fanned D book (' + day + ')" ').replace('><defs>', '><title>DengUI — fanned D book lamp (' + day + ')</title><defs>');
  fs.writeFileSync(path.join(FINAL, 'mark-' + day + '.svg'), svg + '\n');
  var svgA = m.s1Svg(alt, mode, 64, 'dg_s1a_' + day);
  svgA = svgA.replace('<svg ', '<svg role="img" aria-label="DengUI alternate mark — fanned D book 4 layers (' + day + ')" ').replace('><defs>', '><title>DengUI — alternate fanned D book lamp (' + day + ')</title><defs>');
  fs.writeFileSync(path.join(FINAL, 'alt', 'mark-alt-s1a-' + day + '.svg'), svgA + '\n');
});
// micro copies (current flat D) + icon tile
var MK = path.resolve(ROOT, '../../mark');
fs.copyFileSync(path.join(MK, 'dengui-mark.svg'), path.join(FINAL, 'mark-micro-day.svg'));
fs.copyFileSync(path.join(MK, 'dengui-mark-night.svg'), path.join(FINAL, 'mark-micro-night.svg'));
fs.copyFileSync(path.join(MK, 'dengui-icon.svg'), path.join(FINAL, 'mark-micro-tile.svg'));

// lockup mocks
function innerOf(file) {
  var s = fs.readFileSync(file, 'utf8');
  var mv = s.match(/viewBox="([^"]+)"/);
  var i = s.indexOf('>', s.indexOf('<svg'));
  var j = s.lastIndexOf('</svg>');
  return { viewBox: mv ? mv[1] : '0 0 64 64', inner: s.slice(i + 1, j) };
}
function lockup(day) {
  var mode = day === 'day' ? 'light' : 'dark';
  var markFile = fs.readFileSync(path.join(FINAL, 'mark-' + day + '.svg'), 'utf8');
  var markInner = markFile.slice(markFile.indexOf('>', markFile.indexOf('<svg')) + 1, markFile.lastIndexOf('</svg>'));
  var wm = innerOf(path.resolve(ROOT, '../../wordmark/wordmark/wordmark-lower-' + mode + '.svg'));
  var k = 64 / BB.h, visW = BB.w * k, gap = 16, wmH = 56, wmW = wmH * (3182.45 / 1063.72);
  var wmX = 4 + visW + gap, wmY = 4 + (64 - wmH) / 2, W = wmX + wmW + 4;
  var markX = 4 - BB.x0 * k, markY = 4 - BB.y0 * k;
  var s = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' + W.toFixed(2) + ' 72" role="img" aria-label="dengui lockup mock">' +
    '<title>dengui — horizontal lockup mock (' + day + ')</title>' +
    '<svg x="' + markX.toFixed(2) + '" y="' + markY.toFixed(2) + '" width="' + (64 * k).toFixed(2) + '" height="' + (64 * k).toFixed(2) + '" viewBox="0 0 64 64">' + markInner + '</svg>' +
    '<svg x="' + wmX.toFixed(2) + '" y="' + wmY.toFixed(2) + '" width="' + wmW.toFixed(2) + '" height="' + wmH + '" viewBox="' + wm.viewBox + '">' + wm.inner + '</svg></svg>';
  return { svg: s, W: W, visW: visW };
}
['day', 'night'].forEach(function (d) {
  var lk = lockup(d);
  fs.writeFileSync(path.join(FINAL, 'lockup-mock-' + d + '.svg'), lk.svg + '\n');
  console.log('lockup', d, 'W', lk.W.toFixed(2), 'visibleMarkW', lk.visW.toFixed(2));
});
console.log(fs.readdirSync(FINAL).sort().join(', '));
