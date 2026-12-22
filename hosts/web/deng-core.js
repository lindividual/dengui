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

export function isValuesPatch(value) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return false;
  const keys = Object.keys(value);
  return keys.length === 1 && keys[0] === '$values' &&
    value.$values != null && typeof value.$values === 'object' && !Array.isArray(value.$values);
}

export function decodeCompactUiText(raw) {
  if (raw == null) return null;
  if (typeof raw === 'string') return { kind: 'literal', text: raw };
  return raw;
}

function patchUiItems(items, values) {
  if (!Array.isArray(items)) return items;
  let mutated = false;
  const nextItems = items.map((item) => {
    if (!item || typeof item !== 'object') return item;
    const id = item.id;
    if (!id) return item;
    let next = null;
    if (item.kind === 'row') {
      if (Object.hasOwn(values, id)) {
        next ??= { ...item };
        next.title = decodeCompactUiText(values[id]);
      }
      if (Object.hasOwn(values, id + '.$subtitle')) {
        next ??= { ...item };
        next.subtitle = decodeCompactUiText(values[id + '.$subtitle']);
      }
      if (Object.hasOwn(values, id + '.$value')) {
        next ??= { ...item };
        next.value = decodeCompactUiText(values[id + '.$value']);
      }
    } else if (item.kind === 'slider') {
      if (Object.hasOwn(values, id)) {
        next ??= { ...item };
        next.value = values[id];
      }
      if (Object.hasOwn(values, id + '.$label')) {
        next ??= { ...item };
        next.label = decodeCompactUiText(values[id + '.$label']);
      }
    } else if (item.kind === 'text_field' || item.kind === 'text_area') {
      if (Object.hasOwn(values, id)) {
        next ??= { ...item };
        next.value = values[id];
      }
      if (Object.hasOwn(values, id + '.$error')) {
        next ??= { ...item };
        next.error = values[id + '.$error'] == null ? null : decodeCompactUiText(values[id + '.$error']);
      }
    } else if (item.kind === 'date_picker') {
      if (Object.hasOwn(values, id)) {
        next ??= { ...item };
        next.value = values[id];
      }
    } else if (item.kind === 'search_picker') {
      if (Object.hasOwn(values, id)) {
        next ??= { ...item };
        next.selected = values[id] == null ? null : String(values[id]);
      }
    } else if (item.kind === 'toggle') {
      if (Object.hasOwn(values, id)) {
        next ??= { ...item };
        next.checked = Boolean(values[id]);
      }
    } else if (item.kind === 'progress') {
      if (Object.hasOwn(values, id) && values[id] && typeof values[id] === 'object') {
        next ??= { ...item };
        next.completed = values[id].completed ?? null;
        next.label = decodeCompactUiText(values[id].label);
      }
    }
    if (next) {
      mutated = true;
      return next;
    }
    return item;
  });
  return mutated ? nextItems : items;
}

export function isValidDateValue(raw, mode) {
  if (typeof raw !== 'string') return false;
  function validDatePart(part) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(part)) return false;
    const y = Number(part.slice(0, 4));
    const m = Number(part.slice(5, 7));
    const d = Number(part.slice(8, 10));
    if (y < 1 || y > 9999 || m < 1 || m > 12) return false;
    let maxDay = 31;
    if (m === 2) {
      maxDay = (y % 4 === 0 && (y % 100 !== 0 || y % 400 === 0)) ? 29 : 28;
    } else if (m === 4 || m === 6 || m === 9 || m === 11) {
      maxDay = 30;
    }
    return d >= 1 && d <= maxDay;
  }
  function validTimePart(part) {
    if (!/^\d{2}:\d{2}$/.test(part)) return false;
    const h = Number(part.slice(0, 2));
    const min = Number(part.slice(3, 5));
    return h >= 0 && h <= 23 && min >= 0 && min <= 59;
  }
  if (mode === 'date') return validDatePart(raw);
  if (mode === 'time') return validTimePart(raw);
  if (mode === 'date_time') {
    const parts = raw.split('T');
    return parts.length === 2 && validDatePart(parts[0]) && validTimePart(parts[1]);
  }
  return false;
}

export function applyValuesPatchToScreen(prev, values) {
  if (!prev || typeof prev !== 'object' || !values || typeof values !== 'object') return prev;
  const next = { ...prev };
  if (Object.hasOwn(values, '$title')) {
    next.title = decodeCompactUiText(values.$title);
  }
  if (Array.isArray(prev.sections)) {
    next.sections = prev.sections.map((sec) => {
      const nextItems = patchUiItems(sec.items, values);
      return nextItems === sec.items ? sec : { ...sec, items: nextItems };
    });
  }
  if (Array.isArray(prev.sheets)) {
    next.sheets = prev.sheets.map((sheet) => {
      if (!Array.isArray(sheet.sections)) return sheet;
      let changed = false;
      const nextSections = sheet.sections.map((sec) => {
        const nextItems = patchUiItems(sec.items, values);
        if (nextItems !== sec.items) changed = true;
        return nextItems === sec.items ? sec : { ...sec, items: nextItems };
      });
      return changed ? { ...sheet, sections: nextSections } : sheet;
    });
  }
  return next;
}

export function createDengCore(bundle, options = {}) {
  const directRows = bundle.deng_web_host?.().readRows;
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
      const raw = env === undefined ? bundle.deng_snapshot() : bundle.deng_set_env(JSON.stringify(env));
      applyStep(JSON.parse(raw));
      return viewModel;
    });
  }

  function start() { return bootstrap(); }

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

  // A row generation changes only when the selected list input changes.
  // Unrelated revisions (e.g. a clock tick) keep an outstanding range valid.
  function readRows(key, offset = 0, limit = 20, generation = slices[key]?.generation) {
    if (typeof bundle.deng_rows !== 'function') throw new Error('Bundle has no row binding');
    if (!Object.hasOwn(slices, key) || typeof key !== 'string' ||
        !Number.isInteger(generation) || generation < 1 || generation > 2147483647 ||
        slices[key]?.generation !== generation) throw new Error('Missing or stale row source');
    if (!Number.isInteger(offset) || offset < 0 || offset > 2147483647 ||
        !Number.isInteger(limit) || limit < 1 || limit > 100) throw new RangeError('Invalid row range');
    const reply = directRows ? directRows(key,offset,limit,generation)
      : JSON.parse(bundle.deng_rows(key,offset,limit,generation));
    if (!reply.ok || reply.generation !== generation || reply.offset !== offset ||
        reply.total !== slices[key].count || !Array.isArray(reply.items) ||
        reply.items.length !== Math.min(limit,Math.max(0,reply.total - offset))) {
      throw new Error(reply.error ?? 'Invalid row response');
    }
    return reply;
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
