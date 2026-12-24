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
    } else if (op.kind === 'http.stream') {
      const url = String(op.payload?.url ?? '');
      if (!url) {
        emit(op.id, capabilityError('invalid_input', 'invalid http.stream url', false));
        return;
      }
      if (typeof fetch !== 'function') {
        emit(op.id, capabilityError('unsupported', 'fetch unavailable for http.stream', false));
        return;
      }
      const controller = new AbortController();
      const method = String(op.payload?.method ?? 'GET').toUpperCase();
      const headers = { Accept: 'text/event-stream', ...(op.payload?.headers ?? {}) };
      const init = { method, headers, signal: controller.signal };
      if (op.payload?.body != null && method !== 'GET' && method !== 'HEAD') {
        init.body = String(op.payload.body);
      }
      let cancelled = false;
      entries.set(op.key, {
        id: op.id,
        cancel: () => {
          cancelled = true;
          controller.abort();
        },
      });
      (async () => {
        try {
          const resp = await fetch(url, init);
          if (!resp.ok) {
            const retryable = resp.status >= 500 || resp.status === 429;
            emit(op.id, capabilityError('io_error', `http.stream status ${resp.status}`, retryable));
            return;
          }
          if (!resp.body || typeof resp.body.getReader !== 'function') {
            emit(op.id, capabilityOk({ done: true }));
            return;
          }
          const reader = resp.body.getReader();
          const decoder = new TextDecoder();
          let buf = '';
          let currentEvent = 'message';
          let currentId = undefined;
          let dataLines = [];
          const flushEvent = () => {
            if (dataLines.length === 0) return;
            const value = { event: currentEvent, data: dataLines.join('\n') };
            if (currentId !== undefined) value.id = currentId;
            emit(op.id, capabilityOk(value));
            currentEvent = 'message';
            currentId = undefined;
            dataLines = [];
          };
          const processLine = (rawLine) => {
            const line = rawLine.endsWith('\r') ? rawLine.slice(0, -1) : rawLine;
            if (line === '') flushEvent();
            else if (line.startsWith(':')) return;
            else if (line.startsWith('event:')) currentEvent = line.slice(6).trim();
            else if (line.startsWith('data:')) {
              const rest = line.slice(5);
              dataLines.push(rest.startsWith(' ') ? rest.slice(1) : rest);
            } else if (line.startsWith('id:')) {
              currentId = line.slice(3).trim();
            }
          };
          while (!cancelled) {
            const { value, done } = await reader.read();
            if (done) break;
            buf += decoder.decode(value, { stream: true });
            let idx;
            while ((idx = buf.indexOf('\n')) !== -1) {
              processLine(buf.slice(0, idx));
              buf = buf.slice(idx + 1);
            }
          }
          if (!cancelled) {
            if (buf.length > 0) processLine(buf);
            flushEvent();
            emit(op.id, capabilityOk({ done: true }));
          }
        } catch (err) {
          if (cancelled || err?.name === 'AbortError') return;
          const isTimeout = err?.name === 'TimeoutError';
          emit(op.id, capabilityError(isTimeout ? 'timeout' : 'io_error', String(err?.message ?? err), true));
        }
      })();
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
    stopAll() {
      for (const key of Array.from(entries.keys())) {
        stop(key);
      }
    },
  };
}

export function capabilityOk(value) {
  return { ok: true, value };
}

