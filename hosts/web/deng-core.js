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

export function createDengCore(bundle, options = {}) {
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
        while (opQueue.length > 0) {
          const next = opQueue.shift();
          next();
        }
      } finally {
        isDraining = false;
      }
      return result;
    }
    let queuedResult = null;
    opQueue.push(() => {
      queuedResult = fn();
    });
    return queuedResult;
  }

  const subs = createSubscriptions((subId, payload) => {
    runSerialized(() => {
      const step = JSON.parse(
        bundle.deng_resolve(subId, JSON.stringify(payload ?? null))
      );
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
            const step = JSON.parse(
              bundle.deng_resolve(eff.id, JSON.stringify(result ?? null))
            );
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
        listener(value, { rev, key });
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

  function start() {
    if (typeof bundle.deng_setup === 'function') {
      bundle.deng_setup();
    }
    const step = JSON.parse(bundle.deng_snapshot());
    applyStep(step);
    return viewModel;
  }

  function dispatch(event) {
    return runSerialized(() => {
      const step = JSON.parse(bundle.deng_dispatch(JSON.stringify(event)));
      applyStep(step);
      return step;
    });
  }

  function dispatchBatch(events) {
    return runSerialized(() => {
      const step = JSON.parse(bundle.deng_dispatch(JSON.stringify(events)));
      applyStep(step);
      return step;
    });
  }

  function setEnv(env) {
    return runSerialized(() => {
      const step = JSON.parse(bundle.deng_set_env(JSON.stringify(env)));
      applyStep(step);
      return step;
    });
  }

  function debug(command) {
    const raw = typeof command === 'string' ? command : JSON.stringify(command);
    const response = JSON.parse(bundle.deng_debug(raw));
    if (response?.step) {
      applyStep(response.step);
    }
    return response;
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
      listener(slices[key], { rev, key });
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

  function bindBrowserEnvironment() {
    const darkQuery = window.matchMedia('(prefers-color-scheme: dark)');
    const motionQuery = window.matchMedia('(prefers-reduced-motion: reduce)');
    const push = () =>
      setEnv({
        os: 'web',
        host: 'browser-dom',
        viewport_width: window.innerWidth,
        viewport_height: window.innerHeight,
        scale: window.devicePixelRatio || 1,
        color_scheme: darkQuery.matches ? 'dark' : 'light',
        reduce_motion: motionQuery.matches,
        lifecycle: document.visibilityState === 'hidden' ? 'background' : 'active',
        locale: navigator.language || '',
      });
    window.addEventListener('resize', push);
    darkQuery.addEventListener('change', push);
    motionQuery.addEventListener('change', push);
    document.addEventListener('visibilitychange', push);
    push();
    return () => {
      window.removeEventListener('resize', push);
      darkQuery.removeEventListener('change', push);
      motionQuery.removeEventListener('change', push);
      document.removeEventListener('visibilitychange', push);
    };
  }

  return {
    start,
    dispatch,
    dispatchBatch,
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
