import test from "node:test";
import assert from "node:assert/strict";
import { mountV3App, readBrowserEnv } from "./deng-v3-host.js";
import { attachDengV3Worker, createDengV3WorkerClient } from "./deng-v3-worker.js";

function createMockDocument() {
  const makeEl = (tag) => {
    const attrs = new Map();
    const childNodes = [];
    const el = {
      tagName: tag.toUpperCase(),
      style: {},
      textContent: "",
      parentNode: null,
      childNodes,
      setAttribute: (k, v) => attrs.set(k, String(v)),
      getAttribute: (k) => attrs.get(k) ?? null,
      removeAttribute: (k) => attrs.delete(k),
      addEventListener() {},
      removeEventListener() {},
      insertBefore(node, ref) {
        if (node.parentNode) node.parentNode.removeChild(node);
        const idx = ref ? childNodes.indexOf(ref) : -1;
        if (idx >= 0) childNodes.splice(idx, 0, node);
        else childNodes.push(node);
        node.parentNode = el;
        return node;
      },
      appendChild(node) {
        return el.insertBefore(node, null);
      },
      removeChild(node) {
        const idx = childNodes.indexOf(node);
        if (idx >= 0) childNodes.splice(idx, 1);
        node.parentNode = null;
        return node;
      },
      remove() {
        if (el.parentNode) el.parentNode.removeChild(el);
      },
    };
    return el;
  };
  return {
    createElement: (tag) => makeEl(tag),
  };
}

const wait = (ms = 25) => new Promise((r) => setTimeout(r, ms));

test("mountV3App runs async effects, resolves into DOM, and forwards full browser env", async () => {
  const doc = createMockDocument();
  const root = doc.createElement("div");
  const seenEnvs = [];
  let rev = 1;

  const bundle = {
    v3_snapshot: () => JSON.stringify({
      version: 3,
      rev: rev++,
      ops: [
        { op: "mount", id: 1, parent: 0, index: 0, spec: { kind: "text", text: "Loading" } },
      ],
      effects: [
        { id: 10, kind: "custom.fetch", payload: { id: 42 }, expects_result: true },
      ],
      sub_ops: [],
      cancelled_effects: [],
    }),
    v3_dispatch: () => JSON.stringify({ version: 3, rev: rev++, ops: [] }),
    v3_resolve: (effectId, raw) => {
      const parsed = JSON.parse(raw);
      return JSON.stringify({
        version: 3,
        rev: rev++,
        ops: [
          {
            op: "update_props",
            id: 1,
            spec: { kind: "text", text: `Done:${effectId}:${parsed.name}` },
            modifiers: [],
          },
        ],
      });
    },
    v3_set_env: (raw) => {
      seenEnvs.push(JSON.parse(raw));
      return JSON.stringify({ version: 3, rev: rev++, ops: [] });
    },
    v3_reset: () => JSON.stringify({
      version: 3,
      rev: rev++,
      ops: [{ op: "reset", root: { spec: { kind: "text", text: "Reset" } } }],
    }),
  };

  const fakeWin = {
    innerWidth: 420,
    innerHeight: 844,
    navigator: { language: "zh-CN" },
    matchMedia: (q) => ({
      matches: q.includes("dark") || q.includes("reduce"),
      addEventListener() {},
      removeEventListener() {},
    }),
    addEventListener() {},
    removeEventListener() {},
  };

  const env = readBrowserEnv(fakeWin);
  assert.deepEqual(env, {
    viewport_width: 420,
    viewport_height: 844,
    horizontal_size_class: "compact",
    color_scheme: "dark",
    reduce_motion: true,
    locale: "zh-CN",
  });

  const app = mountV3App(root, bundle, {
    documentObj: doc,
    windowObj: fakeWin,
    effects: {
      "custom.fetch": async (payload) => {
        await wait(5);
        return { name: `Item-${payload.id}` };
      },
    },
  });

  assert.equal(seenEnvs.length, 1);
  assert.equal(seenEnvs[0].color_scheme, "dark");
  assert.equal(seenEnvs[0].reduce_motion, true);
  assert.equal(seenEnvs[0].locale, "zh-CN");

  await wait(30);
  assert.equal(app.tree.element(1).textContent, "Done:10:Item-42");
  app.dispose();
});

