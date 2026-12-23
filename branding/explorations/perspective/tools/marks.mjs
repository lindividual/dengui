// DengUI perspective emblem — thick upright D book-lamp, page-edge fan, amber gutter.
// Local coords: D cover 138 x 200 (stem 38, bowl half-circle r=100), hinge (38,100).
export const C = { ink: '#14263B', night: '#0B111A', cream: '#F6EAD5', paper: '#F4E7CE', amber: '#FFB23E', honey: '#B8741A', vermilion: '#C8421C' };

const D2R = Math.PI / 180, HX = 38, HY = 100;
const COVER = 'M14 0H38A100 100 0 0 1 38 200H14Q0 200 0 186V14Q0 0 14 0Z';
const STEM = 'M14 0H38V200H14Q0 200 0 186V14Q0 0 14 0Z';
function n(v) { return Math.round(v * 100) / 100; }
function pt(a, r) { return [n(HX + Math.cos(a * D2R) * r), n(HY + Math.sin(a * D2R) * r)]; }
function xy(p) { return p[0] + ' ' + p[1]; }
function petal(c, hw, r) {
  var a1 = c - hw, a2 = c + hw, da = 3.2, rt = 7;
  return 'M' + HX + ' ' + HY + 'L' + xy(pt(a1, r - rt)) + 'Q' + xy(pt(a1, r)) + ' ' + xy(pt(a1 + da, r)) + 'A' + r + ' ' + r + ' 0 0 1 ' + xy(pt(a2 - da, r)) + 'Q' + xy(pt(a2, r)) + ' ' + xy(pt(a2, r - rt)) + 'Z';
}
function fan(a0, a1, count, gap, r) {
  var span = (a1 - a0 - (count - 1) * gap) / count, hw = span / 2, pages = [], centers = [];
  for (var i = 0; i < count; i++) { var c = a0 + hw + i * (span + gap); centers.push(c); pages.push(petal(c, hw, r)); }
  var base = 'M' + HX + ' ' + HY + 'L' + xy(pt(a0, r)) + 'A' + r + ' ' + r + ' 0 0 1 ' + xy(pt(a1, r)) + 'Z';
  return { base: base, pages: pages, centers: centers };
}

const DAY = {
  cover: ['#3A5F84', '#1B334D', '#091624'], back: ['#203850', '#0E1E30', '#06101C'], side: '#2C4B69', sideDark: '#0A1624',
  barTop: ['#426A8B', '#1A3049'], barSide: '#07121E',
  fan: ['#FFC96A', '#FFE0A4', '#F8E6C5', '#F4E7CE'], gap: '#0B1828',
  pinRing: '#0B1828', pin: '#FFC15A', pinHi: '#FFF6DD', rivet: '#FFC15A',
  rim: '#FFD9A0', rimOp: 0.42, shadow: '#0B1A2A', shadowOp: 0.3, haloOp: 0.26
};
const NIGHT = {
  cover: ['#FFFAEC', '#F6E6C8', '#E9CFA2'], back: ['#E7D2AA', '#F1E1C1', '#FBF2E0'], side: '#0D1B2B', sideDark: '#0D1B2B',
  barTop: ['#FFFCEF', '#F0DFBC'], barSide: '#0D1B2B',
  fan: ['#FFD27A', '#FFE8BA', '#FBF1DC', '#FFF8EA'], gap: '#12253A',
  pinRing: '#12253A', pin: '#FFC15A', pinHi: '#FFF6DD', rivet: '#B8741A',
  rim: '#FFFFFF', rimOp: 0.55, shadow: '#000000', shadowOp: 0.48, haloOp: 0.5
};

