import fs from 'node:fs';
import path from 'node:path';
const HERE = path.dirname(new URL(import.meta.url).pathname);
const ROOT = path.resolve(HERE, '..');
const BUILD = path.join(ROOT, 'build');
fs.mkdirSync(BUILD, { recursive: true });

// ---- local flat lamp geometry (D cover + partial fan) ----
// cover: stem 38 wide, bowl = half circle r=100, height 200; hinge at (38,100).
const HX = 38, HY = 100, RP = 86;
const COVER = 'M14 0H38A100 100 0 0 1 38 200H14Q0 200 0 186V14Q0 0 14 0Z';
const STEM = 'M14 0H38V200H14Q0 200 0 186V14Q0 0 14 0Z';
const D2R = Math.PI / 180;
function n(v) { return Math.round(v * 100) / 100; }
function pt(a, r) { return [n(HX + Math.cos(a * D2R) * r), n(HY + Math.sin(a * D2R) * r)]; }
function xy(p) { return p[0] + ' ' + p[1]; }
function petal(c, hw, r) {
  r = r || RP;
  var a1 = c - hw, a2 = c + hw, da = 3.4, rt = 8;
  return 'M' + HX + ' ' + HY + 'L' + xy(pt(a1, r - rt)) + 'Q' + xy(pt(a1, r)) + ' ' + xy(pt(a1 + da, r)) + 'A' + r + ' ' + r + ' 0 0 1 ' + xy(pt(a2 - da, r)) + 'Q' + xy(pt(a2, r)) + ' ' + xy(pt(a2, r - rt)) + 'Z';
}
const PAGE_CENTERS = [-37.5, -12.5, 12.5, 37.5];
const PAGES = PAGE_CENTERS.map(function (c) { return petal(c, 11); });
// partial fan sweep base (-48.5 .. 48.5 deg) so night gaps become ink cuts
const FANBASE = 'M' + HX + ' ' + HY + 'L' + xy(pt(-48.5, RP)) + 'A' + RP + ' ' + RP + ' 0 0 1 ' + xy(pt(48.5, RP)) + 'Z';

const DAY = {
  cover: ['#33567A', '#172C43', '#081522'], side: '#0A1624',
  barTop: ['#416685', '#1A3049'], barSide: '#07121E', barHi: '#FFFFFF',
  fan: ['#FFCE74', '#FFE2AC', '#F9E8C8', '#F4E7CE'], gap: '#0B1828',
  pinRing: '#0B1828', pin: '#FFC15A', pinHi: '#FFF6DD',
  coverRim: '#FFD9A0', rimOp: 0.34, shadow: '#0B1A2A', shadowOp: 0.32,
  haloOp: 0.34, rivet: '#FFC15A', goldText: '#FFF3D7', topLine: '#FFFFFF'
};
const NIGHT = {
  cover: ['#FFF9EA', '#F5E5C6', '#E8CDA0'], side: '#0D1B2B',
  barTop: ['#FFFBEf', '#F1E0BD'], barSide: '#0D1B2B', barHi: '#FFFFFF',
  fan: ['#FFD27A', '#FFE7B8', '#FBF0DA', '#FFF8EA'], gap: '#12253A',
  pinRing: '#12253A', pin: '#FFC15A', pinHi: '#FFF6DD',
  coverRim: '#FFFFFF', rimOp: 0.5, shadow: '#000000', shadowOp: 0.5,
  haloOp: 0.5, rivet: '#B8741A', goldText: '#B8741A', topLine: '#FFFFFF'
};

