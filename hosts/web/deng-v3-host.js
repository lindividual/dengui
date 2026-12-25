// Full Web runtime adapter for Dengui V3 apps.
// Connects `PrimitiveTree` with the shared Effect & Subscription runners from
// `deng-core.js` and keeps platform `Environment` values synchronized.

import { PrimitiveTree } from "./deng-primitive-tree.js";
import { createSubscriptions, createEffectRunner } from "./deng-core.js";

/**
 * Snapshot browser viewport, color scheme, reduced-motion preference, and locale
 * into the shape expected by MoonBit `@core.Environment`.
 */
export function readBrowserEnv(win = globalThis) {
  const width = Math.max(1, Math.round(Number(win?.innerWidth) || 1024));
  const height = Math.max(1, Math.round(Number(win?.innerHeight) || 768));
  const matchMedia = typeof win?.matchMedia === "function" ? win.matchMedia.bind(win) : null;
  const dark = Boolean(matchMedia?.("(prefers-color-scheme: dark)")?.matches);
  const reduceMotion = Boolean(matchMedia?.("(prefers-reduced-motion: reduce)")?.matches);
  const locale = String(win?.navigator?.language || "en-US");
  return {
    viewport_width: width,
    viewport_height: height,
    horizontal_size_class: width < 600 ? "compact" : "regular",
    color_scheme: dark ? "dark" : "light",
    reduce_motion: reduceMotion,
    locale,
  };
}

/**
 * Bridge `Frame` side effects (`cancelled_effects`, `sub_ops`, `effects`) into
 * `deng-core.js`'s subscription and effect runners.
 */
export function createV3EffectBridge(onResolve, { effects } = {}) {
  let disposed = false;
  const safeResolve = (id, payload) => {
    if (disposed) return;
    onResolve(id, payload);
  };
  const subs = createSubscriptions(safeResolve);
  const runner = createEffectRunner(subs, effects, safeResolve, () => disposed);

  return {
    applyFrame(frame) {
      if (disposed || !frame || typeof frame !== "object") return;
      if (Array.isArray(frame.cancelled_effects) && frame.cancelled_effects.length > 0) {
        runner.cancel(frame.cancelled_effects);
      }
      if (Array.isArray(frame.sub_ops) && frame.sub_ops.length > 0) {
        subs.apply(frame.sub_ops);
      }
      if (Array.isArray(frame.effects)) {
        for (const eff of frame.effects) {
          runner.run(eff);
        }
      }
    },
    dispose() {
      if (disposed) return;
      disposed = true;
      runner.cancelAll();
      subs.stopAll();
    },
  };
}

/**
 * Mount a compiled MoonBit V3 bundle onto `rootElement` with full Wire v3
 * rendering, Effect/Sub resolution, and reactive browser `Environment` syncing.
 */
export function mountV3App(
  rootElement,
  bundle,
  {
    effects,
    onCustomSlot = null,
    onError = null,
    syncEnv = true,
    windowObj = globalThis,
    documentObj = globalThis.document,
  } = {},
) {
  const snapshotFn = bundle.v3_snapshot ?? bundle.deng_snapshot;
  const dispatchFn = bundle.v3_dispatch ?? bundle.deng_dispatch;
  const resolveFn = bundle.v3_resolve ?? bundle.deng_resolve;
  const setEnvFn = bundle.v3_set_env ?? bundle.deng_set_env;
  const resetFn = bundle.v3_reset ?? bundle.deng_reset;

  if (typeof snapshotFn !== "function" || typeof dispatchFn !== "function") {
    throw new TypeError("V3 bundle must export v3_snapshot/v3_dispatch (or deng_snapshot/deng_dispatch)");
  }

  let disposed = false;
  const reportError = (err) => {
    if (typeof onError === "function") onError(err);
    else console.error("[dengui-v3]", err);
  };

  let effectBridge = null;
  const applyRawFrame = (raw) => {
    if (disposed) return null;
    const frame = typeof raw === "string" ? JSON.parse(raw) : raw;
    if (frame?.error) {
      reportError(new Error(frame.error));
      return null;
    }
    tree.applyMessage(frame);
    effectBridge.applyFrame(frame);
    return frame;
  };

  const resolve = (effectId, resultObj) => {
    if (disposed || typeof resolveFn !== "function") return null;
    const encoded = typeof resultObj === "string" ? resultObj : JSON.stringify(resultObj ?? null);
    return applyRawFrame(resolveFn(effectId, encoded));
  };

  const dispatch = (eventObj) => {
    if (disposed) return null;
    const encoded = typeof eventObj === "string" ? eventObj : JSON.stringify(eventObj);
    return applyRawFrame(dispatchFn(encoded));
  };

  const setEnv = (envObj) => {
    if (disposed || typeof setEnvFn !== "function") return null;
    const encoded = typeof envObj === "string" ? envObj : JSON.stringify(envObj);
    return applyRawFrame(setEnvFn(encoded));
  };

  const reset = () => {
    if (disposed || typeof resetFn !== "function") return null;
    return applyRawFrame(resetFn());
  };

  effectBridge = createV3EffectBridge(resolve, { effects });
  const tree = new PrimitiveTree(rootElement, {
    document: documentObj,
    onAction: dispatch,
    onCustomSlot,
  });

  applyRawFrame(snapshotFn());

  const cleanups = [];
  if (syncEnv && typeof setEnvFn === "function" && windowObj) {
    const pushEnv = () => {
      if (!disposed) setEnv(readBrowserEnv(windowObj));
    };
    pushEnv();
    if (typeof windowObj.addEventListener === "function") {
      windowObj.addEventListener("resize", pushEnv);
      cleanups.push(() => windowObj.removeEventListener("resize", pushEnv));
    }
    if (typeof windowObj.matchMedia === "function") {
      for (const query of ["(prefers-color-scheme: dark)", "(prefers-reduced-motion: reduce)"]) {
        const mq = windowObj.matchMedia(query);
        if (mq && typeof mq.addEventListener === "function") {
          mq.addEventListener("change", pushEnv);
          cleanups.push(() => mq.removeEventListener("change", pushEnv));
        }
      }
    }
  }

  return {
    tree,
    dispatch,
    resolve,
    setEnv,
    reset,
    dispose() {
      if (disposed) return;
      disposed = true;
      for (const fn of cleanups) fn();
      cleanups.length = 0;
      effectBridge.dispose();
      tree.dispose();
    },
  };
}
