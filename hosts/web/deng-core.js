// Generic event-driven MoonBit Core runtime for the Web.
// Zero requestAnimationFrame polling: state updates happen synchronously on
// dispatch/resolve/setEnv, and effects/subscriptions resolve asynchronously.

function createSubscriptions(emit) {
  const entries = new Map();

  function stop(key) {
    const existing = entries.get(key);
    if (!existing) return;
    entries.delete(key);
    existing.cancel();
  }

  function start(op) {
    stop(op.key);
    if (op.kind === 'interval') {
      const ms = Math.max(10, Number(op.payload?.ms ?? 1000));
      let tick = 0;
      const timer = setInterval(() => {
        tick += 1;
        emit(op.id, { tick });
      }, ms);
      entries.set(op.key, { id: op.id, cancel: () => clearInterval(timer) });
    } else if (op.kind === 'network') {
      if (typeof window === 'undefined' || typeof window.addEventListener !== 'function') {
        const online = typeof navigator !== 'undefined' ? navigator.onLine !== false : true;
        emit(op.id, { online });
        entries.set(op.key, { id: op.id, cancel: () => {} });
        return;
      }
      const notify = () => emit(op.id, { online: navigator.onLine !== false });
      window.addEventListener('online', notify);
      window.addEventListener('offline', notify);
      notify();
      entries.set(op.key, {
        id: op.id,
        cancel: () => {
          window.removeEventListener('online', notify);
          window.removeEventListener('offline', notify);
        },
      });
    } else if (op.kind === 'ws') {
      if (typeof WebSocket === 'undefined') {
        entries.set(op.key, {
          id: op.id,
          cancel: () => {},
          send: () => ({ ok: false, error: 'WebSocket unavailable' }),
        });
        return;
      }
      const url = String(op.payload?.url ?? '');
      const ws = new WebSocket(url);
      ws.addEventListener('open', () => emit(op.id, { type: 'open' }));
      ws.addEventListener('close', () => emit(op.id, { type: 'close' }));
      ws.addEventListener('error', () =>
        emit(op.id, { type: 'error', error: 'websocket error' })
      );
      ws.addEventListener('message', (ev) => {
        try {
          emit(op.id, JSON.parse(String(ev.data)));
        } catch {
          emit(op.id, { type: 'text', body: String(ev.data) });
        }
      });
      entries.set(op.key, {
        id: op.id,
        cancel: () => ws.close(),
        send: (msg) => {
          if (ws.readyState !== WebSocket.OPEN) {
            return { ok: false, error: 'websocket not open' };
          }
          ws.send(typeof msg === 'string' ? msg : JSON.stringify(msg));
          return { ok: true };
        },
      });
    }
  }

  return {
    apply(ops) {
      if (!Array.isArray(ops)) return;
      for (const op of ops) {
        if (op.op === 'stop') stop(op.key);
        else if (op.op === 'start') start(op);
      }
    },
    send(key, msg) {
      const entry = entries.get(key);
      if (!entry || typeof entry.send !== 'function') {
        return { ok: false, error: `subscription not active: ${key}` };
      }
      return entry.send(msg);
    },
  };
}