function scene(theme, uid, o) {
  var defs = [];
  defs.push('<linearGradient id="' + uid + '_cover" x1="0" y1="0" x2="138" y2="200" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="' + theme.cover[0] + '"/><stop offset=".55" stop-color="' + theme.cover[1] + '"/><stop offset="1" stop-color="' + theme.cover[2] + '"/></linearGradient>');
  defs.push('<linearGradient id="' + uid + '_bar" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="' + theme.barTop[0] + '"/><stop offset="1" stop-color="' + theme.barTop[1] + '"/></linearGradient>');
  defs.push('<radialGradient id="' + uid + '_fan" gradientUnits="userSpaceOnUse" cx="38" cy="100" r="94"><stop offset="0" stop-color="' + theme.fan[0] + '"/><stop offset=".28" stop-color="' + theme.fan[1] + '"/><stop offset=".62" stop-color="' + theme.fan[2] + '"/><stop offset="1" stop-color="' + theme.fan[3] + '"/></radialGradient>');
  defs.push('<radialGradient id="' + uid + '_root" gradientUnits="userSpaceOnUse" cx="38" cy="100" r="40"><stop offset="0" stop-color="#FFE9BC" stop-opacity=".95"/><stop offset=".45" stop-color="#FFB23E" stop-opacity=".55"/><stop offset="1" stop-color="#FFB23E" stop-opacity="0"/></radialGradient>');
  defs.push('<radialGradient id="' + uid + '_halo" gradientUnits="userSpaceOnUse" cx="72" cy="104" r="128"><stop offset="0" stop-color="#FFB23E" stop-opacity="' + theme.haloOp + '"/><stop offset=".55" stop-color="#FFB23E" stop-opacity="' + n(theme.haloOp * 0.3) + '"/><stop offset="1" stop-color="#FFB23E" stop-opacity="0"/></radialGradient>');
  defs.push('<linearGradient id="' + uid + '_slit" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFD27A"/><stop offset=".5" stop-color="#FFB23E"/><stop offset="1" stop-color="#E88925"/></linearGradient>');
  defs.push('<radialGradient id="' + uid + '_pin" gradientUnits="userSpaceOnUse" cx="32" cy="98" r="9"><stop offset="0" stop-color="' + theme.pinHi + '"/><stop offset=".45" stop-color="' + theme.pin + '"/><stop offset="1" stop-color="#B8741A"/></radialGradient>');
  defs.push('<clipPath id="' + uid + '_clip"><path d="' + COVER + '"/></clipPath>');
  defs.push('<filter id="' + uid + '_blur" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="' + o.shadowBlur + '"/></filter>');

  var up = o.barUp;
  var U = 'translate(' + up[0] + ' ' + up[1] + ')';
  var b = '';
  if (o.halo) b += '<ellipse cx="76" cy="108" rx="128" ry="116" fill="url(#' + uid + '_halo)"/>';
  b += '<g opacity="' + theme.shadowOp + '" filter="url(#' + uid + '_blur)"><path d="' + COVER + '" fill="' + theme.shadow + '" transform="translate(' + o.shadow[0] + ' ' + o.shadow[1] + ')"/></g>';
  if (o.edge) b += '<path d="' + COVER + '" fill="' + theme.side + '" transform="translate(' + o.edge[0] + ' ' + o.edge[1] + ')"/>';
  if (o.slab) b += '<path d="' + COVER + '" fill="' + theme.side + '" transform="translate(' + o.slab[0] + ' ' + o.slab[1] + ')"/>';
  b += '<path d="' + COVER + '" fill="url(#' + uid + '_cover)"/>';
  b += '<path d="M38 0A100 100 0 0 1 38 200" fill="none" stroke="' + theme.coverRim + '" stroke-opacity="' + theme.rimOp + '" stroke-width="2.8"/>';
  b += '<path d="M38 9A91 91 0 0 1 38 191" fill="none" stroke="' + theme.coverRim + '" stroke-opacity="' + n(theme.rimOp * 0.35) + '" stroke-width="1.6"/>';
  // fan: ink base (for night cuts) + pages
  b += '<path d="' + FANBASE + '" fill="' + theme.gap + '"/>';
  PAGES.forEach(function (d) { b += '<path d="' + d + '" fill="url(#' + uid + '_fan)"/>'; });
  PAGE_CENTERS.forEach(function (c) {
    b += '<path d="M' + xy(pt(c - 7.4, RP)) + 'A' + RP + ' ' + RP + ' 0 0 1 ' + xy(pt(c + 7.4, RP)) + '" fill="none" stroke="#FFF8E9" stroke-opacity=".55" stroke-width="1.8" stroke-linecap="round"/>';
  });
  b += '<g clip-path="url(#' + uid + '_clip)"><circle cx="38" cy="100" r="44" fill="url(#' + uid + '_root)"/></g>';
  // raised spine bar: side face + top face
  var bx = 38 + up[0], by = 200 + up[1];
  b += '<path d="M38 0L38 200L' + bx + ' ' + by + 'L' + bx + ' ' + up[1] + 'Z" fill="' + theme.barSide + '"/>';
  b += '<path d="' + STEM + '" fill="url(#' + uid + '_bar)" transform="' + U + '"/>';
  b += '<rect x="' + (up[0] + 4) + '" y="' + (up[1] + 8) + '" width="26" height="184" rx="9" fill="none" stroke="' + theme.barHi + '" stroke-opacity=".22" stroke-width="1.6"/>';
  b += '<rect x="' + (up[0] + 21) + '" y="-4" width="3.4" height="184" rx="1.7" fill="url(#' + uid + '_slit)"/>';
  b += '<circle cx="' + (up[0] + 10) + '" cy="26" r="3.2" fill="' + theme.rivet + '"/><circle cx="' + (up[0] + 10) + '" cy="166" r="3.2" fill="' + theme.rivet + '"/>';
  // amber gutter slit + hinge pin on the bar side
  b += '<rect x="35" y="68" width="3" height="64" rx="1.5" fill="url(#' + uid + '_slit)"/>';
  b += '<circle cx="33" cy="100" r="7.4" fill="' + theme.pinRing + '"/><circle cx="33" cy="100" r="4.8" fill="url(#' + uid + '_pin)"/>';
  if (o.slab) {
    b += '<path d="M38 0A100 100 0 0 1 38 200" fill="none" stroke="' + theme.coverRim + '" stroke-opacity="' + n(theme.rimOp * 0.7) + '" stroke-width="2.4" transform="translate(' + o.slab[0] + ' ' + o.slab[1] + ')"/>';
  }
  var tf = 'translate(' + o.tx + ' ' + o.ty + ') rotate(' + o.rot + ') scale(' + o.sx + ' ' + n(o.sx * o.sy) + ') translate(-69 -100)';
  return { defs: defs.join(''), body: '<g transform="' + tf + '">' + b + '</g>' };
}