function commonDefs(t, uid, o) {
  var d = '';
  d += '<linearGradient id="' + uid + '_cover" x1="0" y1="0" x2="138" y2="200" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="' + t.cover[0] + '"/><stop offset=".55" stop-color="' + t.cover[1] + '"/><stop offset="1" stop-color="' + t.cover[2] + '"/></linearGradient>';
  d += '<linearGradient id="' + uid + '_back" x1="0" y1="0" x2="138" y2="200" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="' + t.back[0] + '"/><stop offset=".55" stop-color="' + t.back[1] + '"/><stop offset="1" stop-color="' + t.back[2] + '"/></linearGradient>';
  d += '<linearGradient id="' + uid + '_bar" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="' + t.barTop[0] + '"/><stop offset="1" stop-color="' + t.barTop[1] + '"/></linearGradient>';
  d += '<radialGradient id="' + uid + '_fan" gradientUnits="userSpaceOnUse" cx="38" cy="100" r="96"><stop offset="0" stop-color="' + t.fan[0] + '"/><stop offset=".26" stop-color="' + t.fan[1] + '"/><stop offset=".6" stop-color="' + t.fan[2] + '"/><stop offset="1" stop-color="' + t.fan[3] + '"/></radialGradient>';
  d += '<radialGradient id="' + uid + '_root" gradientUnits="userSpaceOnUse" cx="38" cy="100" r="44"><stop offset="0" stop-color="#FFE9BC" stop-opacity=".95"/><stop offset=".42" stop-color="#FFB23E" stop-opacity=".55"/><stop offset="1" stop-color="#FFB23E" stop-opacity="0"/></radialGradient>';
  d += '<radialGradient id="' + uid + '_halo" gradientUnits="userSpaceOnUse" cx="70" cy="96" r="150"><stop offset="0" stop-color="#FFB23E" stop-opacity="' + t.haloOp + '"/><stop offset=".55" stop-color="#FFB23E" stop-opacity="' + n(t.haloOp * 0.3) + '"/><stop offset="1" stop-color="#FFB23E" stop-opacity="0"/></radialGradient>';
  d += '<linearGradient id="' + uid + '_slit" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFD27A"/><stop offset=".5" stop-color="#FFB23E"/><stop offset="1" stop-color="#E88925"/></linearGradient>';
  d += '<radialGradient id="' + uid + '_pin" gradientUnits="userSpaceOnUse" cx="33" cy="98" r="9"><stop offset="0" stop-color="' + t.pinHi + '"/><stop offset=".45" stop-color="' + t.pin + '"/><stop offset="1" stop-color="#B8741A"/></radialGradient>';
  d += '<filter id="' + uid + '_blur" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="' + o.shadowBlur + '"/></filter>';
  return d;
}
function tfString(o) { return 'translate(' + o.tx + ' ' + o.ty + ') rotate(' + o.rot + ') scale(' + o.sx + ' ' + n(o.sx * o.sy) + ') translate(-69 -100)'; }

function petalsMarkup(f, r, strokeOp) {
  var s = '<path d="' + f.base + '" fill="__GAP__"/>';
  f.pages.forEach(function (d) { s += '<path d="' + d + '" fill="url(#__FAN__)"/>'; });
  f.centers.forEach(function (c) { s += '<path d="M' + xy(pt(c - 8, r)) + 'A' + r + ' ' + r + ' 0 0 1 ' + xy(pt(c + 8, r)) + '" fill="none" stroke="#FFF8E9" stroke-opacity="' + strokeOp + '" stroke-width="1.7" stroke-linecap="round"/>'; });
  return s;
}

