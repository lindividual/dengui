// S1 oblique family: fanned cream D pages + ink cover arcs + thick 3D ink spine, 3/4 top-front-right.
const D2R = Math.PI / 180;
function n(v) { return Math.round(v * 100) / 100; }
function tan(d) { return Math.tan(d * D2R); }
const DAY = { page: ['#FFCB70', '#F7E6C5', '#F4E7CE'], edge: '#0B1828', edgeOp: 0.7, arc: '#0C1A2B', arcHi: '#FFCB70', arcHiOp: 0.0,
  spine: ['#3F678C', '#193049', '#081522'], spineSide: '#0A1624', spineTop: ['#4B769B', '#1D3954'], gold: '#FFC15A', pinRing: '#0B1828', pinHi: '#FFF6DD',
  shadow: '#0B1A2A', shadowOp: 0.3, glowOp: 0.9, rimState: 0, haloOp: 0.0 };
const NIGHT = { page: ['#FFD27A', '#FFE8BA', '#FFF8EA'], edge: '#12253A', edgeOp: 0.9, arc: '#0A1420', arcHi: '#FFC96A', arcHiOp: 0.85,
  spine: ['#2E4A66', '#15293E', '#081420'], spineSide: '#081420', spineTop: ['#44688A', '#1D3752'], gold: '#FFC15A', pinRing: '#0B1828', pinHi: '#FFF6DD',
  shadow: '#000000', shadowOp: 0.5, glowOp: 1, rimState: 1, haloOp: 0.42 };

function defs(t, uid, o) {
  var d = '';
  d += '<radialGradient id="' + uid + '_pg" gradientUnits="userSpaceOnUse" cx="36" cy="100" r="106"><stop offset="0" stop-color="' + t.page[0] + '"/><stop offset=".3" stop-color="' + t.page[1] + '"/><stop offset="1" stop-color="' + t.page[2] + '"/></radialGradient>';
  d += '<linearGradient id="' + uid + '_sp" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="' + t.spine[0] + '"/><stop offset=".5" stop-color="' + t.spine[1] + '"/><stop offset="1" stop-color="' + t.spine[2] + '"/></linearGradient>';
  d += '<linearGradient id="' + uid + '_spt" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="' + t.spineTop[0] + '"/><stop offset="1" stop-color="' + t.spineTop[1] + '"/></linearGradient>';
  d += '<radialGradient id="' + uid + '_root" gradientUnits="userSpaceOnUse" cx="38" cy="100" r="52"><stop offset="0" stop-color="#FFE9BC" stop-opacity=".95"/><stop offset=".42" stop-color="#FFB23E" stop-opacity=".55"/><stop offset="1" stop-color="#FFB23E" stop-opacity="0"/></radialGradient>';
  d += '<radialGradient id="' + uid + '_halo" gradientUnits="userSpaceOnUse" cx="74" cy="100" r="155"><stop offset="0" stop-color="#FFB23E" stop-opacity="' + t.haloOp + '"/><stop offset=".55" stop-color="#FFB23E" stop-opacity="' + n(t.haloOp * 0.3) + '"/><stop offset="1" stop-color="#FFB23E" stop-opacity="0"/></radialGradient>';
  d += '<radialGradient id="' + uid + '_pin" gradientUnits="userSpaceOnUse" cx="32" cy="98" r="9"><stop offset="0" stop-color="' + t.pinHi + '"/><stop offset=".45" stop-color="' + t.gold + '"/><stop offset="1" stop-color="#B8741A"/></radialGradient>';
  d += '<filter id="' + uid + '_blur" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="' + (o.blur || 8) + '"/></filter>';
  return d;
}
function pagePath(R) { return 'M-60 ' + (100 - R) + 'H36A' + R + ' ' + R + ' 0 0 1 36 ' + (100 + R) + 'H-60Z'; }
function arcPath(R) { return 'M36 ' + (100 - R) + 'A' + R + ' ' + R + ' 0 0 1 36 ' + (100 + R); }
function layer(theme, uid, L) {
  var tf = 'translate(' + L.dx + ' ' + L.dy + ') translate(36 100) skewY(' + L.sh + ') scale(' + L.sx + ' 1) translate(-36 -100)';
  var s = '<g transform="' + tf + '">';
  s += '<path d="' + pagePath(L.R) + '" fill="url(#' + uid + '_pg)" stroke="' + theme.edge + '" stroke-opacity="' + theme.edgeOp + '" stroke-width="1.5" stroke-linejoin="round"/>';
  if (theme.arcHiOp > 0) s += '<path d="' + arcPath(L.R) + '" fill="none" stroke="' + theme.arcHi + '" stroke-opacity="' + theme.arcHiOp + '" stroke-width="' + (L.arc + 3.4) + '" stroke-linecap="round"/>';
  s += '<path d="' + arcPath(L.R) + '" fill="none" stroke="' + theme.arc + '" stroke-width="' + L.arc + '" stroke-linecap="round"/>';
  s += '</g>';
  return s;
}
function bevelBar(theme, uid, x0, x1, yTop, yBot, shift, rx, gold) {
  // front face, beveled top face, right side face
  var U = shift, s = '';
  var top = 'M' + x0 + ' ' + yTop + 'L' + x1 + ' ' + yTop + 'L' + (x1 + U[0]) + ' ' + (yTop + U[1]) + 'L' + (x0 + U[0]) + ' ' + (yTop + U[1]) + 'Z';
  var side = 'M' + x1 + ' ' + yTop + 'L' + (x1 + U[0]) + ' ' + (yTop + U[1]) + 'L' + (x1 + U[0]) + ' ' + (yBot + U[1]) + 'L' + x1 + ' ' + yBot + 'Z';
  s += '<path d="' + side + '" fill="' + theme.spineSide + '"/>';
  s += '<rect x="' + x0 + '" y="' + yTop + '" width="' + (x1 - x0) + '" height="' + (yBot - yTop) + '" rx="' + rx + '" fill="url(#' + uid + '_sp)"/>';
  s += '<path d="' + top + '" fill="url(#' + uid + '_spt)"/>';
  s += '<path d="M' + x0 + ' ' + yTop + 'L' + (x0 + U[0]) + ' ' + (yTop + U[1]) + '" fill="none" stroke="' + theme.gold + '" stroke-opacity=".55" stroke-width="1.3"/>';
  if (theme.rimState) s += '<rect x="' + (x0 + 1.2) + '" y="' + (yTop + 1.2) + '" width="' + (x1 - x0 - 2.4) + '" height="' + (yBot - yTop - 2.4) + '" rx="' + (rx - 1) + '" fill="none" stroke="' + theme.arcHi + '" stroke-opacity=".4" stroke-width="1.4"/>';
  if (gold) s += gold;
  return s;
}
export function build(theme, uid, o) {
  var t = theme, d = defs(t, uid, o), b = '';
  var tf = 'translate(' + o.tx + ' ' + o.ty + ') rotate(' + o.rot + ') scale(' + o.s + ') translate(-69 -100)';
  if (t.haloOp > 0) b += '<ellipse cx="74" cy="100" rx="155" ry="140" fill="url(#' + uid + '_halo)"/>';
  // soft floor shadow: back page + spine
  b += '<g opacity="' + t.shadowOp + '" filter="url(#' + uid + '_blur)" transform="translate(11 15)">';
  b += '<path d="' + pagePath(o.layers[0].R) + '" fill="' + t.shadow + '" transform="translate(' + o.layers[0].dx + ' ' + o.layers[0].dy + ')"/>';
  b += '<rect x="0" y="-2" width="36" height="204" rx="10" fill="' + t.shadow + '"/></g>';
  // fanned D pages + ink arcs, back -> front
  o.layers.forEach(function (L) { b += layer(t, uid, L); });
  // amber gutter light
  var front = o.layers[o.layers.length - 1];
  b += '<circle cx="' + (36 + front.dx) + '" cy="' + (100 + front.dy) + '" r="52" fill="url(#' + uid + '_root)" opacity="' + t.glowOp + '"/>';
  // back spine bar (tall, rivets) with gold strip
  var g1 = '<circle cx="9" cy="34" r="3.4" fill="' + t.gold + '"/><circle cx="9" cy="170" r="3.4" fill="' + t.gold + '"/>';
  b += bevelBar(t, uid, 0, 20, -4, 202, [7, -8], 6, g1);
  // front spine bar (shorter, pin + slit)
  var g2 = '<rect x="29.8" y="52" width="3.2" height="90" rx="1.6" fill="' + t.gold + '" opacity=".9"/>' +
    '<circle cx="32.5" cy="100" r="7.4" fill="' + t.pinRing + '"/><circle cx="32.5" cy="100" r="4.8" fill="url(#' + uid + '_pin)"/>';
  b += bevelBar(t, uid, 22, 36, 6, 194, [7, -8], 5, g2);
  return { defs: d, body: '<g transform="' + tf + '">' + b + '</g>' };
}

