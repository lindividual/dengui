import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import {
  buildTrace,
  translateCapturedEvents,
  validateCapturedSession,
} from './trace-web-evidence.mjs';

const observedEvents = [
  { type: 'instrumented', height: 636, at: 20 },
  { type: 'viewport', test_id: 'probe.list', height: 636, at: 22 },
  { type: 'mouseenter', test_id: 'probe.hover', at: 100 },
  { type: 'mouseleave', test_id: 'probe.hover', at: 180 },
  {
    type: 'wheel',
    test_id: 'probe.list',
    x: 260,
    y: 402,
    dx: 0,
    dy: 480,
    at: 220,
  },
  { type: 'scroll', test_id: 'probe.list', offset: 480, at: 240 },
];

const finalState = {
  demo: 'virtualprobe',
  count: 200,
  scroll_offset: 480,
  viewport_height: 636,
  hovered: false,
  scroll_events: 1,
  viewport_events: 1,
};

const metrics = {
  clientHeight: 636,
  scrollTop: 480,
  innerWidth: 520,
  innerHeight: 720,
  userAgent: 'node-test',
};

test('capture translation derives semantic intents and keeps wheel audit-only', () => {
  const events = translateCapturedEvents(observedEvents);
  assert.deepEqual(events.map(event => event.cmd), [
    'ui_viewport',
    'ui_hover',
    'ui_hover',
    'wheel',
    'ui_scroll',
  ]);
  assert.deepEqual(events.map(event => event.seq), [1, 2, 3, 4, 5]);
  assert.equal(events[1].request.hovered, true);
  assert.equal(events[2].request.hovered, false);
  assert.equal(events[3].request.cmd, 'wheel');
  assert.equal(events[3].request.test_id, undefined);
  assert.equal(events[4].request.offset, 480);
  assert.equal(events[4].source_capture_index, 5);
});

test('trace builder carries browser-derived final semantic state', () => {
  validateCapturedSession(observedEvents, finalState, metrics, {
    hover_entered: true,
    hover_left: true,
  });
  const trace = buildTrace({
    observedEvents,
    finalState,
    metrics,
    outPath: '/repo/fixtures/traces/example.trace.json',
    capturedAt: '2026-01-01T00:00:00.000Z',
  });
  assert.deepEqual(trace.headless_expect_state, {
    scroll_offset: 480,
    viewport_height: 636,
    hovered: false,
    scroll_events: 1,
    viewport_events: 1,
  });
  assert.equal(trace.capture.kind, 'web-dom-real-input');
  assert.equal(trace.capture.observed_events.length, observedEvents.length);
});

test('capture validation rejects input that did not reach the model', () => {
  assert.throws(
    () => validateCapturedSession(observedEvents, {
      ...finalState,
      scroll_events: 0,
    }, metrics, { hover_entered: true, hover_left: true }),
    /captured scroll count/,
  );
  assert.throws(
    () => validateCapturedSession(observedEvents, finalState, metrics, {
      hover_entered: false,
      hover_left: true,
    }),
    /hovered=true/,
  );
});

test('checked-in web fixture records real-capture provenance and replay boundary', () => {
  const fixture = JSON.parse(readFileSync(
    new URL('../fixtures/traces/virtualprobe-web-dom-real-input.trace.json', import.meta.url),
    'utf8',
  ));
  assert.equal(fixture.format, 'dengui-trace-v1');
  assert.equal(fixture.boundary, 'semantic_intent_only');
  assert.equal(fixture.capture.kind, 'web-dom-real-input');
  assert.match(fixture.capture.host_input_path, /Input\.dispatchMouseEvent/);
  assert.ok(fixture.capture.observed_events.some(event => event.type === 'wheel'));
  assert.ok(fixture.capture.observed_events.some(event => event.type === 'scroll'));
  assert.ok(fixture.events.some(event => event.cmd === 'ui_scroll'));
  assert.ok(fixture.events.some(event => event.cmd === 'wheel'));
  assert.equal(typeof fixture.headless_expect_state.scroll_offset, 'number');
  assert.deepEqual(
    fixture.events,
    translateCapturedEvents(fixture.capture.observed_events),
  );
});