function defaultEffects(subs) {
  return {
    'storage.get': async (payload) => {
      try {
        const key = String(payload?.key ?? '');
        const value = window.localStorage.getItem(key);
        if (value === null) return { ok: true, found: false, value: null };
        return { ok: true, found: true, value };
      } catch (err) {
        return { ok: false, error: String(err?.message ?? err) };
      }
    },
    'storage.set': async (payload) => {
      try {
        const key = String(payload?.key ?? '');
        const value = String(payload?.value ?? '');
        window.localStorage.setItem(key, value);
        return { ok: true };
      } catch (err) {
        return { ok: false, error: String(err?.message ?? err) };
      }
    },
    'storage.remove': async (payload) => {
      try {
        window.localStorage.removeItem(String(payload?.key ?? ''));
        return { ok: true };
      } catch (err) {
        return { ok: false, error: String(err?.message ?? err) };
      }
    },
    'timer.after': (payload, signal) =>
      new Promise((resolve) => {
        if (signal?.aborted) {
          resolve({ ok: false, cancelled: true });
          return;
        }
        const ms = Math.max(0, Number(payload?.ms ?? 0));
        const timer = setTimeout(() => {
          signal?.removeEventListener('abort', onAbort);
          resolve({ ok: true });
        }, ms);
        const onAbort = () => {
          clearTimeout(timer);
          resolve({ ok: false, cancelled: true });
        };
        signal?.addEventListener('abort', onAbort, { once: true });
      }),
    'clipboard.write': async (payload) => {
      try {
        await navigator.clipboard.writeText(String(payload?.text ?? ''));
        return { ok: true };
      } catch (err) {
        return { ok: false, error: String(err?.message ?? err) };
      }
    },
    'http.request': async (payload, signal) => {
      try {
        const res = await fetch(String(payload?.url ?? ''), {
          method: String(payload?.method ?? 'GET'),
          headers: payload?.headers ?? {},
          body: payload?.body,
          credentials: payload?.credentials ?? 'include',
          signal,
        });
        const body = await res.text();
        return { ok: res.ok, status: res.status, body };
      } catch (err) {
        return { ok: false, error: String(err?.message ?? err) };
      }
    },
    'http.upload': async (payload, signal) => {
      try {
        const form = new FormData();
        if (payload?.body !== undefined && payload?.body !== null) {
          form.append(String(payload?.field_name ?? 'file'), new Blob([String(payload.body)]), String(payload?.file_path ?? 'upload.bin'));
        }
        const res = await fetch(String(payload?.url ?? ''), {
          method: String(payload?.method ?? 'POST'),
          headers: payload?.headers ?? {},
          body: form,
          credentials: payload?.credentials ?? 'include',
          signal,
        });
        const body = await res.text();
        return { ok: res.ok, status: res.status, body };
      } catch (err) {
        return { ok: false, error: String(err?.message ?? err) };
      }
    },
    'http.download': async (payload, signal) => {
      try {
        const res = await fetch(String(payload?.url ?? ''), {
          headers: payload?.headers ?? {},
          credentials: payload?.credentials ?? 'include',
          signal,
        });
        const buf = await res.arrayBuffer();
        return {
          ok: res.ok,
          status: res.status,
          bytes: buf.byteLength,
          dest_path: String(payload?.dest_path ?? ''),
        };
      } catch (err) {
        return { ok: false, error: String(err?.message ?? err) };
      }
    },
    'file.stat': async () => ({ ok: false, error: 'file.stat not supported in browser sandbox' }),
    'file.delete': async () => ({ ok: false, error: 'file.delete not supported in browser sandbox' }),
    'file.copy': async () => ({ ok: false, error: 'file.copy not supported in browser sandbox' }),
    'db.batch': async () => ({ ok: false, error: 'sqlite db.batch requires native host or custom web handler' }),
    'db.migrate': async () => ({ ok: false, error: 'sqlite db.migrate requires native host or custom web handler' }),
    'ws.send': async (payload) =>
      subs.send(String(payload?.key ?? ''), payload?.message ?? null),
    'haptic.impact': async () => ({ ok: true }),
  };
}

import {
  isValuesPatch,
  decodeCompactUiText,
  isValidDateValue,
  applyValuesPatchToScreen,
} from './deng-semantic-protocol.generated.js';
import { decodeBinaryStep, decodeBinaryRowPage } from './deng-wire-binary.js';

export { isValuesPatch, decodeCompactUiText, isValidDateValue, applyValuesPatchToScreen };