var LA = [
  { R: 94, sx: 1.0, sh: 0, dx: 14, dy: -14, arc: 12 },
  { R: 91, sx: 0.95, sh: 2.5, dx: 10, dy: -10, arc: 9 },
  { R: 88, sx: 0.9, sh: 5, dx: 6, dy: -6, arc: 8 },
  { R: 85, sx: 0.84, sh: 7.5, dx: 2, dy: -2, arc: 6 }
];
var LB = [
  { R: 94, sx: 1.0, sh: 0, dx: 12, dy: -12, arc: 14 },
  { R: 89, sx: 0.92, sh: 4, dx: 6, dy: -6, arc: 10 },
  { R: 85, sx: 0.84, sh: 7.5, dx: 1.5, dy: -1.5, arc: 7 }
];
export const SCANDS = [
  { slug: 'S1A', name: 'S1 Icon — 4 fanned D layers', opt: { layers: LA, rot: -5, s: 0.236, tx: 30.2, ty: 33.2, blur: 8 } },
  { slug: 'S1B', name: 'S1 Bold — 3 layers, thicker arcs', opt: { layers: LB, rot: -5, s: 0.244, tx: 30.2, ty: 33.2, blur: 8 } }
];
export function s1Svg(cand, mode, size, uid) {
  var t = mode === 'light' ? DAY : NIGHT;
  var m = build(t, uid, cand.opt);
  return '<svg xmlns="http://www.w3.org/2000/svg" width="' + size + '" height="' + size + '" viewBox="0 0 64 64"><defs>' + m.defs + '</defs>' + m.body + '</svg>';
}
