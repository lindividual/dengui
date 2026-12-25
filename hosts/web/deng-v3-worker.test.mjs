import test from "node:test";
import assert from "node:assert/strict";
import { createDengV3WorkerClient } from "./deng-v3-worker.js";

class FakeWorker {
  constructor() {
    this.listeners = new Set();
    this.posts = [];
  }
  addEventListener(type, listener) {
    if (type === "message") this.listeners.add(listener);
  }
  removeEventListener(type, listener) {
    if (type === "message") this.listeners.delete(listener);
  }
  postMessage(message) {
    this.posts.push(message);
  }
  emit(message) {
    for (const listener of [...this.listeners]) {
      listener({
        data: {
          $deng_v3_worker: 1,
          type: "frame",
          reqId: 0,
          raw: JSON.stringify(message),
        },
      });
    }
  }
  terminate() {}
}

const frame = (rev, ops = []) => ({ version: 3, rev, ops });
const resetFrame = (rev) => ({
  version: 3,
  rev,
  ops: [{ op: "reset", root: { spec: { kind: "text", text: "Recovered" } } }],
});
const tick = () => new Promise((resolve) => setTimeout(resolve, 0));

test("V3 worker client queues a rapid burst of consecutive frames without resetting", async () => {
  const worker = new FakeWorker();
  const applied = [];
  const client = createDengV3WorkerClient(worker, {
    onFrame: (message) => applied.push(message.rev),
  });
  worker.emit(frame(1));
  await tick();
  assert.deepEqual(applied, [1]);

  worker.emit(frame(2));
  worker.emit(frame(3));
  await tick();
  assert.deepEqual(applied, [1, 2, 3], "consecutive deltas should drain FIFO without Reset");
  assert.equal(worker.posts.length, 0, "no Reset should be requested for consecutive frames");
  client.dispose();
});

test("V3 worker client requests Reset only on a genuine revision gap", async () => {
  const worker = new FakeWorker();
  const applied = [];
  const client = createDengV3WorkerClient(worker, {
    onFrame: (message) => applied.push(message.rev),
  });
  worker.emit(frame(1));
  await tick();
  assert.deepEqual(applied, [1]);

  worker.emit(frame(3));
  await tick();
  assert.deepEqual(applied, [1], "a gap must not apply a relative delta to an old tree");
  assert.equal(worker.posts.at(-1)?.type, "reset", "gap should request a Reset snapshot");

  worker.emit(resetFrame(4));
  await tick();
  assert.deepEqual(applied, [1, 4], "full Reset snapshot should heal the skipped revision");
  client.dispose();
});

test("V3 worker client filters stale revisions and accepts consecutive frames", async () => {
  const worker = new FakeWorker();
  const applied = [];
  const client = createDengV3WorkerClient(worker, {
    onFrame: (message) => applied.push(message.rev),
  });
  worker.emit(frame(1));
  await tick();
  worker.emit(frame(1));
  worker.emit(frame(2));
  await tick();
  assert.deepEqual(applied, [1, 2]);
  worker.emit(frame(2));
  await tick();
  assert.deepEqual(applied, [1, 2]);
  client.dispose();
});

test("V3 worker client keeps lastRev across reset and ignores pre-reset frames", async () => {
  const worker = new FakeWorker();
  const applied = [];
  const client = createDengV3WorkerClient(worker, {
    onFrame: (message) => applied.push(message.rev),
  });
  worker.emit(frame(1));
  await tick();
  worker.emit(resetFrame(2));
  await tick();
  assert.deepEqual(applied, [1, 2]);

  client.reset();
  worker.emit(frame(1));
  await tick();
  assert.deepEqual(applied, [1, 2], "pre-reset stale frames must be ignored");
  worker.emit(resetFrame(3));
  await tick();
  assert.deepEqual(applied, [1, 2, 3]);
  client.dispose();
});

test("V3 worker client can disable coalescing and keeps every frame in order", async () => {
  const worker = new FakeWorker();
  const applied = [];
  const client = createDengV3WorkerClient(worker, {
    coalesce: false,
    onFrame: (message) => applied.push(message.rev),
  });
  worker.emit(frame(1));
  worker.emit(frame(2));
  worker.emit(frame(3));
  await tick();
  assert.deepEqual(applied, [1, 2, 3]);
  client.dispose();
});