export function createFrameCoalescer(onFlush, scheduleFrame) {
  const defaultSchedule = (cb) => {
    if (typeof requestAnimationFrame === 'function') {
      const id = requestAnimationFrame(cb);
      return () => {
        if (typeof cancelAnimationFrame === 'function') cancelAnimationFrame(id);
      };
    }
    const id = setTimeout(cb, 16);
    return () => clearTimeout(id);
  };
  const schedule = scheduleFrame ?? defaultSchedule;
  const queue = [];
  let cancelPending = null;

  function flush() {
    const cancel = cancelPending;
    cancelPending = null;
    if (cancel) cancel();
    if (queue.length === 0) return;
    const batch = queue.map((e) => e.payload);
    queue.length = 0;
    onFlush(batch);
  }

  function enqueue(payload, key = null) {
    if (key != null) {
      for (let i = queue.length - 1; i >= 0; i -= 1) {
        if (queue[i].key === key) queue.splice(i, 1);
      }
    }
    queue.push({ key, payload });
    if (cancelPending == null) {
      cancelPending = schedule(() => flush());
    }
  }

  function cancel() {
    const cancelFn = cancelPending;
    cancelPending = null;
    if (cancelFn) cancelFn();
    queue.length = 0;
  }

  return {
    enqueue,
    flush,
    cancel,
    get pendingCount() {
      return queue.length;
    },
  };
}

const utf8Encoder = new TextEncoder();

