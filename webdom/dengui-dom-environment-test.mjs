// Regression harness for web platform facts. The fake DOM implements just the
// measurement/event surface the collector uses; real browser coverage lives in
// dengui-dom-environment-browser-test.mjs.

import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const context = vm.createContext({
  document: { getElementById: () => ({}) },
  console,
});

const source = readFileSync(new URL('./dengui-dom.js', import.meta.url), 'utf8')
  .replace(/\nmain\(\);\s*$/, '\n');

const harness = `
const windowListeners = new Map();
const documentListeners = new Map();
const visualViewportListeners = new Map();
let rootDirection = 'ltr';
const probeComputedStyle = {
  paddingTop: '3px',
  paddingBottom: '4px',
  paddingLeft: '5px',
  paddingRight: '7px',
};
const probe = {
  style: {},
  isConnected: false,
  setAttribute() {},
};
const reduceQuery = {
  matches: false,
  listeners: [],
  addEventListener(type, listener) {
    if (type === 'change') this.listeners.push(listener);
  },
};

function addListener(map, type, listener) {
  if (!map.has(type)) map.set(type, []);
  map.get(type).push(listener);
}

globalThis.window = {
  innerWidth: 500,
  innerHeight: 700,
  devicePixelRatio: 1,
  visualViewport: {
    width: 500,
    height: 700,
    addEventListener(type, listener) {
      addListener(visualViewportListeners, type, listener);
    },
  },
  addEventListener(type, listener) {
    addListener(windowListeners, type, listener);
  },
  removeEventListener() {},
  matchMedia() {
    return reduceQuery;
  },
  getComputedStyle(el) {
    if (el === probe) return probeComputedStyle;
    return { direction: rootDirection };
  },
};
document.visibilityState = 'visible';
document.documentElement = {};
document.body = {
  appendChild(el) {
    el.isConnected = true;
  },
};
document.createElement = () => probe;
document.addEventListener = (type, listener) => addListener(documentListeners, type, listener);

function fire(map, type) {
  for (const listener of map.get(type) || []) listener();
}

function assertEq(actual, expected, label) {
  const a = JSON.stringify(actual);
  const e = JSON.stringify(expected);
  if (a !== e) throw new Error(label + ': expected ' + e + ', got ' + a);
}

const initialFacts = collectPlatformFacts();
assertEq(initialFacts.viewport_width, 500, 'collects innerWidth viewport');
assertEq(initialFacts.viewport_height, 700, 'collects innerHeight viewport');
assertEq(initialFacts.scale, 1, 'collects devicePixelRatio');
assertEq(initialFacts.lifecycle, 'visible', 'collects exact visibility state');
assertEq(initialFacts.reduce_motion, false, 'collects reduce-motion query');
assertEq([
  initialFacts.safe_area_top,
  initialFacts.safe_area_bottom,
  initialFacts.safe_area_leading,
  initialFacts.safe_area_trailing,
], [3, 4, 5, 7], 'maps CSS safe-area insets in ltr');
assertEq('keyboard_visible' in initialFacts, false, 'does not synthesize keyboard visibility');
assertEq('keyboard_bottom_inset' in initialFacts, false, 'does not synthesize keyboard inset');
assertEq('font_scale' in initialFacts, false, 'does not synthesize font scale');
assertEq('horizontal_size_class' in initialFacts, false, 'does not synthesize horizontal size class');
assertEq('vertical_size_class' in initialFacts, false, 'does not synthesize vertical size class');

const originalMatchMedia = window.matchMedia;
delete window.matchMedia;
assertEq('reduce_motion' in collectPlatformFacts(), false, 'omits reduce motion when media queries are unavailable');
window.matchMedia = originalMatchMedia;

rootDirection = 'rtl';
const rtlFacts = collectPlatformFacts();
assertEq([
  rtlFacts.safe_area_leading,
  rtlFacts.safe_area_trailing,
], [7, 5], 'maps physical CSS insets to logical leading/trailing in rtl');
rootDirection = 'ltr';

const posted = [];
installPlatformFacts({
  deng_platform_info(json) {
    posted.push(JSON.parse(json));
  },
});
assertEq(posted.length, 1, 'install posts initial facts');
assertEq(posted[0].viewport_width, 500, 'initial post width');

fire(windowListeners, 'resize');
assertEq(posted.length, 1, 'unchanged resize is deduplicated');

window.innerWidth = 620;
fire(windowListeners, 'resize');
assertEq(posted.length, 2, 'viewport resize posts update');
assertEq(posted[1].viewport_width, 620, 'viewport resize carries new width');

document.visibilityState = 'hidden';
fire(documentListeners, 'visibilitychange');
assertEq(posted.length, 3, 'visibility change posts update');
assertEq(posted[2].lifecycle, 'hidden', 'visibility update uses exact hidden state');

window.devicePixelRatio = 2;
platformFactsTick();
assertEq(posted.length, 4, 'frame tick observes devicePixelRatio change');
assertEq(posted[3].scale, 2, 'devicePixelRatio update carries new scale');
platformFactsTick();
assertEq(posted.length, 4, 'unchanged devicePixelRatio tick is deduplicated');

reduceQuery.matches = true;
for (const listener of reduceQuery.listeners) listener();
assertEq(posted.length, 5, 'reduce-motion media change posts update');
assertEq(posted[4].reduce_motion, true, 'reduce-motion update carries true');

window.innerWidth = 621;
fire(visualViewportListeners, 'resize');
assertEq(posted.length, 6, 'visual viewport resize reaches same fact channel');
assertEq(posted[5].viewport_width, 621, 'visual viewport update uses layout width');
`;

vm.runInContext(source + '\n' + harness, context, { filename: 'dengui-dom.js' });

console.log('dengui-dom environment regression test passed');