export function capabilityError(code, message, retryable = false) {
  return {
    ok: false,
    error: {
      code,
      message,
      retryable: Boolean(retryable),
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
    'secure_storage.get': async () => capabilityError('unsupported', 'secure_storage requires a native host or custom web handler', false),
    'secure_storage.set': async () => capabilityError('unsupported', 'secure_storage requires a native host or custom web handler', false),
    'secure_storage.remove': async () => capabilityError('unsupported', 'secure_storage requires a native host or custom web handler', false),
    'permission.check': async (payload) => {
      const name = String(payload?.permission ?? '');
      if (!name) return capabilityError('invalid_input', 'missing permission', false);
      if (typeof navigator === 'undefined' || !navigator.permissions || typeof navigator.permissions.query !== 'function') {
        return capabilityError('unsupported', `permission.check unsupported for ${name}`, false);
      }
      try {
        const res = await navigator.permissions.query({ name });
        const status = res?.state === 'granted' ? 'granted' : res?.state === 'denied' ? 'denied' : 'undetermined';
        return capabilityOk({ status });
      } catch {
        return capabilityError('unsupported', `permission.check unsupported for ${name}`, false);
      }
    },
    'permission.request': async (payload) => {
      const name = String(payload?.permission ?? '');
      if (!name) return capabilityError('invalid_input', 'missing permission', false);
      return capabilityError('unsupported', `permission.request requires a custom handler or native host for ${name}`, false);
    },
    'biometrics.authenticate': async () => capabilityError('unsupported', 'biometrics.authenticate requires a native host or custom WebAuthn handler', false),
    'share.sheet': async (payload) => {
      if (typeof navigator === 'undefined' || typeof navigator.share !== 'function') {
        return capabilityError('unsupported', 'Web Share API unavailable', false);
      }
      try {
        const data = {};
        if (payload?.title != null) data.title = String(payload.title);
        if (payload?.text != null) data.text = String(payload.text);
        if (payload?.url != null) data.url = String(payload.url);
        await navigator.share(data);
        return capabilityOk({ shared: true });
      } catch (err) {
        if (err?.name === 'AbortError') {
          return capabilityError('cancelled', 'share cancelled by user', false);
        }
        return capabilityError('io_error', String(err?.message ?? err), false);
      }
    },
    'file_picker.pick': async () => capabilityError('unsupported', 'file_picker.pick requires a custom web file input handler or native host', false),
    'notifications.schedule': async () => capabilityError('unsupported', 'notifications.schedule requires a native host or service worker handler', false),
    'notifications.cancel': async () => capabilityError('unsupported', 'notifications.cancel requires a native host or service worker handler', false),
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
        let initialObservation = true;
        observer = new ResizeObserver(() => {
          // The initial observation fires asynchronously right after observe();
          // reconcile synchronously so it never leaves a stale rAF pending.
          if (initialObservation) {
            initialObservation = false;
            push();
            return;
          }
          resize();
        });
        observer.observe(probe, {box:'border-box'});
        if (viewport) observer.observe(viewport);
      }
    }
    const attributes = new MutationObserver(resize);
    const watch = {attributes:true, attributeFilter:['lang', 'dir']};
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
    try {
      push();
      // Attach observers after the initial push so manageDocument's initial
      // lang/dir updates do not queue a spurious resize animation frame.
      attributes.observe(html, watch);
      for (let parent = viewport; parent && parent !== html; parent = parent.parentElement) {
        attributes.observe(parent, watch);
      }
    }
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

// ---------------------------------------------------------------------------
// P4: Off-main-thread Web Worker adapter + frame-coalesced main-thread commit
// ---------------------------------------------------------------------------

/**
 * Worker-side entry point: binds a MoonBit `bundle` to a Web Worker (or any
 * `MessagePort`-compatible scope with `postMessage` and `addEventListener`).
 * Runs `deng_*_bin` + `decodeBinaryStep` off the UI thread and posts decoded
 * step frames back to the main thread.
 */
export function attachDengCoreWorker(bundle, selfScope = globalThis, options = {}) {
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

  let started = false;

  const onMessage = (event) => {
    const msg = event?.data ?? event;
    if (!msg || typeof msg !== 'object' || msg.$deng_worker !== 1) return;
    const reqId = msg.reqId ?? 0;
    try {
      let step = null;
      if (msg.type === 'start') {
        if (!started) {
          started = true;
          bundle.deng_setup?.();
        }
        step = callSnapshot();
      } else if (msg.type === 'dispatch') {
        step = callDispatch(msg.json);
      } else if (msg.type === 'setEnv') {
        step = callSetEnv(msg.json);
      } else if (msg.type === 'resolve') {
        step = callResolve(msg.effectId, msg.json);
      } else if (msg.type === 'debug') {
        const raw = bundle.deng_debug?.(msg.line) ?? '{}';
        selfScope.postMessage({ $deng_worker: 1, type: 'debug', reqId, raw });
        return;
      } else {
        return;
      }
      selfScope.postMessage({ $deng_worker: 1, type: 'step', reqId, step });
    } catch (err) {
      selfScope.postMessage({
        $deng_worker: 1,
        type: 'error',
        reqId,
        error: String(err?.message ?? err ?? 'worker error'),
      });
    }
  };

  if (typeof selfScope.addEventListener === 'function') {
    selfScope.addEventListener('message', onMessage);
  } else {
    selfScope.onmessage = onMessage;
  }

  return {
    detach() {
      if (typeof selfScope.removeEventListener === 'function') {
        selfScope.removeEventListener('message', onMessage);
      } else if (selfScope.onmessage === onMessage) {
        selfScope.onmessage = null;
      }
    },
  };
}

/**
 * Main-thread proxy for a MoonBit Core running in a Web Worker (via
 * `attachDengCoreWorker`). Coalesces rapid `dispatchCoalesced` inputs and
 * coalesces incoming step notifications onto animation frames so UI updates
 * stay bounded to at most one render commit per frame.
 */
export function createWorkerDengCore(worker, options = {}) {
  let viewModel = null;
  let rev = 0;
  let pendingEffects = 0;
  let activeSubscriptions = 0;
  let slices = {};
  const listeners = new Set();
  const sliceListeners = new Map();
  const inFlightEffects = new Map();
  let nextReqId = 1;
  let inFlightRequests = 0;
  const idleWaiters = [];
  let destroyed = false;

  const scheduleFrame = options.scheduleFrame;
  const coalesceCommits = options.coalesceCommits !== false;
  let dirtyChangedSlices = new Set();
  let hasPendingCommit = false;

  const notifyIdleIfReady = () => {
    if (inFlightRequests === 0 && !hasPendingCommit && coalescer.pendingCount === 0 && idleWaiters.length > 0) {
      const waiters = idleWaiters.splice(0, idleWaiters.length);
      for (const resolve of waiters) resolve();
    }
  };

  const flushCommitListeners = () => {
    hasPendingCommit = false;
    const changed = Array.from(dirtyChangedSlices);
    dirtyChangedSlices.clear();
    const meta = { rev, pendingEffects, activeSubscriptions, changedSlices: changed, slices };
    for (const listener of listeners) {
      listener(viewModel, meta);
    }
    for (const key of changed) {
      const set = sliceListeners.get(key);
      if (!set) continue;
      const value = Object.prototype.hasOwnProperty.call(slices, key) ? slices[key] : null;
      for (const listener of set) {
        listener(value, { rev, key, slices });
      }
    }
    notifyIdleIfReady();
  };

  const commitCoalescer = createFrameCoalescer(
    () => {
      if (!destroyed && hasPendingCommit) {
        flushCommitListeners();
      }
    },
    scheduleFrame
  );

  function postWorker(payload) {
    if (destroyed) return;
    const reqId = nextReqId;
    nextReqId += 1;
    inFlightRequests += 1;
    worker.postMessage({ $deng_worker: 1, reqId, ...payload });
  }

  const subs = createSubscriptions((subId, payload) => {
    postWorker({ type: 'resolve', effectId: subId, json: JSON.stringify(payload ?? null) });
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
        if (controller.signal.aborted || destroyed) return;
        if (eff.expects_result) {
          postWorker({ type: 'resolve', effectId: eff.id, json: JSON.stringify(result ?? null) });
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
    if (step.slices && typeof step.slices === 'object') {
      const entries = Object.entries(step.slices);
      if (entries.length > 0) {
        const nextSlices = { ...slices };
        for (const [key, value] of entries) {
          if (value === null) {
            delete nextSlices[key];
          } else if (isValuesPatch(value) && nextSlices[key] && typeof nextSlices[key] === 'object') {
            nextSlices[key] = applyValuesPatchToScreen(nextSlices[key], value.$values);
          } else {
            nextSlices[key] = value;
          }
          dirtyChangedSlices.add(key);
        }
        slices = nextSlices;
      }
    }
    if (step.changed || viewModel === null) {
      viewModel = step.view_model ?? viewModel;
    }
    if (Array.isArray(step.sub_ops) && step.sub_ops.length > 0) {
      subs.apply(step.sub_ops);
    }
    if (Array.isArray(step.effects)) {
      for (const eff of step.effects) {
        runEffect(eff);
      }
    }
    hasPendingCommit = true;
    if (coalesceCommits) {
      commitCoalescer.enqueue(rev, 'commit');
    } else {
      flushCommitListeners();
    }
  }

  const onMessage = (event) => {
    const msg = event?.data ?? event;
    if (!msg || typeof msg !== 'object' || msg.$deng_worker !== 1) return;
    inFlightRequests = Math.max(0, inFlightRequests - 1);
    if (msg.type === 'step') {
      applyStep(msg.step);
    } else if (msg.type === 'error' && typeof options.onError === 'function') {
      options.onError(new Error(msg.error || 'worker error'));
    }
    notifyIdleIfReady();
  };

  if (typeof worker.addEventListener === 'function') {
    worker.addEventListener('message', onMessage);
  } else {
    worker.onmessage = onMessage;
  }

  let isFlushingCoalesced = false;
  const coalescer = createFrameCoalescer((batch) => {
    isFlushingCoalesced = true;
    try {
      if (batch.length === 1) {
        postWorker({ type: 'dispatch', json: JSON.stringify(batch[0]) });
      } else {
        postWorker({ type: 'dispatch', json: JSON.stringify(batch) });
      }
    } finally {
      isFlushingCoalesced = false;
    }
  }, scheduleFrame);

  function start() {
    postWorker({ type: 'start' });
  }

  function dispatch(event) {
    if (!isFlushingCoalesced) coalescer.flush();
    postWorker({ type: 'dispatch', json: JSON.stringify(event) });
  }

  function dispatchCoalesced(event, key = null) {
    if (event && typeof event === 'object' && '$dengui_row' in event) {
      coalescer.flush();
      dispatch(event);
      return;
    }
    coalescer.enqueue(event, key);
  }

  function flushCoalesced() {
    coalescer.flush();
  }

  function dispatchBatch(events) {
    if (!Array.isArray(events) || events.length === 0) return;
    if (!isFlushingCoalesced) coalescer.flush();
    postWorker({ type: 'dispatch', json: JSON.stringify(events) });
  }

  function setEnv(env) {
    if (!isFlushingCoalesced) coalescer.flush();
    postWorker({ type: 'setEnv', json: JSON.stringify(env) });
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

  function awaitIdle() {
    if (inFlightRequests === 0 && !hasPendingCommit && coalescer.pendingCount === 0) {
      return Promise.resolve();
    }
    return new Promise((resolve) => {
      idleWaiters.push(resolve);
    });
  }

  function destroy() {
    if (destroyed) return;
    destroyed = true;
    coalescer.cancel();
    commitCoalescer.cancel();
    for (const controller of inFlightEffects.values()) {
      controller.abort();
    }
    inFlightEffects.clear();
    subs.stopAll();
    if (typeof worker.removeEventListener === 'function') {
      worker.removeEventListener('message', onMessage);
    } else if (worker.onmessage === onMessage) {
      worker.onmessage = null;
    }
    if (options.terminateOnDestroy !== false && typeof worker.terminate === 'function') {
      worker.terminate();
    }
    const waiters = idleWaiters.splice(0, idleWaiters.length);
    for (const resolve of waiters) resolve();
  }

  return {
    start,
    dispatch,
    dispatchCoalesced,
    flushCoalesced,
    dispatchBatch,
    setEnv,
    subscribe,
    subscribeSlice,
    awaitIdle,
    destroy,
    isWorkerBacked: true,
    getViewModel: () => viewModel,
    getSlices: () => slices,
    getRev: () => rev,
  };
}
