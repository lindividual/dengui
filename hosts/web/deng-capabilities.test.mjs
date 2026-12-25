import test from 'node:test';
import assert from 'node:assert/strict';
import { createDengCore, detectCapabilities } from './deng-core.js';

function makeMockBundle(onResolve) {
  let rev = 0;
  let nextEffectId = 1;
  const pending = new Map();
  let lastStep = null;

  return {
    deng_setup() {},
    deng_snapshot() {
      rev = 1;
      lastStep = {
        version: 2,
        rev,
        changed: true,
        view_model: { ok: true },
        effects: [],
        pending_effects: 0,
        sub_ops: [],
        active_subscriptions: 0,
        changed_slices: [],
        slices: {},
        cancelled_effects: [],
      };
      return JSON.stringify(lastStep);
    },
    deng_dispatch(raw) {
      const ev = JSON.parse(raw);
      rev += 1;
      const eff = {
        id: nextEffectId++,
        kind: ev.kind,
        payload: ev.payload ?? {},
        expects_result: true,
      };
      pending.set(eff.id, eff.kind);
      return JSON.stringify({
        version: 2,
        rev,
        changed: true,
        view_model: { requested: ev.kind },
        effects: [eff],
        pending_effects: pending.size,
        sub_ops: [],
        active_subscriptions: 0,
        changed_slices: [],
        slices: {},
        cancelled_effects: [],
      });
    },
    deng_resolve(id, raw) {
      const kind = pending.get(id);
      pending.delete(id);
      rev += 1;
      const parsed = JSON.parse(raw);
      onResolve?.(kind, parsed);
      return JSON.stringify({
        version: 2,
        rev,
        changed: true,
        view_model: { kind, result: parsed },
        effects: [],
        pending_effects: pending.size,
        sub_ops: [],
        active_subscriptions: 0,
        changed_slices: [],
        slices: {},
        cancelled_effects: [],
      });
    },
    deng_set_env() {
      return JSON.stringify({
        version: 2,
        rev,
        changed: false,
        effects: [],
        pending_effects: pending.size,
        sub_ops: [],
        active_subscriptions: 0,
        changed_slices: [],
        slices: {},
        cancelled_effects: [],
      });
    },
    deng_debug() {
      return JSON.stringify({ ok: true });
    },
  };
}

async function flushAsync() {
  for (let i = 0; i < 6; i += 1) {
    await new Promise((r) => setImmediate(r));
  }
}

test('detectCapabilities reports baseline and custom effects sorted without duplicates', () => {
  const caps = detectCapabilities({ 'custom.beta': async () => ({ ok: true }), 'storage.get': async () => ({ ok: true }) });
  assert.ok(caps.includes('custom.beta'));
  assert.ok(caps.includes('storage.get'));
  assert.ok(caps.includes('http.stream'));
  assert.equal(caps.filter((c) => c === 'storage.get').length, 1);
  const sorted = [...caps].sort();
  assert.deepEqual(caps, sorted);
});

test('web host rejects unsafe url.open schemes and falls back cleanly for clipboard.read and file_picker.pick', async () => {
  const results = [];
  const bundle = makeMockBundle((kind, parsed) => results.push({ kind, parsed }));
  const core = createDengCore(bundle);
  core.start();

  assert.ok(Array.isArray(core.getCapabilities()));
  assert.ok(core.getCapabilities().includes('http.stream'));

  core.dispatch({ kind: 'url.open', payload: { url: 'javascript:alert(1)' } });
  core.dispatch({ kind: 'url.open', payload: { url: '' } });
  core.dispatch({ kind: 'clipboard.read', payload: {} });
  core.dispatch({ kind: 'file_picker.pick', payload: { multiple: true } });
  await flushAsync();

  const byKind = (k) => results.filter((r) => r.kind === k);
  assert.equal(byKind('url.open').length, 2);
  assert.equal(byKind('url.open')[0].parsed.ok, false);
  assert.equal(byKind('url.open')[0].parsed.error.code, 'invalid_input');
  assert.equal(byKind('url.open')[1].parsed.ok, false);
  assert.equal(byKind('url.open')[1].parsed.error.code, 'invalid_input');

  assert.equal(byKind('clipboard.read').length, 1);
  assert.equal(byKind('clipboard.read')[0].parsed.ok, false);
  assert.equal(byKind('clipboard.read')[0].parsed.error.code, 'unsupported');

  assert.equal(byKind('file_picker.pick').length, 1);
  assert.equal(byKind('file_picker.pick')[0].parsed.ok, false);
  assert.equal(byKind('file_picker.pick')[0].parsed.error.code, 'unsupported');
});