export function createDengCore(bundle, options = {}) {
  const directRows = bundle.deng_web_host?.().readRows;
  const useBinary =
    options.binary !== false &&
    typeof bundle.deng_snapshot_bin === 'function' &&
    typeof bundle.deng_dispatch_bin === 'function' &&
    typeof bundle.deng_resolve_bin === 'function' &&
    typeof bundle.deng_set_env_bin === 'function';
  const callSnapshot = () =>
    useBinary ? decodeBinaryStep(bundle.deng_snapshot_bin()) : JSON.parse(bundle.deng_snapshot());
  const callDispatch = (json) =>
    useBinary
      ? decodeBinaryStep(bundle.deng_dispatch_bin(utf8Encoder.encode(json)))
      : JSON.parse(bundle.deng_dispatch(json));
  const callResolve = (id, json) =>
    useBinary
      ? decodeBinaryStep(bundle.deng_resolve_bin(id, utf8Encoder.encode(json)))
      : JSON.parse(bundle.deng_resolve(id, json));
  const callSetEnv = (json) =>
    useBinary
      ? decodeBinaryStep(bundle.deng_set_env_bin(utf8Encoder.encode(json)))
      : JSON.parse(bundle.deng_set_env(json));
  let viewModel = null;
  let rev = 0;
  let pendingEffects = 0;
  let activeSubscriptions = 0;
  let slices = {};
  const listeners = new Set();
  const sliceListeners = new Map();
  const inFlightEffects = new Map();
  let isDraining = false;
  const opQueue = [];

  function runSerialized(fn) {
    if (!isDraining) {
      isDraining = true;
      let result;
      try {
        result = fn();
        for (let i = 0; i < opQueue.length; i += 1) {
          opQueue[i]();
        }
      } finally {
        opQueue.length = 0;
        isDraining = false;
      }
      return result;
    }
    opQueue.push(fn);
    return null;
  }

  const subs = createSubscriptions((subId, payload) => {
    runSerialized(() => {
      const step = callResolve(subId, JSON.stringify(payload ?? null));
      applyStep(step);
    });
  });
  const handlers = { ...defaultEffects(subs), ...(options.effects ?? {}) };

  function runEffect(eff) {
    const handler = handlers[eff.kind];
    const controller = new AbortController();
    inFlightEffects.set(eff.id, controller);
    Promise.resolve()
      .then(() =>
        handler
          ? handler(eff.payload, controller.signal)
          : { ok: false, error: `unhandled effect kind: ${eff.kind}` }
      )
      .catch((err) => ({
        ok: false,
        error: String(err?.message ?? err ?? 'effect error'),
      }))
      .then((result) => {
        inFlightEffects.delete(eff.id);
        if (controller.signal.aborted) return;
        if (eff.expects_result) {
          runSerialized(() => {
            const step = callResolve(eff.id, JSON.stringify(result ?? null));
            applyStep(step);
          });
        }
      });
  }

  function applyStep(step) {
    if (!step || typeof step.rev !== 'number') return;
    rev = step.rev;
    pendingEffects = step.pending_effects ?? 0;
    activeSubscriptions = step.active_subscriptions ?? activeSubscriptions;
    if (Array.isArray(step.cancelled_effects)) {
      for (const effId of step.cancelled_effects) {
        const controller = inFlightEffects.get(effId);
        if (controller) {
          controller.abort();
          inFlightEffects.delete(effId);
        }
      }
    }
    const updatedSlices = [];
    if (step.slices && typeof step.slices === 'object') {
      const entries = Object.entries(step.slices);
      if (entries.length > 0) {
        slices = { ...slices };
        for (const [key, value] of entries) {
          if (value === null) {
            delete slices[key];
          } else if (isValuesPatch(value) && slices[key] && typeof slices[key] === 'object') {
            slices[key] = applyValuesPatchToScreen(slices[key], value.$values);
          } else {
            slices[key] = value;
          }
          updatedSlices.push([key, value]);
        }
      }
    }
    const hadViewModel = viewModel !== null;
    if (step.view_model !== undefined && (step.changed || viewModel === null)) {
      viewModel = step.view_model;
    }
    if (step.changed || (!hadViewModel && viewModel !== null)) {
      for (const listener of listeners) {
        listener(viewModel, {
          rev,
          pendingEffects,
          activeSubscriptions,
          changedSlices: step.changed_slices ?? [],
          slices,
        });
      }
    }
    for (const [key, value] of updatedSlices) {
      const subsForKey = sliceListeners.get(key);
      if (!subsForKey) continue;
      for (const listener of subsForKey) {
        // All slice notifications in this step refer to the same snapshot.
        // A container can bind a child from it regardless of key order.
        listener(value, { rev, key, slices });
      }
    }
    if (Array.isArray(step.sub_ops)) {
      subs.apply(step.sub_ops);
    }
    if (Array.isArray(step.effects)) {
      for (const eff of step.effects) {
        runEffect(eff);
      }
    }
  }

  function bootstrap(env) {
    return runSerialized(() => {
      if (typeof bundle.deng_setup === 'function') {
        bundle.deng_setup();
      }
      // The first environment step includes every surviving slice plus
      // startup effects. Publish it once at the real window size.
      const step = env === undefined ? callSnapshot() : callSetEnv(JSON.stringify(env));
      applyStep(step);
      return viewModel;
    });
  }

  function start() { return bootstrap(); }

  let isFlushingCoalesced = false;
  const coalescer = createFrameCoalescer((batch) => {
    isFlushingCoalesced = true;
    try {
      if (batch.length === 1) dispatch(batch[0]);
      else dispatchBatch(batch);
    } finally {
      isFlushingCoalesced = false;
    }
  }, options.scheduleFrame);

  function flushCoalesced() {
    coalescer.flush();
  }

  function dispatch(event) {
    if (!isFlushingCoalesced) coalescer.flush();
    return runSerialized(() => {
      const step = callDispatch(JSON.stringify(event));
      applyStep(step);
      return step;
    });
  }

  function dispatchCoalesced(event, key = null) {
    if (event && typeof event === 'object' && Object.hasOwn(event, '$dengui_row')) {
      coalescer.flush();
      return dispatch(event);
    }
    coalescer.enqueue(event, key);
  }

  function dispatchBatch(events) {
    if (!isFlushingCoalesced) coalescer.flush();
    return runSerialized(() => {
      const step = callDispatch(JSON.stringify(events));
      applyStep(step);
      return step;
    });
  }

  // A row generation changes only when the selected list input changes.
  // Unrelated revisions (e.g. a clock tick) keep an outstanding range valid.
  function readRows(key, offset = 0, limit = 20, generation = slices[key]?.generation) {
    const hasBinRows = options.binary !== false && typeof bundle.deng_rows_bin === 'function';
    if (!directRows && !hasBinRows && typeof bundle.deng_rows !== 'function') {
      throw new Error('Bundle has no row binding');
    }
    if (!Object.hasOwn(slices, key) || typeof key !== 'string' ||
        !Number.isInteger(generation) || generation < 1 || generation > 2147483647 ||
        slices[key]?.generation !== generation) throw new Error('Missing or stale row source');
    if (!Number.isInteger(offset) || offset < 0 || offset > 2147483647 ||
        !Number.isInteger(limit) || limit < 1 || limit > 100) throw new RangeError('Invalid row range');
    const reply = directRows
      ? directRows(key, offset, limit, generation)
      : hasBinRows
        ? decodeBinaryRowPage(bundle.deng_rows_bin(key, offset, limit, generation))
        : JSON.parse(bundle.deng_rows(key, offset, limit, generation));
    if (!reply.ok || reply.generation !== generation || reply.offset !== offset ||
        reply.total !== slices[key].count || !Array.isArray(reply.items) ||
        reply.items.length !== Math.min(limit,Math.max(0,reply.total - offset))) {
      throw new Error(reply.error ?? 'Invalid row response');
    }
    return reply;
  }

  function setEnv(env) {
    if (!isFlushingCoalesced) coalescer.flush();
    return runSerialized(() => {
      const step = callSetEnv(JSON.stringify(env));
      applyStep(step);
      return step;
    });
  }

  function debug(command) {
    const raw = typeof command === 'string' ? command : JSON.stringify(command);
    const execute = () => {
      const response = JSON.parse(bundle.deng_debug(raw));
      if (response?.step) applyStep(response.step);
      return response;
    };
    // Inspect the current revision synchronously inside a listener. Mutations
    // must wait until every listener has received that same revision.
    if (isDraining) {
      let cmd;
      try {
        cmd = JSON.parse(raw)?.cmd;
      } catch {
        return execute();
      }
      if (cmd !== 'dispatch' && cmd !== 'resolve' && cmd !== 'set_env') return execute();
    }
    return runSerialized(execute);
  }

  function subscribe(listener) {
    listeners.add(listener);
    if (viewModel !== null) {
      listener(viewModel, {
        rev,
        pendingEffects,
        activeSubscriptions,
        changedSlices: [],
        slices,
      });
    }
    return () => listeners.delete(listener);
  }

  function subscribeSlice(key, listener) {
    let set = sliceListeners.get(key);
    if (!set) {
      set = new Set();
      sliceListeners.set(key, set);
    }
    set.add(listener);
    if (Object.prototype.hasOwnProperty.call(slices, key)) {
      listener(slices[key], { rev, key, slices });
    }
    return () => {
      const current = sliceListeners.get(key);
      if (!current) return;
      current.delete(listener);
      if (current.size === 0) {
        sliceListeners.delete(key);
      }
    };
  }

  // Pass a bounded viewport for an embedded app. Window dimensions are
  // appropriate for full-page apps. A rem probe also catches font changes
  // which do not resize the viewport or emit a window resize event.
  function bindBrowserEnvironment(viewport = null, {start = false, locale = '', manageDocument = false} = {}) {
    const darkQuery = window.matchMedia('(prefers-color-scheme: dark)');
    const motionQuery = window.matchMedia('(prefers-reduced-motion: reduce)');
    const html = document.documentElement;
    // Standalone apps supply missing HTML attributes for screen readers
    // and native controls. Embedded views never edit the parent document.
    let ownLang = null, ownDir = null, directionFor = null;
    function language() {
      if (ownLang && html.lang !== ownLang) ownLang = null;
      if (ownDir && html.dir !== ownDir) ownDir = directionFor = null;
      const element = viewport?.closest('[lang]') || html;
      const tag = locale || (ownLang ? '' : element.lang) || navigator.language || '';
      if (manageDocument && !viewport) {
        if (tag && html.lang !== tag && html.getAttribute('lang') === ownLang) {
          html.lang = ownLang = tag;
        }
        if (tag && html.getAttribute('dir') === ownDir && directionFor !== tag) {
          directionFor = tag;
          try {
            const info = new Intl.Locale(tag);
            const dir = (info.getTextInfo?.() ?? info.textInfo)?.direction;
            if (dir && html.dir !== dir) html.dir = ownDir = dir;
          } catch { /* Unknown tags still reach the app's catalog fallback. */ }
        }
        // This push already observes our writes. Do not enqueue another frame.
        attributes.takeRecords();
      }
      return tag;
    }
    let frame = null;
    let last = null;
    let stopped = false;
    function push() {
      if (stopped) return;
      const tag = language();
      const width = viewport ? viewport.clientWidth : window.innerWidth;
      const height = viewport ? viewport.clientHeight : window.innerHeight;
      const style = getComputedStyle(html);
      const fontSize = Number.parseFloat(style.fontSize);
      // Read the same CSS insets used by the full-window screen. An
      // embedded root already owns its box and must not pay them twice.
      const safe = !viewport && probe ? getComputedStyle(probe) : null;
      const rtl = style.direction === 'rtl';
      const inset = side => Math.max(0, Number.parseFloat(safe?.[side]) || 0);
      const top = inset('paddingTop'), bottom = inset('paddingBottom');
      const left = inset('paddingLeft'), right = inset('paddingRight');
      const env = {
        os: 'web',
        host: 'browser-dom',
        viewport_width: width,
        viewport_height: height,
        safe_area_top: top, safe_area_bottom: bottom,
        safe_area_leading: rtl ? right : left, safe_area_trailing: rtl ? left : right,
        horizontal_size_class: width - left - right < 600 ? 'compact' : 'regular',
        vertical_size_class: height - top - bottom < 480 ? 'compact' : 'regular',
        font_scale: fontSize > 0 ? fontSize / 16 : 1,
        scale: window.devicePixelRatio || 1,
        color_scheme: darkQuery.matches ? 'dark' : 'light',
        reduce_motion: motionQuery.matches,
        lifecycle: document.visibilityState === 'hidden' ? 'background' : 'active',
        locale: tag,
      };
      if (last && Object.keys(env).every(key => env[key] === last[key])) return;
      const first = last == null;
      last = env;
      if (first && start) bootstrap(env);
      else setEnv(env);
    }
    function resize() {
      if (stopped || frame !== null) return;
      frame = requestAnimationFrame(() => {
        frame = null;
        push();
      });
    }
    let probe, observer;
    if (document.body) {
      probe = document.createElement('span');
      probe.setAttribute('aria-hidden', 'true');
      probe.style.cssText = 'position:fixed;inset:0 auto auto 0;visibility:hidden;pointer-events:none;box-sizing:content-box;width:1rem;height:1rem;overflow:hidden';
      if (!viewport) {
        probe.style.padding = ['top','right','bottom','left'].map(side =>
          'var(--du-safe-' + side + ',env(safe-area-inset-' + side + ',0px))').join(' ');
      }
      document.body.appendChild(probe);
      if (typeof ResizeObserver !== 'undefined') {
        observer = new ResizeObserver(resize);
        observer.observe(probe, {box:'border-box'});
        if (viewport) observer.observe(viewport);
      }
    }
    const attributes = new MutationObserver(resize);
    const watch = {attributes:true, attributeFilter:['lang', 'dir']};
    attributes.observe(html, watch);
    for (let parent = viewport; parent && parent !== html; parent = parent.parentElement) {
      attributes.observe(parent, watch);
    }
    window.addEventListener('resize', resize);
    window.addEventListener('languagechange', push);
    window.addEventListener('pageshow', push);
    darkQuery.addEventListener('change', push);
    motionQuery.addEventListener('change', push);
    document.addEventListener('visibilitychange', push);
    function stop() {
      stopped = true;
      if (frame !== null) cancelAnimationFrame(frame);
      observer?.disconnect();
      attributes.disconnect();
      if (ownLang && html.lang === ownLang) html.removeAttribute('lang');
      if (ownDir && html.dir === ownDir) html.removeAttribute('dir');
      probe?.remove();
      window.removeEventListener('resize', resize);
      window.removeEventListener('languagechange', push);
      window.removeEventListener('pageshow', push);
      darkQuery.removeEventListener('change', push);
      motionQuery.removeEventListener('change', push);
      document.removeEventListener('visibilitychange', push);
    }
    try { push(); }
    catch (error) { stop(); throw error; }
    return stop;
  }

  return {
    start,
    startBrowser: (viewport, options) => bindBrowserEnvironment(viewport, {...options, start:true}),
    dispatch,
    dispatchCoalesced,
    flushCoalesced,
    dispatchBatch,
    readRows,
    setEnv,
    debug,
    subscribe,
    subscribeSlice,
    bindBrowserEnvironment,
    getViewModel: () => viewModel,
    getSlices: () => slices,
    getRev: () => rev,
  };
}