function tileDefs(uid, mode) {
  if (mode === 'day') {
    return '<radialGradient id="' + uid + '_tile" gradientUnits="userSpaceOnUse" cx="30" cy="26" r="46"><stop offset="0" stop-color="#FFF6E4"/><stop offset=".55" stop-color="#F3E4C8"/><stop offset="1" stop-color="#E4D0AC"/></radialGradient>' +
      '<linearGradient id="' + uid + '_tileedge" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FFFFFF" stop-opacity=".55"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/></linearGradient>';
  }
  return '<radialGradient id="' + uid + '_tile" gradientUnits="userSpaceOnUse" cx="32" cy="30" r="48"><stop offset="0" stop-color="#33281D"/><stop offset=".45" stop-color="#172230"/><stop offset="1" stop-color="#070F18"/></radialGradient>' +
    '<radialGradient id="' + uid + '_tileglow" gradientUnits="userSpaceOnUse" cx="34" cy="32" r="32"><stop offset="0" stop-color="#FFB23E" stop-opacity=".32"/><stop offset="1" stop-color="#FFB23E" stop-opacity="0"/></radialGradient>' +
    '<linearGradient id="' + uid + '_tileedge" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FFE0A6" stop-opacity=".5"/><stop offset="1" stop-color="#FFE0A6" stop-opacity=".05"/></linearGradient>';
}

function svgMark(cand, mode, uid) {
  var theme = mode === 'day' || mode === 'light' ? (cand.forceNight ? NIGHT : DAY) : NIGHT;
  var sc = scene(theme, uid, cand.opt);
  var defs = sc.defs, body = sc.body;
  if (cand.tile) {
    var td = tileDefs(uid, mode === 'day' || mode === 'light' ? 'day' : 'night');
    var tileMode = (mode === 'day' || mode === 'light') ? 'day' : 'night';
    defs += '<clipPath id="' + uid + '_tclip"><rect x="0" y="0" width="64" height="64" rx="14"/></clipPath>' + td;
    body = '<g clip-path="url(#' + uid + '_tclip)"><rect width="64" height="64" fill="url(#' + uid + '_tile)"/>' + (tileMode === 'night' ? '<circle cx="34" cy="32" r="32" fill="url(#' + uid + '_tileglow)"/>' : '') + body + '<rect x="0.8" y="0.8" width="62.4" height="62.4" rx="13.4" fill="none" stroke="url(#' + uid + '_tileedge)" stroke-width="1.6"/></g>';
  }
  return { defs: defs, body: body };
}

