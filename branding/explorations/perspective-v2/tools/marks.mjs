// v2: D book/lamp — ink D cover rim + D-shaped pages fanning around the vertical spine.
const D2R = Math.PI / 180;
const COVER = 'M14 0H36A100 100 0 0 1 36 200H14Q0 200 0 186V14Q0 0 14 0Z';
const WINDOW = 'M36 18A82 82 0 0 1 36 182Z';
const RIM = COVER + ' ' + WINDOW;
function n(v) { return Math.round(v * 100) / 100; }
function tan(d) { return Math.tan(d * D2R); }

const DAY = {
  cover: ['#3B6187', '#1B334D', '#081522'], coverSide: '#0A1624', rim: '#FFD9A0', rimOp: 0.42,
  spine: ['#456E92', '#1C3550', '#0A1726'], spineTop: ['#4A7398', '#1E3954'], spineSide: '#07121E',
  page: ['#FFC96A', '#F6E4C1', '#F4E7CE'], pageEdge: '#0B1828', pageEdgeOp: 0.55,
  pinRing: '#0B1828', pin: '#FFC15A', pinHi: '#FFF6DD', rivet: '#FFC15A',
  shadow: '#0B1A2A', shadowOp: 0.3
};
const NIGHT = {
  cover: ['#FFFAEC', '#F6E6C8', '#E9CFA2'], coverSide: '#C4A97D', rim: '#FFFFFF', rimOp: 0.6,
  spine: ['#FFFCEF', '#EFDDB9', '#DCC294'], spineTop: ['#FFFBEF', '#F0DFBC'], spineSide: '#0D1B2B',
  page: ['#FFD27A', '#FFE8BA', '#FFF8EA'], pageEdge: '#12253A', pageEdgeOp: 0.9,
  pinRing: '#12253A', pin: '#FFC15A', pinHi: '#FFF6DD', rivet: '#B8741A',
  shadow: '#000000', shadowOp: 0.45
};
function defs(t, uid, o) {
  var d = '';
  d += '<linearGradient id="' + uid + '_cover" x1="0" y1="0" x2="136" y2="200" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="' + t.cover[0] + '"/><stop offset=".55" stop-color="' + t.cover[1] + '"/><stop offset="1" stop-color="' + t.cover[2] + '"/></linearGradient>';
  d += '<linearGradient id="' + uid + '_spine" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="' + t.spine[0] + '"/><stop offset=".5" stop-color="' + t.spine[1] + '"/><stop offset="1" stop-color="' + t.spine[2] + '"/></linearGradient>';
  d += '<linearGradient id="' + uid + '_sptop" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="' + t.spineTop[0] + '"/><stop offset="1" stop-color="' + t.spineTop[1] + '"/></linearGradient>';
  d += '<radialGradient id="' + uid + '_page" gradientUnits="userSpaceOnUse" cx="36" cy="100" r="100"><stop offset="0" stop-color="' + t.page[0] + '"/><stop offset=".3" stop-color="' + t.page[1] + '"/><stop offset="1" stop-color="' + t.page[2] + '"/></radialGradient>';
  d += '<radialGradient id="' + uid + '_root" gradientUnits="userSpaceOnUse" cx="36" cy="100" r="46"><stop offset="0" stop-color="#FFE9BC" stop-opacity=".95"/><stop offset=".45" stop-color="#FFB23E" stop-opacity=".55"/><stop offset="1" stop-color="#FFB23E" stop-opacity="0"/></radialGradient>';
  d += '<linearGradient id="' + uid + '_slit" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFD27A"/><stop offset=".5" stop-color="#FFB23E"/><stop offset="1" stop-color="#E88925"/></linearGradient>';
  d += '<radialGradient id="' + uid + '_pin" gradientUnits="userSpaceOnUse" cx="32" cy="98" r="9"><stop offset="0" stop-color="' + t.pinHi + '"/><stop offset=".45" stop-color="' + t.pin + '"/><stop offset="1" stop-color="#B8741A"/></radialGradient>';
  d += '<clipPath id="' + uid + '_win"><path d="' + WINDOW + '"/></clipPath>';
  d += '<filter id="' + uid + '_blur" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="' + (o.shadowBlur || 8) + '"/></filter>';
  return d;
}
function pageLeaf(sx, sh) {
  return '<g transform="translate(36 100) skewY(' + sh + ') scale(' + sx + ' 1) translate(-36 -100)"><path d="M36 20A80 80 0 0 1 36 180Z" fill="url(#__PG__)" stroke="__PE__" stroke-opacity="__PO__" stroke-width="1.5" stroke-linejoin="round"/></g>';
}
// options: pages [[sx,sh],...], frontRim (bool), frontSx/frontSh, peek (bool), spine (bool)
export function build(theme, uid, o) {
  var t = theme, defsS = defs(t, uid, o), b = '';
  var P = o.pages;
  var tf = 'translate(' + o.tx + ' ' + o.ty + ') rotate(' + o.rot + ') scale(' + o.s + ') translate(-69 -100)';
  if (o.drop !== false) b += '<g opacity="' + t.shadowOp + '" filter="url(#' + uid + '_blur)"><path d="' + COVER + '" fill="' + t.shadow + '" transform="translate(' + o.shift[0] + ' ' + o.shift[1] + ')"/></g>';
  if (o.peek) {
    // a few rounded page tabs peeking above the top arc, behind the cover
    for (var i = 0; i < 4; i++) {
      var a = -78 + i * 15, r = 97;
      var x = 36 + Math.cos(a * D2R) * r, y = 100 + Math.sin(a * D2R) * r;
      b += '<g transform="translate(' + o.shift[0] + ' ' + o.shift[1] + ') rotate(' + (a + 90) + ' ' + n(x) + ' ' + n(y) + ')"><rect x="' + n(x - 9) + '" y="' + n(y - 26) + '" width="18" height="28" rx="9" fill="' + t.page[2] + '" stroke="' + t.pageEdge + '" stroke-opacity="' + t.pageEdgeOp + '" stroke-width="1.3"/></g>';
    }
  }
  if (o.layers) o.layers.forEach(function (L) {
    b += '<g transform="translate(' + L[0] + ' ' + L[1] + ') translate(36 100) skewY(' + L[2] + ') scale(' + L[3] + ' 1) translate(-36 -100)">' +
      '<path d="' + COVER + '" fill="url(#' + uid + '_page)"/>' +
      '<path d="' + RIM + '" fill="url(#' + uid + '_cover)" fill-rule="evenodd"/>' +
      '<path d="M36 0A100 100 0 0 1 36 200" fill="none" stroke="' + t.rim + '" stroke-opacity="' + t.rimOp + '" stroke-width="2.6"/>' +
      '</g>';
  });
  if (o.thickness !== false) b += '<path d="' + COVER + '" fill="' + t.coverSide + '" transform="translate(' + o.shift[0] + ' ' + o.shift[1] + ')"/>';
  b += '<path d="' + RIM + '" fill="url(#' + uid + '_cover)" fill-rule="evenodd"/>';
  b += '<path d="M36 0A100 100 0 0 1 36 200" fill="none" stroke="' + t.rim + '" stroke-opacity="' + t.rimOp + '" stroke-width="2.8"/>';
  // pages fan (clipped to the D window)
  b += '<g clip-path="url(#' + uid + '_win)">';
  P.forEach(function (p, i) {
    b += pageLeaf(p[0], p[1]).replace('__PG__', uid + '_page').replace('__PE__', t.pageEdge).replace('__PO__', t.pageEdgeOp);
  });
  b += '<circle cx="36" cy="100" r="50" fill="url(#' + uid + '_root)"/>';
  b += '</g>';
  // window inner edge highlight
  b += '<path d="' + WINDOW + '" fill="none" stroke="' + t.rim + '" stroke-opacity="' + n(t.rimOp * 0.45) + '" stroke-width="1.6"/>';
  // front cover rim (ajar) over the pages
  if (o.frontRim) {
    var fr = '<g transform="translate(36 100) skewY(' + (o.frontSh || 3) + ') scale(' + (o.frontSx || 0.88) + ' 1) translate(-36 -100)">' + '<path d="' + RIM + '" fill="url(#' + uid + '_cover)" fill-rule="evenodd"/><path d="M36 0A100 100 0 0 1 36 200" fill="none" stroke="' + t.rim + '" stroke-opacity="' + t.rimOp + '" stroke-width="2.6"/></g>';
    b += fr;
  }
  // spine bar (front cover seen edge-on / thick binding)
  var U = o.spineUp || [6, -8];
  var sx0 = 35;
  b += '<path d="M' + sx0 + ' 0L' + sx0 + ' 200L' + (sx0 + U[0]) + ' ' + (200 + U[1]) + 'L' + (sx0 + U[0]) + ' ' + U[1] + 'Z" fill="' + t.spineSide + '"/>';
  b += '<rect x="0" y="0" width="35" height="200" rx="10" fill="url(#' + uid + '_spine)" transform="translate(' + U[0] + ' ' + U[1] + ')"/>';
  b += '<rect x="' + (U[0] + 5) + '" y="' + (U[1] + 8) + '" width="24" height="184" rx="8" fill="none" stroke="#FFFFFF" stroke-opacity=".18" stroke-width="1.6"/>';
  b += '<rect x="' + (U[0] + 22) + '" y="' + (U[1] + 42) + '" width="3.4" height="116" rx="1.7" fill="url(#' + uid + '_slit)"/>';
  b += '<circle cx="' + (U[0] + 12) + '" cy="26" r="3.2" fill="' + t.rivet + '"/><circle cx="' + (U[0] + 12) + '" cy="174" r="3.2" fill="' + t.rivet + '"/>';
  b += '<rect x="31" y="70" width="3" height="60" rx="1.5" fill="url(#' + uid + '_slit)"/>';
  b += '<circle cx="32" cy="100" r="7.4" fill="' + t.pinRing + '"/><circle cx="32" cy="100" r="4.8" fill="url(#' + uid + '_pin)"/>';
  return { defs: defsS, body: '<g transform="' + tf + '">' + b + '</g>' };
}