// ---- Candidate A: Ajar D — thick back cover, fan pages peeking at top/right, front D cover in front ----
export function sceneAjar(t, uid, o) {
  var defs = commonDefs(t, uid, o);
  var f = fan(o.fan0, o.fan1, o.fanCount, o.gap, o.fanR);
  var S = o.backShift, F = o.frontShift, T = o.frontThick;
  var Hb = [HX + S[0], HY + S[1]], Hf = [HX + F[0], HY + F[1]];
  defs += '<clipPath id="' + uid + '_bc"><path d="' + COVER + '" transform="translate(' + S[0] + ' ' + S[1] + ')"/></clipPath>';
  defs += '<clipPath id="' + uid + '_fc"><path d="' + COVER + '" transform="translate(' + F[0] + ' ' + F[1] + ')"/></clipPath>';
  var b = '';
  if (o.halo) b += '<ellipse cx="72" cy="102" rx="150" ry="132" fill="url(#' + uid + '_halo)"/>';
  if (o.drop !== false) b += '<g opacity="' + t.shadowOp + '" filter="url(#' + uid + '_blur)"><path d="' + COVER + '" fill="' + t.shadow + '" transform="translate(' + (S[0] + o.shadow[0]) + ' ' + (S[1] + o.shadow[1]) + ')"/></g>';
  // back cover
  b += '<path d="' + COVER + '" fill="url(#' + uid + '_back)" transform="translate(' + S[0] + ' ' + S[1] + ')"/>';
  b += '<path d="M38 0A100 100 0 0 1 38 200" fill="none" stroke="' + t.rim + '" stroke-opacity="' + n(t.rimOp * 0.8) + '" stroke-width="2.6" transform="translate(' + S[0] + ' ' + S[1] + ')"/>';
  b += '<path d="M38 9A91 91 0 0 1 38 191" fill="none" stroke="' + t.rim + '" stroke-opacity="' + n(t.rimOp * 0.3) + '" stroke-width="1.6" transform="translate(' + S[0] + ' ' + S[1] + ')"/>';
  // back fan pages (peek out)
  b += '<g transform="translate(' + S[0] + ' ' + S[1] + ')">' + petalsMarkup(f, o.fanR, 0.55).replace('__GAP__', t.gap).replace('__FAN__', uid + '_fan') + '</g>';
  b += '<circle cx="' + Hb[0] + '" cy="' + Hb[1] + '" r="46" fill="url(#' + uid + '_root)" clip-path="url(#' + uid + '_bc)"/>';
  // thin amber light leak along top edge of the back cover
  b += '<path d="M40 1.5A99 99 0 0 1 128 40" fill="none" stroke="#FFD27A" stroke-opacity=".55" stroke-width="2" stroke-linecap="round" transform="translate(' + S[0] + ' ' + S[1] + ')"/>';
  // front cover thickness (top/right edge of the front board)
  b += '<path d="' + COVER + '" fill="' + t.side + '" transform="translate(' + (F[0] + T[0]) + ' ' + (F[1] + T[1]) + ')"/>';
  // front cover face
  b += '<path d="' + COVER + '" fill="url(#' + uid + '_cover)" transform="translate(' + F[0] + ' ' + F[1] + ')"/>';
  b += '<path d="M38 0A100 100 0 0 1 38 200" fill="none" stroke="' + t.rim + '" stroke-opacity="' + t.rimOp + '" stroke-width="2.8" transform="translate(' + F[0] + ' ' + F[1] + ')"/>';
  b += '<path d="M38 9A91 91 0 0 1 38 191" fill="none" stroke="' + t.rim + '" stroke-opacity="' + n(t.rimOp * 0.35) + '" stroke-width="1.6" transform="translate(' + F[0] + ' ' + F[1] + ')"/>';
  b += '<circle cx="' + Hf[0] + '" cy="' + Hf[1] + '" r="40" fill="url(#' + uid + '_root)" clip-path="url(#' + uid + '_fc)" opacity=".85"/>';
  // gold gutter slit + hinge pin + rivets on the front spine
  b += '<rect x="' + (F[0] + 32.4) + '" y="' + (F[1] + 62) + '" width="3.2" height="76" rx="1.6" fill="url(#' + uid + '_slit)"/>';
  b += '<circle cx="' + (F[0] + 34) + '" cy="' + (F[1] + 100) + '" r="7.6" fill="' + t.pinRing + '"/><circle cx="' + (F[0] + 34) + '" cy="' + (F[1] + 100) + '" r="4.8" fill="url(#' + uid + '_pin)"/>';
  b += '<circle cx="' + (F[0] + 14) + '" cy="' + (F[1] + 30) + '" r="3.2" fill="' + t.rivet + '"/><circle cx="' + (F[0] + 14) + '" cy="' + (F[1] + 170) + '" r="3.2" fill="' + t.rivet + '"/>';
  b += '<rect x="' + (F[0] + 3.5) + '" y="' + (F[1] + 8) + '" width="27" height="184" rx="10" fill="none" stroke="#FFFFFF" stroke-opacity=".1" stroke-width="1.6"/>';
  return { defs: defs, body: '<g transform="' + tfString(o) + '">' + b + '</g>' };
}

