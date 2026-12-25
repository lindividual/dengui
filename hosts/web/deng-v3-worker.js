// Optional off-main-thread Web Worker bridge for DengUI V3.
// Protocol: pure JSON Wire v3 `{ version: 3, rev, ops, slices }` messages
// with latest-frame coalescing on the UI thread.

const MSG_TAG = 1;

/**
 * Call inside a Web Worker scope to host any compiled MoonBit V3 module
 * exposing `v3_snapshot`, `v3_dispatch`, `v3_set_env`, and `v3_reset`.
 */
export function attachDengV3Worker(module, selfScope = globalThis) {
  const onMessage = (event) => {
    const msg = event?.data;
    if (!msg || typeof msg !== "object" || msg.$deng_v3_worker !== MSG_TAG) return;
    const reqId = msg.reqId;
    try {
      let raw;
      switch (msg.type) {
        case "snapshot":
          raw = module.v3_snapshot();
          break;
        case "dispatch":
          raw = module.v3_dispatch(msg.payload);
          break;
        case "resolve": {
          const resolveFn = module.v3_resolve ?? module.deng_resolve;
          if (typeof resolveFn !== "function") {
            throw new Error("V3 worker module does not export v3_resolve/deng_resolve");
          }
          raw = resolveFn(msg.effectId, msg.payload);
          break;
        }
        case "set_env":
          raw = module.v3_set_env(msg.payload);
          break;
        case "reset":
          raw = module.v3_reset();
          break;
        default:
          throw new Error(`Unknown V3 worker command: ${msg.type}`);
      }
      selfScope.postMessage({
        $deng_v3_worker: MSG_TAG,
        type: "frame",
        reqId,
        raw,
      });
    } catch (err) {
      selfScope.postMessage({
        $deng_v3_worker: MSG_TAG,
        type: "error",
        reqId,
        error: String(err?.message ?? err ?? "v3 worker error"),
      });
    }
  };

  if (typeof selfScope.addEventListener === "function") {
    selfScope.addEventListener("message", onMessage);
  } else {
    selfScope.onmessage = onMessage;
  }

  return () => {
    if (typeof selfScope.removeEventListener === "function") {
      selfScope.removeEventListener("message", onMessage);
    } else if (selfScope.onmessage === onMessage) {
      selfScope.onmessage = null;
    }
  };
}

/**
 * Main-thread client for `attachDengV3Worker`.
 * Coalesces rapid incoming frames so only the newest Wire v3 message is committed
 * per animation frame (or microtask when rAF is unavailable).
 */
export function createDengV3WorkerClient(
  worker,
  { onFrame = null, onError = null, coalesce = true } = {},
) {
  let nextReqId = 1;
  let disposed = false;
  let pendingFrames = [];
  let flushHandle = null;
  let lastRev = 0;
  let resyncPending = false;

  const isResetFrame = (msg) =>
    Array.isArray(msg.ops) && msg.ops.some((op) => op && op.op === "reset");

  const requestResync = () => {
    if (resyncPending || disposed) return;
    resyncPending = true;
    post("reset");
  };

  const scheduleFlush = () => {
    if (flushHandle != null || disposed) return;
    if (typeof globalThis.requestAnimationFrame === "function") {
      flushHandle = globalThis.requestAnimationFrame(() => {
        flushHandle = null;
        flush();
      });
    } else {
      flushHandle = queueMicrotask(() => {
        flushHandle = null;
        flush();
      });
    }
  };

  const flush = () => {
    if (disposed || pendingFrames.length === 0) return;
    const batch = pendingFrames;
    pendingFrames = [];
    for (const msg of batch) {
      if (disposed) break;
      if (msg.error) {
        onError?.(new Error(msg.error));
        continue;
      }
      if (typeof msg.rev === "number") {
        if (msg.rev <= lastRev) continue;
        const full = isResetFrame(msg);
        if (!full && msg.rev !== lastRev + 1) {
          requestResync();
          break;
        }
        lastRev = msg.rev;
        if (full) resyncPending = false;
      }
      onFrame?.(msg);
    }
  };

  const handleWorkerMessage = (event) => {
    if (disposed) return;
    const data = event?.data;
    if (!data || typeof data !== "object" || data.$deng_v3_worker !== MSG_TAG) return;
    if (data.type === "error") {
      onError?.(new Error(data.error || "v3 worker error"));
      return;
    }
    if (data.type !== "frame") return;

    let parsed;
    try {
      parsed = JSON.parse(data.raw);
    } catch (err) {
      onError?.(err);
      return;
    }
    if (parsed?.error) {
      onError?.(new Error(parsed.error));
      return;
    }

    if (!coalesce) {
      if (typeof parsed.rev === "number") {
        if (parsed.rev <= lastRev) return;
        if (!isResetFrame(parsed) && parsed.rev !== lastRev + 1) {
          requestResync();
          return;
        }
        lastRev = parsed.rev;
        if (isResetFrame(parsed)) resyncPending = false;
      }
      onFrame?.(parsed);
      return;
    }

    if (isResetFrame(parsed)) {
      pendingFrames = [parsed];
    } else {
      pendingFrames.push(parsed);
    }
    scheduleFlush();
  };

  if (typeof worker.addEventListener === "function") {
    worker.addEventListener("message", handleWorkerMessage);
  } else {
    worker.onmessage = handleWorkerMessage;
  }

  const post = (type, payload, extra = undefined) => {
    if (disposed) return;
    const reqId = nextReqId++;
    worker.postMessage({
      $deng_v3_worker: MSG_TAG,
      reqId,
      type,
      payload,
      ...extra,
    });
  };

  return {
    snapshot() {
      post("snapshot");
    },
    dispatch(eventObj) {
      const payload = typeof eventObj === "string" ? eventObj : JSON.stringify(eventObj);
      post("dispatch", payload);
    },
    resolve(effectId, resultObj) {
      const payload = typeof resultObj === "string" ? resultObj : JSON.stringify(resultObj ?? null);
      post("resolve", payload, { effectId });
    },
    setEnv(envObj) {
      const payload = typeof envObj === "string" ? envObj : JSON.stringify(envObj);
      post("set_env", payload);
    },
    reset() {
      pendingFrames = [];
      resyncPending = false;
      post("reset");
    },
    dispose() {
      if (disposed) return;
      disposed = true;
      pendingFrames = [];
      if (flushHandle != null && typeof globalThis.cancelAnimationFrame === "function") {
        globalThis.cancelAnimationFrame(flushHandle);
      }
      flushHandle = null;
      if (typeof worker.removeEventListener === "function") {
        worker.removeEventListener("message", handleWorkerMessage);
      } else if (worker.onmessage === handleWorkerMessage) {
        worker.onmessage = null;
      }
      worker.terminate?.();
    },
  };
}