function inlineSvg(cand, mode, size, uid) {
  var m = svgMark(cand, mode, uid);
  return '<svg xmlns="http://www.w3.org/2000/svg" width="' + size + '" height="' + size + '" viewBox="0 0 64 64"><defs>' + m.defs + '</defs>' + m.body + '</svg>';
}

var UPRIGHT = { tx: 32, ty: 34.5, rot: -5, sx: 0.275, sy: 0.93, halo: true, shadow: [10, 17], shadowBlur: 6, edge: null, slab: [-6, -11], barUp: [-6, -11] };
var LYING = { tx: 32, ty: 31, rot: 20, sx: 0.305, sy: 0.8, halo: true, shadow: [13, 22], shadowBlur: 6, edge: [2, 5], slab: null, barUp: [-7, -12] };
var TILELYING = { tx: 32, ty: 33, rot: 22, sx: 0.285, sy: 0.8, halo: true, shadow: [12, 20], shadowBlur: 5, edge: [2, 5], slab: null, barUp: [-7, -12] };

var CANDS = [
  { slug: 'A-oblique-upright', name: 'Oblique Upright', opt: UPRIGHT, tile: false },
  { slug: 'B-tabletop-emblem', name: 'Tabletop Emblem', opt: LYING, tile: false },
  { slug: 'C-tabletop-tile', name: 'Tabletop Tile', opt: TILELYING, tile: true }
];

// ---- preview sheet ----
var html = '<!doctype html><meta charset="utf-8"><style>html,body{margin:0;background:#fbf7ef;font:13px -apple-system,Inter,sans-serif;color:#0E1B2A}' +
  'body{padding:24px;width:1500px}.grid{display:grid;grid-template-columns:repeat(3,1fr);gap:18px}' +
  '.card{border:1px solid #e4e2dc;border-radius:16px;overflow:hidden;background:#fff}.hd{padding:12px 16px;font-weight:700;font-size:14px;border-bottom:1px solid #eee}' +
  '.pane{display:flex;gap:10px;align-items:flex-end;padding:16px}.light{background:#fbf7ef}.dark{background:#0B111A}' +
  '.big{width:230px;height:230px}.sizes{display:flex;align-items:flex-end;gap:8px;flex-wrap:wrap}.sizes span{display:flex;flex-direction:column;align-items:center;gap:3px}.sizes em{font-size:9px;opacity:.45;font-style:normal}' +
  '.hd2{padding:10px 16px 4px;font-size:11px;letter-spacing:.1em;text-transform:uppercase;opacity:.5}' +
  '.lock{display:flex;align-items:center;gap:9px;padding:10px 16px 16px}.lock img.w{height:26px;width:auto;display:block}.lock img.m{height:38px;width:38px;display:block}' +
  '.lock.l{background:#fbf7ef}.lock.d{background:#0B111A}</style><h2>Oblique top-down D — first prototypes</h2><div class="grid">';
var uidn = 0;
CANDS.forEach(function (cand) {
  html += '<div class="card"><div class="hd">' + cand.slug + '</div>';
  html += '<div class="hd2">light</div><div class="pane light"><div class="big">' + inlineSvg(cand, 'light', 230, 'l' + (++uidn)) + '</div><div class="sizes">' +
    [128, 64, 48, 32, 24, 16].map(function (s) { return '<span>' + inlineSvg(cand, 'light', s, 'l' + (++uidn)) + '<em>' + s + '</em></span>'; }).join('') + '</div></div>';
  html += '<div class="hd2">night</div><div class="pane dark"><div class="big">' + inlineSvg(cand, 'dark', 230, 'd' + (++uidn)) + '</div><div class="sizes">' +
    [128, 64, 48, 32, 24, 16].map(function (s) { return '<span>' + inlineSvg(cand, 'dark', s, 'd' + (++uidn)) + '<em>' + s + '</em></span>'; }).join('') + '</div></div>';
  html += '<div class="hd2">38px header lockup (mock)</div><div class="lock l">' + inlineSvg(cand, 'light', 38, 'll' + (++uidn)) + '<img class="w" src="../../../wordmark/wordmark/wordmark-lower-light.svg"></div>';
  html += '<div class="lock d">' + inlineSvg(cand, 'dark', 38, 'dd' + (++uidn)) + '<img class="w" src="../../../wordmark/wordmark/wordmark-lower-dark.svg"></div>';
  html += '</div>';
});
html += '</div>';
fs.writeFileSync(path.join(BUILD, 'preview.html'), html);
console.log('wrote preview');
