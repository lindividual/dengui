import fs from 'node:fs';
import path from 'node:path';
import { CANDS, inlineSvg } from './marks.mjs';
const HERE = path.dirname(new URL(import.meta.url).pathname);
const ROOT = path.resolve(HERE, '..');
const FINAL = path.join(ROOT, 'final');
fs.mkdirSync(FINAL, { recursive: true });
const cand = CANDS.find(c => c.slug === 'R1L-d-fan-layers');
const D2R = Math.PI / 180;

// ---------- bbox (solid D, excludes the soft floor shadow) ----------
function coverPts() {
  var p = [[0, 14], [0, 100], [0, 186], [14, 0], [36, 0], [36, 200], [14, 200]];
  for (var a = -90; a <= 90; a += 2) p.push([36 + Math.cos(a * D2R) * 100, 100 + Math.sin(a * D2R) * 100]);
  return p;
}
function bbox(o) {
  var pts = [];
  var base = coverPts();
  base.forEach(function (p) { pts.push(p); });
  base.forEach(function (p) { pts.push([p[0] + o.shift[0], p[1] + o.shift[1]]); });
  (o.layers || []).forEach(function (L) {
    base.forEach(function (p) {
      var X = (p[0] - 36) * L[3];
      pts.push([36 + X + L[0], p[1] + X * Math.tan(L[2] * D2R) + L[1]]);
    });
  });
  var U = o.spineUp;
  pts.push([U[0], U[1]], [U[0] + 35, U[1]], [U[0] + 35, U[1] + 200], [U[0] + 35 + 6, U[1]], [U[0] + 35 + 6, U[1] + 200]);
  var c = Math.cos(o.rot * D2R), s = Math.sin(o.rot * D2R);
  var x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
  pts.forEach(function (p) {
    var dx = (p[0] - 69) * o.s, dy = (p[1] - 100) * o.s;
    var x = o.tx + dx * c - dy * s, y = o.ty + dx * s + dy * c;
    x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y);
  });
  return { x0: +x0.toFixed(2), y0: +y0.toFixed(2), x1: +x1.toFixed(2), y1: +y1.toFixed(2), w: +(x1 - x0).toFixed(2), h: +(y1 - y0).toFixed(2) };
}
var BB = bbox(cand.opt);
var info = { viewBox: '0 0 64 64', solidBBox: BB, aspect: +(BB.w / BB.h).toFixed(3), clearSpace: +(BB.h * 0.5).toFixed(2), minMark: 20, headerLockup: 38, fan: 'front face 4 D-page fan in ink D rim; 3 fanned D cover/page layers behind; ink spine bar; 100deg-total family' };
fs.writeFileSync(path.join(FINAL, 'bbox.json'), JSON.stringify(info, null, 2));
console.log(JSON.stringify(info));

// ---------- SVGs ----------
function tidy(svg, label) {
  return svg.replace('<svg ', '<svg role="img" aria-label="' + label + '" ').replace('><defs>', '><title>' + label + '</title><defs>');
}
['day', 'night'].forEach(function (day) {
  var mode = day === 'day' ? 'light' : 'dark';
  var uid = 'dengui_mark_' + day;
  var s = tidy(inlineSvg(cand, mode, 64, uid), 'DengUI fanned D book-lamp mark (' + day + ')');
  fs.writeFileSync(path.join(FINAL, 'mark-' + day + '.svg'), s + '\n');
});
// micro = current flat mark (copy, not modified) + tile icon
var MK = path.resolve(ROOT, '../../mark');
fs.copyFileSync(path.join(MK, 'dengui-mark.svg'), path.join(FINAL, 'mark-micro-day.svg'));
fs.copyFileSync(path.join(MK, 'dengui-mark-night.svg'), path.join(FINAL, 'mark-micro-night.svg'));
fs.copyFileSync(path.join(MK, 'dengui-icon.svg'), path.join(FINAL, 'mark-micro-tile.svg'));

// ---------- lockup mocks (mark + lowercase serif wordmark) ----------
function innerOf(file) {
  var s = fs.readFileSync(file, 'utf8');
  var m = s.match(/viewBox="([^"]+)"/);
  var i = s.indexOf('>', s.indexOf('<svg'));
  var j = s.lastIndexOf('</svg>');
  return { viewBox: m ? m[1] : '0 0 64 64', inner: s.slice(i + 1, j) };
}
function lockup(day) {
  var mode = day === 'day' ? 'light' : 'dark';
  var mark = tidy(inlineSvg(cand, mode, 64, 'lk_mark_' + day), 'DengUI mark');
  var wm = innerOf(path.resolve(ROOT, '../../wordmark/wordmark/wordmark-lower-' + mode + '.svg'));
  var k = 64 / BB.h;
  var visW = BB.w * k;
  var gap = 16;
  var wmH = 56;
  var wmW = wmH * (3182.45 / 1063.72);
  var wmX = 4 + visW + gap;
  var wmY = 4 + (64 - wmH) / 2;
  var W = wmX + wmW + 4;
  var markX = 4 - BB.x0 * k, markY = 4 - BB.y0 * k;
  var s = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' + W.toFixed(2) + ' 72" role="img" aria-label="dengui lockup mock">' +
    '<title>dengui — horizontal lockup mock (' + day + ')</title>' +
    '<svg x="' + markX.toFixed(2) + '" y="' + markY.toFixed(2) + '" width="' + (64 * k).toFixed(2) + '" height="' + (64 * k).toFixed(2) + '" viewBox="0 0 64 64">' + mark.replace(/^<svg[^>]*>/, '').replace(/<\/svg>$/, '') + '</svg>' +
    '<svg x="' + wmX.toFixed(2) + '" y="' + wmY.toFixed(2) + '" width="' + wmW.toFixed(2) + '" height="' + wmH + '" viewBox="' + wm.viewBox + '">' + wm.inner + '</svg>' +
    '</svg>';
  return { svg: s, W: W, visW: visW };
}
['day', 'night'].forEach(function (d) {
  var lk = lockup(d);
  fs.writeFileSync(path.join(FINAL, 'lockup-mock-' + d + '.svg'), lk.svg + '\n');
  console.log('lockup', d, 'W', lk.W.toFixed(2), 'visibleMarkW', lk.visW.toFixed(2));
});
