// Regression harness for DOM viewport facts. The fake ResizeObserver and
// timer queue model the browser behaviour that matters here: observe()
// schedules an initial notification, and setTimeout callbacks run later.

import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const context = vm.createContext({
  document: { getElementById: () => ({}) },
  console,
});

const source = readFileSync(new URL('./dengui-dom.js', import.meta.url), 'utf8')
  .replace(/\nmain\(\);\s*$/, '\n');

const harness = `
const timers = [];
const observers = [];
globalThis.setTimeout = (fn) => { timers.push(fn); return timers.length; };
globalThis.window = { addEventListener() {}, removeEventListener() {} };
globalThis.ResizeObserver = class {
  constructor(callback) {
    this.callback = callback;
    this.connected = false;
    observers.push(this);
  }
  observe() {
    this.connected = true;
    timers.push(() => { if (this.connected) this.callback([]); });
  }
  disconnect() { this.connected = false; }
};

function flush() {
  while (timers.length > 0) timers.shift()();
}

function resize(el, width, height) {
  el.clientWidth = width;
  el.clientHeight = height;
  for (const o of observers) if (o.connected) o.callback([]);
}

function fakeScroll(axis, width, height) {
  return { clientWidth: width, clientHeight: height, style: {} };
}

function scrollRec(axis, on) {
  return {
    kind: 'scroll',
    props: axis ? [{ type: 'scroll-axis', value: axis }] : [],
    on,
  };
}

function assertEq(actual, expected, label) {
  const a = JSON.stringify(actual);
  const e = JSON.stringify(expected);
  if (a !== e) throw new Error(label + ': expected ' + e + ', got ' + a);
}

const posted = [];
const api = { deng_ui_event: (handler, payload) => posted.push([handler, payload]) };

// Horizontal scroll: the fact is the cross-axis height, never the width.
const h = fakeScroll('horizontal', 900, 120);
wireEvents(h, scrollRec('horizontal', [['viewport', 7]]), api);
flush();
assertEq(posted, [[7, '120']], 'horizontal scroll reports clientHeight once');

// An update op rewires events; the same handler must keep its observer and
// last reported height instead of re-posting an unchanged fact.
const observerCount = observers.length;
wireEvents(h, scrollRec('horizontal', [['viewport', 7], ['scroll', 8]]), api);
wireEvents(h, scrollRec('horizontal', [['viewport', 7]]), api);
flush();
assertEq(observers.length, observerCount, 'same-handler rewire reuses observer');
assertEq(posted, [[7, '120']], 'same-handler rewire does not re-post');

// Width-only changes are not viewport facts; height changes are.
resize(h, 1200, 120);
assertEq(posted, [[7, '120']], 'width-only resize is not a viewport fact');
resize(h, 1200, 150);
assertEq(posted, [[7, '120'], [7, '150']], 'height resize posts new fact');

// Removing the handler disconnects observation.
posted.length = 0;
wireEvents(h, scrollRec('horizontal', []), api);
resize(h, 1200, 180);
flush();
assertEq(posted, [], 'removed viewport handler stops reporting');

// Re-adding a handler is a fresh subscription and reports current geometry.
wireEvents(h, scrollRec('horizontal', [['viewport', 9]]), api);
flush();
assertEq(posted, [[9, '180']], 're-added handler reports current height');

// Vertical scroll reports clientHeight as before.
posted.length = 0;
const v = fakeScroll('', 400, 657);
wireEvents(v, scrollRec(null, [['viewport', 11]]), api);
flush();
assertEq(posted, [[11, '657']], 'vertical scroll reports clientHeight');

// A deferred initial post from a wiring that was cleaned up before it ran
// must not fire, even when the same handler is wired again.
posted.length = 0;
const d = fakeScroll('', 400, 300);
wireEvents(d, scrollRec(null, [['viewport', 12]]), api);
cleanupViewportEvent(d);
wireEvents(d, scrollRec(null, [['viewport', 12]]), api);
flush();
assertEq(posted, [[12, '300']], 'stale deferred post is dropped');
`;

vm.runInContext(source + '\n' + harness, context, { filename: 'dengui-dom.js' });

console.log('dengui-dom viewport regression test passed');
