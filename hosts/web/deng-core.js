// Generic event-driven MoonBit Core runtime for the Web.
// Zero requestAnimationFrame polling: state updates happen synchronously on
// dispatch/resolve/setEnv, and effects resolve asynchronously via callbacks.

function defaultEffects() {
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
    'timer.after': (payload) =>
      new Promise((resolve) => {
        const ms = Math.max(0, Number(payload?.ms ?? 0));
        setTimeout(() => resolve({ ok: true }), ms);
      }),
    'clipboard.write': async (payload) => {
      try {
        await navigator.clipboard.writeText(String(payload?.text ?? ''));
        return { ok: true };
      } catch (err) {
        return { ok: false, error: String(err?.message ?? err) };
      }
    },
    'http.request': async (payload) => {
      try {
        const res = await fetch(String(payload?.url ?? ''), {
          method: String(payload?.method ?? 'GET'),
          headers: payload?.headers ?? {},
          body: payload?.body,
        });
        const body = await res.text();
        return { ok: res.ok, status: res.status, body };
      } catch (err) {
        return { ok: false, error: String(err?.message ?? err) };
      }
    },
  };
}

export function createDengCore(bundle, options = {}) {
  const handlers = { ...defaultEffects(), ...(options.effects ?? {}) };
  const listeners = new Set();
  let viewModel = null;
  let rev = 0;
  let pendingEffects = 0;

  function runEffect(eff) {
    const handler = handlers[eff.kind];
    Promise.resolve()
      .then(() =>
        handler
          ? handler(eff.payload)
          : { ok: false, error: `unhandled effect kind: ${eff.kind}` }
      )
      .then((result) => {
        if (eff.expects_result) {
          const step = JSON.parse(
            bundle.deng_resolve(eff.id, JSON.stringify(result ?? null))
          );
          applyStep(step);
        }
      });
  }

  function applyStep(step) {
    if (!step || typeof step.rev !== 'number') return;
    rev = step.rev;
    pendingEffects = step.pending_effects ?? 0;
    if (step.changed || viewModel === null) {
      viewModel = step.view_model;
      for (const listener of listeners) {
        listener(viewModel, { rev, pendingEffects });
      }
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
    const step = JSON.parse(bundle.deng_dispatch(JSON.stringify(event)));
    applyStep(step);
    return step;
  }

  function setEnv(env) {
    const step = JSON.parse(bundle.deng_set_env(JSON.stringify(env)));
    applyStep(step);
    return step;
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
      listener(viewModel, { rev, pendingEffects });
    }
    return () => listeners.delete(listener);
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
    setEnv,
    debug,
    subscribe,
    bindBrowserEnvironment,
    getViewModel: () => viewModel,
    getRev: () => rev,
  };
}