// ---- Candidate B: D Volume — upright thick D, partial fan on the face + page-edge fan/back cover behind, raised spine ----
export function sceneVolume(t, uid, o) {
  var defs = commonDefs(t, uid, o);
  var f = fan(o.frontFan[0], o.frontFan[1], o.frontFan[2], o.frontFan[3], o.frontFan[4]);
  var bf = o.backFan ? fan(o.backFan[0], o.backFan[1], o.backFan[2], o.backFan[3], o.backFan[4]) : null;
  var S = o.backShift, U = o.barUp;
  defs += '<clipPath id="' + uid + '_fc"><path d="' + COVER + '"/></clipPath>';
  defs += '<clipPath id="' + uid + '_bc"><path d="' + COVER + '" transform="translate(' + S[0] + ' ' + S[1] + ')"/></clipPath>';
  var b = '';
  if (o.halo) b += '<ellipse cx="72" cy="102" rx="150" ry="132" fill="url(#' + uid + '_halo)"/>';
  if (o.drop !== false) b += '<g opacity="' + t.shadowOp + '" filter="url(#' + uid + '_blur)"><path d="' + COVER + '" fill="' + t.shadow + '" transform="translate(' + (S[0] + o.shadow[0]) + ' ' + (S[1] + o.shadow[1]) + ')"/></g>';
  // back cover
  b += '<path d="' + COVER + '" fill="url(#' + uid + '_back)" transform="translate(' + S[0] + ' ' + S[1] + ')"/>';
  b += '<path d="M38 0A100 100 0 0 1 38 200" fill="none" stroke="' + t.rim + '" stroke-opacity="' + n(t.rimOp * 0.8) + '" stroke-width="2.6" transform="translate(' + S[0] + ' ' + S[1] + ')"/>';
  // back fan fringe
  if (bf) {
    b += '<g transform="translate(' + S[0] + ' ' + S[1] + ')">' + petalsMarkup(bf, o.backFan[4], 0.5).replace('__GAP__', t.gap).replace('__FAN__', uid + '_fan') + '</g>';
    b += '<circle cx="' + (HX + S[0]) + '" cy="' + (HY + S[1]) + '" r="46" fill="url(#' + uid + '_root)" clip-path="url(#' + uid + '_bc)"/>';
  }
  // front cover
  b += '<path d="' + COVER + '" fill="url(#' + uid + '_cover)"/>';
  b += '<path d="M38 0A100 100 0 0 1 38 200" fill="none" stroke="' + t.rim + '" stroke-opacity="' + t.rimOp + '" stroke-width="2.8"/>';
  b += '<path d="M38 9A91 91 0 0 1 38 191" fill="none" stroke="' + t.rim + '" stroke-opacity="' + n(t.rimOp * 0.35) + '" stroke-width="1.6"/>';
  // front fan
  b += petalsMarkup(f, o.frontFan[4], 0.55).replace('__GAP__', t.gap).replace('__FAN__', uid + '_fan');
  b += '<circle cx="' + HX + '" cy="' + HY + '" r="46" fill="url(#' + uid + '_root)" clip-path="url(#' + uid + '_fc)"/>';
  // raised spine bar
  var bx = 38 + U[0], by = 200 + U[1];
  b += '<path d="M38 0L38 200L' + bx + ' ' + by + 'L' + bx + ' ' + U[1] + 'Z" fill="' + t.barSide + '"/>';
  b += '<path d="' + STEM + '" fill="url(#' + uid + '_bar)" transform="translate(' + U[0] + ' ' + U[1] + ')"/>';
  b += '<rect x="' + (U[0] + 4) + '" y="' + (U[1] + 8) + '" width="26" height="184" rx="9" fill="none" stroke="#FFFFFF" stroke-opacity=".2" stroke-width="1.6"/>';
  b += '<rect x="' + (U[0] + 21) + '" y="-4" width="3.4" height="184" rx="1.7" fill="url(#' + uid + '_slit)"/>';
  b += '<circle cx="' + (U[0] + 10) + '" cy="26" r="3.2" fill="' + t.rivet + '"/><circle cx="' + (U[0] + 10) + '" cy="166" r="3.2" fill="' + t.rivet + '"/>';
  b += '<rect x="35" y="68" width="3" height="64" rx="1.5" fill="url(#' + uid + '_slit)"/>';
  b += '<circle cx="33" cy="100" r="7.4" fill="' + t.pinRing + '"/><circle cx="33" cy="100" r="4.8" fill="url(#' + uid + '_pin)"/>';
  return { defs: defs, body: '<g transform="' + tfString(o) + '">' + b + '</g>' };
}

