// Cross-host Web conformance suite for Dengui (Node.js ESM).
// Usage: node hosts/web/conformance.test.mjs [path/to/bundle.js]
import assert from 'node:assert/strict';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { createDengCore } from './deng-core.js';

const bundleArg = process.argv[2] ?? './dist/web/todo/bundle.js';
const bundleUrl = pathToFileURL(path.resolve(bundleArg)).href;
const bundle = await import(bundleUrl);

// 1 & 2: Synchronous throw and rejected Promise both resolve structured error and settle cleanly
{
  const core = createDengCore(bundle, {
    effects: {
      'storage.get': async () => {
        throw new Error('sync boom');
      },
      'storage.set': () => Promise.reject(new Error('async reject')),
      'timer.after': async () => ({ ok: true }),
    },
  });
  core.start();
  core.dispatch({ type: 'edit_draft', text: 'conformance' });
  core.dispatch({ type: 'add' });
  await new Promise((r) => setTimeout(r, 60));
  const settled = core.debug({ cmd: 'wait_settle' });
  assert.equal(settled.settled, true, `expected settled after throw/reject: ${JSON.stringify(settled)}`);
  assert.equal(settled.pending_effects, 0);
}

// 3: Cancelled effects abort in-flight AbortSignal and do not resolve late
{
  let firstSignal = null;
  let callCount = 0;
  const core = createDengCore(bundle, {
    effects: {
      'storage.get': async () => ({ ok: true, found: false, value: null }),
      'storage.set': async () => ({ ok: true }),
      'timer.after': (_payload, signal) =>
        new Promise((resolve) => {
          callCount += 1;
          if (callCount === 1) {
            firstSignal = signal;
          }
          const t = setTimeout(() => resolve({ ok: true }), 40);
          signal.addEventListener('abort', () => {
            clearTimeout(t);
            resolve({ ok: false, error: 'aborted' });
          });
        }),
    },
  });
  core.start();
  core.dispatch({ type: 'edit_draft', text: 'first' });
  core.dispatch({ type: 'add' });
  await Promise.resolve();
  core.dispatch({ type: 'edit_draft', text: 'second' });
  core.dispatch({ type: 'add' });
  await Promise.resolve();
  assert.ok(firstSignal && firstSignal.aborted, 'expected first toast timer AbortSignal to be aborted on replacement');
  await new Promise((r) => setTimeout(r, 80));
  const settled = core.debug({ cmd: 'wait_settle' });
  assert.equal(settled.settled, true, `expected settled after cancellation: ${JSON.stringify(settled)}`);
}

// 4: Deterministic trace_start -> dispatch -> trace_stop -> trace_replay verification
{
  const core = createDengCore(bundle, {
    effects: {
      'storage.get': async () => ({ ok: true, found: false, value: null }),
      'storage.set': async () => ({ ok: true }),
      'timer.after': async () => ({ ok: true }),
    },
  });
  core.start();
  await new Promise((r) => setTimeout(r, 40));
  const started = core.debug({ cmd: 'trace_start' });
  assert.equal(started.ok, true);
  core.dispatch({ type: 'edit_draft', text: 'trace item' });
  core.dispatch({ type: 'add' });
  await new Promise((r) => setTimeout(r, 40));
  const stopped = core.debug({ cmd: 'trace_stop' });
  assert.equal(stopped.ok, true);
  assert.ok(stopped.count >= 2);
  const replay = core.debug({ cmd: 'trace_replay' });
  assert.equal(replay.verified, true, `trace_replay not verified: ${JSON.stringify(replay)}`);
  assert.deepEqual(replay.errors, []);
}

console.log(`web conformance ok: ${bundleArg}`);
