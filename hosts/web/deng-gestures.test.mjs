import test from 'node:test';
import assert from 'node:assert/strict';
import { bindGestures } from './deng-composition.js';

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
