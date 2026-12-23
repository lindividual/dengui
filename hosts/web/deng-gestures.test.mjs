import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { bindGestures, evaluateGestureBindings, evaluateGestureSnap } from './deng-composition.js';

function surface(kinds) {
  const el = Object.assign(new EventTarget(), {
    isConnected: true, style: {}, setPointerCapture() {}, setAttribute() {}, removeAttribute() {},
  });
  const events = [];
  bindGestures(el, { id: 'card', kinds, live: true, axis: 'both' }, e => events.push(e));
  const pointer = (type, x = 0) => el.dispatchEvent(Object.assign(new Event('pointer' + type),
    { pointerId: 1, button: 0, clientX: x, clientY: 0 }));
  return { el, events, pointer };
}

test('long press fires once, excludes tap and stops on movement', t => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  const { pointer, events } = surface(['Tap', 'LongPress']);
  pointer('down');
  t.mock.timers.tick(499);
  assert.equal(events.length, 0);
  t.mock.timers.tick(1);
  pointer('up');
  pointer('down');
  pointer('move', 30);
  t.mock.timers.tick(600);
  pointer('up', 30);
  assert.deepEqual(events.map(e => e.kind), ['LongPress']);
});

test('single tap waits for the second tap and unbinding clears timers', t => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  const { el, pointer, events } = surface(['Tap', 'DoubleTap', 'LongPress']);
  pointer('down');
  pointer('up');
  assert.equal(events.length, 0);
  t.mock.timers.tick(300);
  assert.deepEqual(events.map(e => e.kind), ['Tap']);
  pointer('down');
  pointer('up');
  pointer('down');
  bindGestures(el, null);
  t.mock.timers.tick(600);
  assert.equal(events.length, 1);
});

test('lost capture cancels the drag once and never emits a swipe', () => {
  const { el, pointer, events } = surface(['Drag', 'Swipe']);
  pointer('down');
  pointer('move', 65);
  el.dispatchEvent(Object.assign(new Event('lostpointercapture'), { pointerId: 1 }));
  pointer('up', 80);
  assert.deepEqual(events.map(e => e.phase), ['Started', 'Changed', 'Cancelled']);
});

test('declarative bindings and spring snap conformance', () => {
  const fixture = JSON.parse(
    fs.readFileSync(new URL('../../testing/conformance/gesture_bindings_v1.json', import.meta.url), 'utf8'),
  );
  for (const c of fixture.binding_cases) {
    const t = evaluateGestureBindings(c.spec, c.delta, c.scale, c.rotation);
    assert.ok(Math.abs(t.offsetX - c.expected.offsetX) < 1e-6, c.name);
    assert.ok(Math.abs(t.offsetY - c.expected.offsetY) < 1e-6, c.name);
    assert.ok(Math.abs(t.scale - c.expected.scale) < 1e-6, c.name);
    assert.ok(Math.abs(t.rotation - c.expected.rotation) < 1e-6, c.name);
    assert.ok(Math.abs(t.opacity - c.expected.opacity) < 1e-6, c.name);
  }
  for (const c of fixture.snap_cases) {
    const d = evaluateGestureSnap({ axis: c.axis, snap: c.snap }, c.delta, c.velocity);
    assert.equal(d.committed, c.expected.committed, c.name);
    assert.equal(d.direction, c.expected.direction, c.name);
    assert.equal(d.targetOffset, c.expected.targetOffset, c.name);
  }
});

test('spring snap dispatches only committed state transitions when live is false', () => {
  const el = Object.assign(new EventTarget(), {
    isConnected: true, style: {}, setPointerCapture() {}, setAttribute() {}, removeAttribute() {},
  });
  const events = [];
  bindGestures(el, {
    id: 'card',
    kinds: ['Drag', 'Swipe'],
    axis: 'horizontal',
    live: false,
    preview: false,
    bindings: [{ property: 'OffsetX', source: 'Drag', factor: 1, min: -120, max: 120, rubber_band: 0.25 }],
    snap: { threshold: 80, velocity_threshold: 0, stiffness: 320, damping: 28, commit_target: 160 },
  }, e => events.push(e));

  const pointer = (type, x, t) => {
    const ev = new Event('pointer' + type);
    Object.assign(ev, { pointerId: 1, button: 0, clientX: x, clientY: 0 });
    Object.defineProperty(ev, 'timeStamp', { value: t });
    el.dispatchEvent(ev);
  };

  // Below threshold: updates locally, dispatches 0 events
  pointer('down', 0, 0);
  pointer('move', 40, 16);
  assert.equal(el.style.translate, '40px 0px');
  pointer('up', 40, 32);
  assert.equal(events.length, 0);
  assert.equal(el.style.translate, '');

  // Above threshold: settles to commit_target and emits committed Drag + Swipe
  pointer('down', 0, 100);
  pointer('move', 95, 116);
  pointer('up', 95, 132);
  assert.deepEqual(events.map(e => e.kind), ['Drag', 'Swipe']);
  assert.equal(el.style.translate, '160px 0px');
});