var P4 = [[0.99, 0], [0.945, 2], [0.89, 4], [0.825, 6]];
var P3 = [[0.985, 0], [0.94, 2], [0.885, 4]];
export const CANDS = [
  { slug: 'R1-d-fan', name: 'D Fan — rim + fanned D pages + spine', tile: false, opt: { shift: [7, -9], pages: P4, frontRim: false, spineUp: [6, -8], rot: -3, s: 0.258, tx: 31.5, ty: 32.6, drop: true } },
  { slug: 'R2-d-fan-ajar', name: 'D Fan Ajar — front cover rim swung open', tile: false, opt: { shift: [7, -9], pages: P4, frontRim: true, frontSx: 0.9, frontSh: 3, spineUp: [6, -8], rot: -3, s: 0.258, tx: 31.5, ty: 32.6, drop: true } },
  { slug: 'R1L-d-fan-layers', name: 'D Fan Layers — clear D face + 3 fanned D cover/page layers behind', tile: false, opt: { shift: [7, -9], pages: P4, frontRim: false, spineUp: [6, -8], layers: [[13, -13, -2.5, 1.01], [8.5, -8.5, -0.5, 1.0], [4, -4, 1.5, 0.99]], rot: -3, s: 0.232, tx: 30.6, ty: 32.4, drop: true } },
  { slug: 'R3-d-fan-peek', name: 'D Fan Peek — page tabs above the cover', tile: false, opt: { shift: [7, -9], pages: P3, peek: true, frontRim: false, spineUp: [6, -8], rot: -3, s: 0.248, tx: 31.5, ty: 32.6, drop: true } }
];
export function inlineSvg(cand, mode, size, uid) {
  var t = mode === 'light' ? DAY : NIGHT;
  var m = build(t, uid, cand.opt);
  return '<svg xmlns="http://www.w3.org/2000/svg" width="' + size + '" height="' + size + '" viewBox="0 0 64 64"><defs>' + m.defs + '</defs>' + m.body + '</svg>';
}
