// Deterministic regression harness for DOM raster-leaf painting. The fake
// canvas records the exact painting operations that matter for the raster
// contract: DPR sizing, aspect-fit transforms, text emission, vector painting,
// and balanced clipping.

import { readFileSync } from 'node:fs';
import vm from 'node:vm';

class FakePath2D {
  constructor(data) {
    this.data = data;
  }
}

class FakeCanvasContext {
  constructor() {
    this.ops = [];
    this.depth = 0;
    this.fillStyle = '';
    this.font = '';
    this.textBaseline = '';
  }

  measureText(text) {
    return { width: String(text).length * 6 };
  }

  setTransform(...args) { this.ops.push(['setTransform', ...args]); }
  clearRect(...args) { this.ops.push(['clearRect', ...args]); }
  save() { this.depth += 1; this.ops.push(['save']); }
  restore() { this.depth -= 1; this.ops.push(['restore']); }
  beginPath() { this.ops.push(['beginPath']); }
  rect(...args) { this.ops.push(['rect', ...args]); }
  clip() { this.ops.push(['clip']); }
  translate(...args) { this.ops.push(['translate', ...args]); }
  scale(...args) { this.ops.push(['scale', ...args]); }
  moveTo(...args) { this.ops.push(['moveTo', ...args]); }
  arcTo(...args) { this.ops.push(['arcTo', ...args]); }
  closePath() { this.ops.push(['closePath']); }
  fill(path) { this.ops.push(['fill', this.fillStyle, path instanceof FakePath2D ? path.data : null]); }
  fillText(...args) { this.ops.push(['fillText', ...args]); }
}

class FakeHTMLCanvasElement {
  constructor(width, height) {
    this.clientWidth = width;
    this.clientHeight = height;
    this.width = 0;
    this.height = 0;
    this.context = new FakeCanvasContext();
  }

  getContext(kind) {
    if (kind !== '2d') throw new Error(`unexpected context kind ${kind}`);
    return this.context;
  }
}

const context = vm.createContext({
  document: { getElementById: () => ({}) },
  console,
  HTMLCanvasElement: FakeHTMLCanvasElement,
  Path2D: FakePath2D,
  window: { devicePixelRatio: 2 },
});

const source = readFileSync(new URL('./dengui-dom.js', import.meta.url), 'utf8')
  .replace(/\nmain\(\);\s*$/, '\n');

const harness = `
function assert(condition, message) {
  if (!condition) throw new Error(message);
}

function assertEq(actual, expected, message) {
  const a = JSON.stringify(actual);
  const e = JSON.stringify(expected);
  if (a !== e) throw new Error(message + ': expected ' + e + ', got ' + a);
}

function opIndex(ctx, predicate, start = 0) {
  for (let i = start; i < ctx.ops.length; i++) {
    if (predicate(ctx.ops[i])) return i;
  }
  return -1;
}

function paint(commands) {
  const canvas = new HTMLCanvasElement(200, 200);
  paintRaster(canvas, {
    raster: {
      viewport_width: 100,
      viewport_height: 50,
      commands,
    },
  });
  return canvas;
}

const canvas = paint([
  { cmd: 'rect', x: 0, y: 0, w: 100, h: 50, color: -65536, radius: 2 },
  { cmd: 'text', x: 4, y: 6, text: 'hello', size: 10, bold: false, color: -16777216, maxW: 40 },
  { cmd: 'clipPush', x: 20, y: 0, w: 40, h: 50 },
  {
    cmd: 'shape', x: 10, y: 5, w: 20, h: 10,
    path: 'M0 0h10v10h-10z', viewport: 10, color: -16711936,
  },
  { cmd: 'clipPop' },
]);
const ctx = canvas.context;

assertEq([canvas.width, canvas.height], [400, 400], 'raster canvas backing store follows DPR');
assertEq(ctx.ops[0], ['setTransform', 2, 0, 0, 2, 0, 0], 'raster paint starts in logical coordinates');
assertEq(ctx.ops[1], ['clearRect', 0, 0, 200, 200], 'raster paint clears the logical rect');
assertEq(ctx.ops[4], ['rect', 0, 0, 200, 200], 'raster leaf clips to its DOM rect');
assertEq(ctx.ops[6], ['translate', 0, 50], 'wide raster viewport is vertically centered');
assertEq(ctx.ops[7], ['scale', 2, 2], 'raster viewport aspect-fit scale');

const textIndex = opIndex(ctx, op => op[0] === 'fillText');
assert(textIndex > 0, 'raster text command emits fillText');
assertEq(ctx.ops[textIndex], ['fillText', 'hello', 4, 6], 'raster text position remains in viewport coordinates');

let clipPushIndex = -1;
for (let i = 0; i + 3 < ctx.ops.length; i++) {
  if (ctx.ops[i][0] === 'save' && ctx.ops[i + 2][0] === 'rect' && ctx.ops[i + 3][0] === 'clip') {
    clipPushIndex = i;
    break;
  }
}
assert(clipPushIndex > 0, 'nested raster clipPush saves before clipping');
const shapeIndex = opIndex(ctx, op => op[0] === 'fill' && op[2] === 'M0 0h10v10h-10z');
assert(shapeIndex > clipPushIndex, 'shape paints inside nested clip');
const shapeTranslateIndex = opIndex(
  ctx,
  op => op[0] === 'translate' && op[1] === 15 && op[2] === 5,
  clipPushIndex,
);
assert(shapeTranslateIndex > clipPushIndex && shapeTranslateIndex < shapeIndex, 'square shape aspect-fit centers in its target rect');
const clipPopIndex = opIndex(ctx, op => op[0] === 'restore', shapeIndex);
assert(clipPopIndex > shapeIndex, 'nested raster clip closes after shape');
assertEq(ctx.depth, 0, 'balanced raster commands leave no canvas state behind');

const unbalanced = paint([
  { cmd: 'clipPush', x: 0, y: 0, w: 10, h: 10 },
  { cmd: 'rect', x: 0, y: 0, w: 5, h: 5, color: -16777216, radius: 0 },
]);
assertEq(unbalanced.context.depth, 0, 'missing raster clipPop is balanced by the painter');

const extraPop = paint([
  { cmd: 'rect', x: 0, y: 0, w: 5, h: 5, color: -16777216, radius: 0 },
  { cmd: 'clipPop' },
  { cmd: 'rect', x: 6, y: 6, w: 5, h: 5, color: -16777216, radius: 0 },
]);
assertEq(extraPop.context.depth, 0, 'extra raster clipPop cannot pop the leaf state');

const rectangular = paint([
  {
    cmd: 'shape', x: 10, y: 5, w: 20, h: 10,
    path: 'M0 0h65v29h-65z', viewport_width: 20, viewport_height: 5, color: -16776961,
  },
]);
const rectangularTranslate = opIndex(
  rectangular.context,
  op => op[0] === 'translate' && op[1] === 10 && op[2] === 7.5,
);
assert(rectangularTranslate > 0, 'rectangular vector viewport aspect-fit centers on the unused axis');
assertEq(
  rectangular.context.ops[rectangularTranslate + 1],
  ['scale', 1, 1],
  'rectangular vector viewport uses the limiting uniform scale',
);
`;

vm.runInContext(source + '\n' + harness, context, { filename: 'dengui-dom.js' });

console.log('dengui-dom raster regression test passed');