test("mountV3App cancels in-flight effects and manages interval subscriptions", async () => {
  const doc = createMockDocument();
  const root = doc.createElement("div");
  let rev = 1;
  let aborted = false;
  const resolved = [];

  const bundle = {
    v3_snapshot: () => JSON.stringify({
      version: 3,
      rev: rev++,
      ops: [{ op: "mount", id: 1, parent: 0, index: 0, spec: { kind: "text", text: "0" } }],
      effects: [{ id: 99, kind: "slow.task", payload: {}, expects_result: true }],
      sub_ops: [{ op: "start", id: 7, key: "heartbeat", kind: "interval", payload: { ms: 15 } }],
      cancelled_effects: [],
    }),
    v3_dispatch: (raw) => {
      const ev = JSON.parse(raw);
      if (ev.action === "cancel") {
        return JSON.stringify({
          version: 3,
          rev: rev++,
          ops: [],
          cancelled_effects: [99],
          sub_ops: [{ op: "stop", id: 7, key: "heartbeat" }],
        });
      }
      return JSON.stringify({ version: 3, rev: rev++, ops: [] });
    },
    v3_resolve: (id, raw) => {
      resolved.push({ id, payload: JSON.parse(raw) });
      return JSON.stringify({ version: 3, rev: rev++, ops: [] });
    },
  };

  const app = mountV3App(root, bundle, {
    documentObj: doc,
    syncEnv: false,
    effects: {
      "slow.task": (_payload, signal) =>
        new Promise((resolve) => {
          const timer = setTimeout(() => resolve({ ok: true }), 80);
          signal.addEventListener("abort", () => {
            aborted = true;
            clearTimeout(timer);
            resolve({ ok: false });
          });
        }),
    },
  });

  await wait(40);
  assert.ok(resolved.some((r) => r.id === 7), "expected interval subscription tick");
  app.dispatch({ type: "dengui.action", node: 0, action: "cancel" });
  assert.equal(aborted, true, "expected cancelled_effects to abort slow.task");
  const ticksAfterStop = resolved.filter((r) => r.id === 7).length;
  await wait(60);
  assert.equal(resolved.filter((r) => r.id === 7).length, ticksAfterStop, "subscription should stop cleanly");
  assert.equal(resolved.some((r) => r.id === 99), false, "aborted effect must not resolve");
  app.dispose();
});

test("V3 worker forwards resolve(effectId, payload) cleanly", async () => {
  const hostListeners = new Set();
  const workerListeners = new Set();
  const fakeSelf = {
    addEventListener: (t, fn) => { if (t === "message") workerListeners.add(fn); },
    removeEventListener: (t, fn) => { if (t === "message") workerListeners.delete(fn); },
    postMessage: (data) => { for (const fn of [...hostListeners]) fn({ data }); },
  };
  const fakeWorker = {
    addEventListener: (t, fn) => { if (t === "message") hostListeners.add(fn); },
    removeEventListener: (t, fn) => { if (t === "message") hostListeners.delete(fn); },
    postMessage: (data) => { for (const fn of [...workerListeners]) fn({ data }); },
    terminate() {},
  };

  const calls = [];
  const detach = attachDengV3Worker(
    {
      v3_snapshot: () => JSON.stringify({ version: 3, rev: 1, ops: [] }),
      v3_dispatch: () => JSON.stringify({ version: 3, rev: 2, ops: [] }),
      v3_resolve: (id, payload) => {
        calls.push({ id, payload });
        return JSON.stringify({ version: 3, rev: 2, ops: [] });
      },
      v3_set_env: () => JSON.stringify({ version: 3, rev: 2, ops: [] }),
      v3_reset: () => JSON.stringify({ version: 3, rev: 2, ops: [{ op: "reset", root: { spec: { kind: "column" } } }] }),
    },
    fakeSelf,
  );

  const frames = [];
  const client = createDengV3WorkerClient(fakeWorker, {
    onFrame: (f) => frames.push(f.rev),
  });
  client.snapshot();
  await wait(10);
  client.resolve(12, { ok: true, value: "hi" });
  await wait(10);
  assert.deepEqual(frames, [1, 2]);
  assert.deepEqual(calls, [{ id: 12, payload: JSON.stringify({ ok: true, value: "hi" }) }]);
  client.dispose();
  detach();
});