// ---- tile wrapper ----
function tileDefs(uid, mode) {
  if (mode === 'light') return '<radialGradient id="' + uid + '_tile" gradientUnits="userSpaceOnUse" cx="30" cy="24" r="50"><stop offset="0" stop-color="#FFF7E7"/><stop offset=".55" stop-color="#F2E3C7"/><stop offset="1" stop-color="#E2CEA8"/></radialGradient><linearGradient id="' + uid + '_te" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FFFFFF" stop-opacity=".65"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/></linearGradient>';
  return '<radialGradient id="' + uid + '_tile" gradientUnits="userSpaceOnUse" cx="32" cy="28" r="52"><stop offset="0" stop-color="#3A2C1E"/><stop offset=".4" stop-color="#1A2634"/><stop offset="1" stop-color="#070F18"/></radialGradient><radialGradient id="' + uid + '_tg" gradientUnits="userSpaceOnUse" cx="33" cy="32" r="34"><stop offset="0" stop-color="#FFB23E" stop-opacity=".34"/><stop offset="1" stop-color="#FFB23E" stop-opacity="0"/></radialGradient><linearGradient id="' + uid + '_te" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FFE0A6" stop-opacity=".6"/><stop offset="1" stop-color="#FFE0A6" stop-opacity=".05"/></linearGradient>';
}
export function svgFor(cand, mode, uid) {
  var t = mode === 'light' ? DAY : NIGHT;
  var sc = cand.scene === 'ajar' ? sceneAjar(t, uid, cand.opt) : sceneVolume(t, uid, cand.opt);
  var defs = sc.defs, body = sc.body;
  if (cand.tile) {
    defs += '<clipPath id="' + uid + '_tc"><rect width="64" height="64" rx="14"/></clipPath>' + tileDefs(uid, mode);
    body = '<g clip-path="url(#' + uid + '_tc)"><rect width="64" height="64" fill="url(#' + uid + '_tile)"/>' + (mode === 'dark' ? '<circle cx="33" cy="32" r="34" fill="url(#' + uid + '_tg)"/>' : '') + body + '<rect x=".8" y=".8" width="62.4" height="62.4" rx="13.4" fill="none" stroke="url(#' + uid + '_te)" stroke-width="1.6"/></g>';
  }
  return { defs: defs, body: body };
}
export function inlineSvg(cand, mode, size, uid) {
  var m = svgFor(cand, mode, uid);
  return '<svg xmlns="http://www.w3.org/2000/svg" width="' + size + '" height="' + size + '" viewBox="0 0 64 64"><defs>' + m.defs + '</defs>' + m.body + '</svg>';
}
export function fileSvg(cand, mode) {
  var uid = cand.slug.replace(/-/g, '_') + '_' + mode;
  var m = svgFor(cand, mode, uid);
  return '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64" role="img" aria-label="DengUI ' + cand.name + ' (' + mode + ')"><title>DengUI — ' + cand.name + ' (' + mode + ')</title><defs>' + m.defs + '</defs>' + m.body + '</svg>';
}

export const CANDS = [
  { slug: 'A-ajar-d', name: 'Ajar D', scene: 'ajar', tile: false, opt: { backShift: [15, -19], frontShift: [-4, 6], frontThick: [4, -5], fan0: -88, fan1: 32, fanCount: 5, gap: 3.4, fanR: 94, halo: true, shadow: [14, 22], shadowBlur: 8, tx: 31, ty: 33.5, rot: -3, sx: 0.232, sy: 0.98 } },
  { slug: 'B-d-volume', name: 'D Volume', scene: 'volume', tile: false, opt: { backShift: [9, -12], frontFan: [-48.5, 48.5, 4, 3, 86], backFan: [-80, 28, 5, 3.2, 94], barUp: [-6, -11], halo: true, shadow: [12, 20], shadowBlur: 8, tx: 31.5, ty: 33.5, rot: -3, sx: 0.248, sy: 0.98 } },
  { slug: 'C-tabletop-tile', name: 'Upright Tabletop Tile', scene: 'volume', tile: true, opt: { backShift: [9, -12], frontFan: [-48.5, 48.5, 4, 3, 86], backFan: [-80, 28, 5, 3.2, 94], barUp: [-6, -11], halo: true, shadow: [10, 17], shadowBlur: 6, tx: 32, ty: 33, rot: -4, sx: 0.265, sy: 0.98 } },
  { slug: 'D-ajar-tile', name: 'Ajar Tabletop Tile', scene: 'ajar', tile: true, opt: { backShift: [15, -19], frontShift: [-4, 6], frontThick: [4, -5], fan0: -88, fan1: 32, fanCount: 5, gap: 3.4, fanR: 94, halo: true, shadow: [10, 16], shadowBlur: 6, tx: 32, ty: 33, rot: -4, sx: 0.25, sy: 0.98 } }
];
