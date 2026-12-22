// Semantic DOM host. All action lookup, revision checks and modal transitions
// are shared with the headless MoonBit UiSession in dengui/ui.
import { clearScreen, createSession, presentScreen, uiCommand, uiRowCommand, uiRowsCommand } from './semantic.js';
import { reconcile, bindMeasuredRows } from './deng-keyed.js';
import * as measured from './measured.js';
import {
  connectNavigation,
  createRouteScrollMemory,
  isValidRoute,
  normalizeMotionTheme,
  routeMovement,
  routeTransitionSpec,
} from './deng-navigation.mjs';
import { symbol, checkmark } from './deng-icons.js';
import { renderGraphic } from './deng-graphic.js';
import { bindRefresh, paint, renderComposition } from './deng-composition.js';
import { applyValuesPatchToScreen, decodeCompactUiText, isValidDateValue, isValuesPatch } from './deng-core.js';

export const SLIDER_THROTTLE_MS = 32;

export function createSliderThrottle(intervalMs, onSend, now = () => performance.now()) {
  let latest;
  let sent;
  let hasSent = false;
  let lastSentAt = 0;
  let timer = null;
  function clearTimer() {
    if (timer != null) {
      clearTimeout(timer);
      timer = null;
    }
  }
  function deliver(value) {
    sent = value;
    latest = value;
    hasSent = true;
    lastSentAt = now();
    onSend(value);
  }
  return {
    onInput(value) {
      latest = value;
      const t = now();
      const elapsed = t - lastSentAt;
      if (!hasSent || elapsed >= intervalMs) {
        clearTimer();
        if (!hasSent || value !== sent) deliver(value);
      } else if (timer == null) {
        timer = setTimeout(() => {
          timer = null;
          if (!hasSent || latest !== sent) deliver(latest);
        }, Math.max(0, intervalMs - elapsed));
      }
    },
    flush(value) {
      clearTimer();
      const next = arguments.length > 0 ? value : latest;
      if (next === undefined) return;
      latest = next;
      if (!hasSent || next !== sent) deliver(next);
    },
    syncExternal(value) {
      clearTimer();
      latest = value;
      sent = value;
      hasSent = false;
    },
    dispose: clearTimer,
  };
}

const fallback = { 'app.cancel': 'Cancel', 'app.done': 'Done', 'app.retry': 'Retry', 'app.search': 'Search' };
const defaultText = (key) => fallback[key] ?? key;

function node(tag, cls, text) {
  const el = document.createElement(tag);
  if (cls) el.className = cls;
  if (text != null) el.textContent = text;
  return el;
}

function button(label, click, cls = 'du-button') {
  const el = node('button', cls, label);
  el.type = 'button';
  el.addEventListener('click', () => { if (el.isConnected) click(); });
  return el;
}

export function mountSemantic(root, core, key, { resolveText = defaultText, resolveAsset, embeddedDialogs = false, sheetPlacement, avatar, renderRow, renderCustomSlot, destinationHref, historyHost, onRouteRestore, onError = console.error } = {}) {
  const session = createSession();
  const text = (label) => label?.kind === 'key' ? resolveText(label.key, label.args ?? {}) : label?.text ?? '';
  const main = node('div', 'du-screen');
  // Modal top-layer nodes ignore their containing block. Center them over
  // the visible part of an embedded application while retaining native
  // keyboard focus, Escape handling, and the browser-provided backdrop.
  function positionDialogs() {
    const box = root.getBoundingClientRect();
    const width = document.documentElement.clientWidth;
    const height = document.documentElement.clientHeight;
    const left = Math.max(0, box.left), right = Math.max(0, width - box.right);
    const top = Math.max(0, box.top), bottom = Math.max(0, height - box.bottom);
    for (const el of main.querySelectorAll('dialog:modal')) {
      const w = width - left - right, h = height - top - bottom;
      el.style.inset = w > 0 && h > 0 ? [top, right, bottom, left].map(v => v + 'px').join(' ') : '';
      const edge = el.dataset.placement === 'bottom' || el.dataset.placement === 'fullscreen';
      const margin = edge ? 0 : 16;
      el.style.maxWidth = w > 0 ? Math.max(1, w - margin) + 'px' : '';
      el.style.maxHeight = h > 0 ? Math.max(1, h - margin) + 'px' : '';
    }
  }
  let boundsObserver;
  function showModal(el) {
    el.showModal();
    if (embeddedDialogs) positionDialogs();
  }
  if (embeddedDialogs) {
    boundsObserver = new ResizeObserver(positionDialogs);
    boundsObserver.observe(root);
    window.addEventListener('resize', positionDialogs);
    window.addEventListener('scroll', positionDialogs, true);
  }
  let navigation = null;
  let destinations = new Map();
  const pagePane = node('div', 'du-page');
  const pageHeader = node('div', 'du-page-header');
  const title = node('h1', 'du-title');
  const refreshBtn = button('Refresh', () => {
    if (interactive(refreshBtn) && !refreshBtn.disabled) press('activate', { id: '$refresh' });
  }, 'du-refresh du-link');
  refreshBtn.dataset.duId = '$refresh';
  refreshBtn.hidden = true;
  refreshBtn.replaceChildren(symbol('refresh'));
  pageHeader.append(title, refreshBtn);
  const searchWrap = node('div', 'du-search');
  searchWrap.hidden = true;
  const content = node('div', 'du-sections');
  const sheet = node('dialog', 'du-sheet');
  const confirm = node('dialog', 'du-confirm');
  const toastEl = node('div', 'du-toast');
  toastEl.setAttribute('role', 'status');
  toastEl.setAttribute('aria-live', 'polite');
  toastEl.hidden = true;
  pagePane.append(pageHeader, searchWrap, content);
  main.append(pagePane, sheet, confirm, toastEl);
  root.replaceChildren(main);
  let darkMedia = '(prefers-color-scheme: dark)';
  let activeScheme = '';
  function setColorScheme(scheme) {
    const media = scheme === 'dark' ? 'all' : scheme === 'light' ? 'not all' : '(prefers-color-scheme: dark)';
    if (media === darkMedia) return;
    darkMedia = media;
    activeScheme = scheme === 'light' || scheme === 'dark' ? scheme : '';
    main.style.colorScheme = activeScheme;
    for (const source of main.querySelectorAll('.du-node picture > source')) source.media = media;
  }
  let screen = null;
  let state = null;
  let disposed = false;
  let cache = new Map();
  let activeSheet = null;
  let sheetSections;
  let motionTheme = normalizeMotionTheme(null);
  let rawMotionTheme = null;
  let activeRoute = null;
  let activeAllowsExit = false;
  let exitLayer = null;
  let navBridge = null;
  const routeScroll = createRouteScrollMemory();
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  const columnMin = n => 'max(' + n + 'px, ' + n / 16 + 'rem)';
  const elementSlots = new WeakMap();
  const slotScopes = new Map();
  const customSlots = new Map();
  let seenCustomSlots = null;
  let activeToastId = null;
  let dismissedToastId = null;
  let toastTimer = null;
  let searchState = null;
  let lastFocusKey = null;

  function clearToastTimer() {
    if (toastTimer != null) {
      clearTimeout(toastTimer);
      toastTimer = null;
    }
  }

  function paintToast(toast) {
    if (!toast) {
      clearToastTimer();
      activeToastId = null;
      dismissedToastId = null;
      toastEl.hidden = true;
      toastEl.replaceChildren();
      delete toastEl.dataset.tone;
      return;
    }
    if (toast.id !== activeToastId) {
      clearToastTimer();
      activeToastId = toast.id;
      dismissedToastId = null;
      if (toast.duration_ms > 0) {
        toastTimer = setTimeout(() => {
          toastTimer = null;
          if (disposed || activeToastId !== toast.id || dismissedToastId === toast.id) return;
          dismissedToastId = toast.id;
          toastEl.hidden = true;
          if (toast.on_dismiss) press('activate', { id: '$toast_dismiss' });
        }, toast.duration_ms);
      }
    }
    if (dismissedToastId === toast.id) {
      toastEl.hidden = true;
      return;
    }
    toastEl.dataset.tone = toast.tone ?? 'default';
    const msg = node('span', 'du-toast-msg', text(toast.message));
    const parts = [msg];
    if (toast.action) {
      const actBtn = button(text(toast.action.label), () => {
        dismissedToastId = toast.id;
        clearToastTimer();
        toastEl.hidden = true;
        press('activate', { id: toast.action.id });
      }, 'du-toast-action');
      actBtn.disabled = !!toast.action.disabled;
      parts.push(actBtn);
    }
    const closeBtn = button('\u00d7', () => {
      dismissedToastId = toast.id;
      clearToastTimer();
      toastEl.hidden = true;
      if (toast.on_dismiss) press('activate', { id: '$toast_dismiss' });
    }, 'du-toast-close');
    closeBtn.setAttribute('aria-label', screen?.labels?.done || resolveText('app.done', {}) || 'Done');
    parts.push(closeBtn);
    toastEl.replaceChildren(...parts);
    toastEl.hidden = false;
  }

  function paintSearch(search) {
    if (!search) {
      searchWrap.hidden = true;
      searchWrap.replaceChildren();
      searchState = null;
      return;
    }
    if (!searchState || searchState.id !== search.id) {
      const icon = symbol('search');
      const input = bind(node('input', 'du-search-input'), search.id);
      input.type = 'search';
      const st = { id: search.id, input, clearBtn: null, composing: false, value: search.value };
      const commit = () => {
        if (!interactive(input) || input.disabled || st.composing) return;
        const single = input.value.replace(/\r|\n/g, '');
        if (single === st.value) return;
        st.value = single;
        press('edit', { id: st.id, value: single });
      };
      input.addEventListener('compositionstart', () => { st.composing = true; });
      input.addEventListener('compositionend', () => { st.composing = false; commit(); });
      input.addEventListener('input', (event) => { if (!event.isComposing) commit(); });
      input.addEventListener('keydown', (event) => {
        if (event.key === 'Enter' && !event.isComposing && screen?.search?.on_submit &&
            interactive(input) && !input.disabled) {
          event.preventDefault?.();
          press('activate', { id: '$search_submit' });
        }
      });
      const clearBtn = button('\u00d7', () => {
        if (!interactive(input) || input.disabled) return;
        st.composing = false;
        input.value = '';
        if (st.value !== '') {
          st.value = '';
          press('edit', { id: st.id, value: '' });
        }
        input.focus();
      }, 'du-search-clear');
      clearBtn.setAttribute('aria-label', screen?.labels?.done || resolveText('app.done', {}) || 'Done');
      st.clearBtn = clearBtn;
      searchWrap.replaceChildren(icon, input, clearBtn);
      searchState = st;
    }
    const { input, clearBtn } = searchState;
    const placeholder = text(search.placeholder ?? { kind: 'key', key: 'app.search', args: {} });
    input.placeholder = placeholder;
    input.setAttribute('aria-label', placeholder);
    input.disabled = !!search.disabled;
    if (search.disabled) searchState.composing = false;
    if (!searchState.composing) {
      searchState.value = search.value;
      if (input.value !== search.value) input.value = search.value;
    }
    clearBtn.hidden = !search.value || !!search.disabled;
    searchWrap.hidden = false;
  }

  function applyFocus(focus) {
    if (!focus || !focus.id) return;
    const focusKey = focus.id + '\0' + focus.seq;
    if (focusKey === lastFocusKey) return;
    lastFocusKey = focusKey;
    const target = [...main.querySelectorAll('[data-du-id]')].find((el) => el.dataset.duId === focus.id);
    if (target && !target.disabled && typeof target.focus === 'function') {
      target.focus();
    }
  }

  function mountCustomSlot(container, spec, fallbackText) {
    if (!renderCustomSlot) return false;
    const slotKey = spec.id + '\0' + spec.slice;
    seenCustomSlots?.add(slotKey);
    const existing = customSlots.get(slotKey);
    if (existing) {
      if (existing.el.parentElement !== container) container.replaceChildren(existing.el);
      return true;
    }
    const mounted = renderCustomSlot({
      id: spec.id,
      slice: spec.slice,
      ratio: spec.ratio,
      fallback: fallbackText,
      container,
      core,
    });
    if (!mounted) return false;
    const el = mounted.element ?? mounted;
    const destroy = typeof mounted.destroy === 'function' ? mounted.destroy : null;
    if (el.parentElement !== container) container.replaceChildren(el);
    customSlots.set(slotKey, { el, destroy });
    return true;
  }

  function pruneCustomSlots(activeSet) {
    for (const [slotKey, entry] of customSlots.entries()) {
      if (activeSet && activeSet.has(slotKey)) continue;
      try { entry.destroy?.(); } finally { customSlots.delete(slotKey); }
    }
  }

  function setElementSlotBindings(el, bindings) {
    elementSlots.set(el, bindings);
    return el;
  }

  function registerScopeSlot(scope, key, fn) {
    let map = slotScopes.get(scope);
    if (!map) {
      map = new Map();
      slotScopes.set(scope, map);
    }
    let list = map.get(key);
    if (!list) {
      list = [];
      map.set(key, list);
    }
    list.push(fn);
  }

  function bindScopeItemSlots(scope, row, item, motion) {
    const bindings = elementSlots.get(row.el);
    if (!bindings) return;
    for (const entry of bindings) {
      registerScopeSlot(scope, entry.key, (rawVal, now) => {
        // The DOM no longer matches the last full render, even if the
        // next full screen restores exactly that original item.
        row.signature = null;
        return entry.apply(item, rawVal, motion, now);
      });
    }
  }

  function writeMotionVars() {
    main.style.setProperty('--du-route-ms', motionTheme.route_ms + 'ms');
    main.style.setProperty('--du-tab-ms', motionTheme.tab_ms + 'ms');
    main.style.setProperty('--du-card-ms', motionTheme.card_ms + 'ms');
    main.style.setProperty('--du-fade-ms', motionTheme.fade_ms + 'ms');
    main.style.setProperty('--du-press-ms', motionTheme.press_ms + 'ms');
    main.style.setProperty('--du-release-ms', motionTheme.release_ms + 'ms');
    main.style.setProperty('--du-press-scale', String(motionTheme.press_percent / 100));
    main.style.setProperty('--du-parallax', motionTheme.parallax_percent + '%');
    main.style.setProperty('--du-card-corner', motionTheme.corner + 'px');
  }

  function applyMotionTheme(raw) {
    rawMotionTheme = raw ?? null;
    motionTheme = normalizeMotionTheme(rawMotionTheme);
    writeMotionVars();
  }

  function applyStyle(style) {
    main.removeAttribute('style');
    if (activeScheme) main.style.colorScheme = activeScheme;
    main.classList.toggle('du-styled', !!style);
    main.classList.toggle('du-serif', !!style?.serif);
    writeMotionVars();
    if (!style) return;
    const hex = (rgb) => '#' + rgb.toString(16).padStart(6, '0');
    for (const key of ['page', 'surface', 'ink', 'muted', 'accent']) {
      const pair = [style.light[key], style.dark[key]].map(hex);
      main.style.setProperty('--du-' + key, 'light-dark(' + pair.join(',') + ')');
    }
    for (const key of ['gap', 'inset', 'radius', 'max_width']) {
      main.style.setProperty('--du-' + key, style[key] + 'px');
    }
    main.style.setProperty('--du-column', columnMin(style.min_column));
    main.style.setProperty('--du-motion', style.motion_ms + 'ms');
  }

  const curves = { Linear: 'linear', EaseOut: 'ease-out', EaseInOut: 'ease-in-out' };
  function cancelReveals(root) {
    for (const animation of root.getAnimations({ subtree: true })) {
      if (animation.id === 'du-reveal') animation.cancel();
    }
  }
  function clearExitLayer() {
    if (exitLayer) {
      exitLayer.remove();
      exitLayer = null;
    }
  }
  function cancelRouteTransitions(root) {
    for (const animation of root.getAnimations({ subtree: true })) {
      if (animation.id === 'du-route') animation.cancel();
    }
    clearExitLayer();
  }
  function stopMotion() {
    if (reduced.matches) {
      cancelReveals(main);
      cancelRouteTransitions(main);
    }
  }
  reduced.addEventListener('change', stopMotion);

  function cloneInertNode(source) {
    const copy = source.cloneNode(true);
    copy.removeAttribute('id');
    copy.removeAttribute('data-du-id');
    copy.removeAttribute('data-du-option');
    if (copy.tabIndex >= 0) copy.tabIndex = -1;
    for (const el of copy.querySelectorAll('[id],[data-du-id],[data-du-option],[tabindex]')) {
      el.removeAttribute('id');
      el.removeAttribute('data-du-id');
      el.removeAttribute('data-du-option');
      if (el.tabIndex >= 0) el.tabIndex = -1;
    }
    return copy;
  }

  function startExitTransition(move, spec) {
    if (!move || !spec?.allowsExit || typeof pagePane.animate !== 'function' || !main.contains(pagePane)) return;
    clearExitLayer();
    const ghost = node('div', 'du-route-exit');
    ghost.setAttribute('aria-hidden', 'true');
    ghost.inert = true;
    const inner = node('div', 'du-route-exit-inner');
    inner.style.transform = 'translateY(' + (-pagePane.scrollTop) + 'px)';
    inner.append(cloneInertNode(pageHeader), cloneInertNode(content));
    ghost.append(inner);
    if (move.kind === 'pop') pagePane.after(ghost);
    else pagePane.before(ghost);
    exitLayer = ghost;
    const anim = ghost.animate(
      [
        { transform: 'translateX(0)', opacity: 1 },
        { transform: 'translateX(' + spec.exitX + ')', opacity: spec.exitOpacity },
      ],
      { id: 'du-route', duration: spec.duration, easing: spec.easing },
    );
    const cleanup = () => {
      if (exitLayer === ghost) clearExitLayer();
      else ghost.remove();
    };
    anim.addEventListener('finish', cleanup, { once: true });
    anim.addEventListener('cancel', cleanup, { once: true });
  }

  function syncRoute(next, nextRoute, move, spec, restoreScroll) {
    if (restoreScroll != null) {
      pagePane.scrollTop = restoreScroll;
    } else if (move != null) {
      pagePane.scrollTop = 0;
    }
    if (move != null) {
      for (const animation of pagePane.getAnimations({ subtree: false })) {
        if (animation.id === 'du-route') animation.cancel();
      }
      if (spec && typeof pagePane.animate === 'function') {
        pagePane.animate(
          [
            { transform: 'translateX(' + spec.fromX + ')', opacity: spec.fromOpacity },
            { transform: 'translateX(0)', opacity: 1 },
          ],
          { id: 'du-route', duration: spec.duration, easing: spec.easing },
        );
      }
    }
    activeRoute = nextRoute;
    activeAllowsExit = next.allows_exit === true;
    if (onRouteRestore && nextRoute) {
      const histHost = historyHost ?? (typeof window !== 'undefined' && window.history ? window : null);
      if (histHost) {
        if (!navBridge) navBridge = connectNavigation(histHost, nextRoute, onRouteRestore);
        else navBridge.write(nextRoute);
      }
    } else if (!nextRoute && navBridge) {
      navBridge.dispose();
      navBridge = null;
    }
  }

  function reveal(target, motion) {
    if (!motion?.ms || reduced.matches ||
        (!motion.fade && !motion.rise && motion.scale === 100)) return;
    const from = {
      transform: 'translateY(' + motion.rise + 'px) scale(' + motion.scale / 100 + ')',
    };
    if (motion.fade) from.opacity = 0;
    return target.animate([from, {}],
      { id: 'du-reveal', duration: motion.ms, easing: curves[motion.curve] });
  }

  const changes = new WeakMap();
  function updateValue(target, value, motion, now) {
    if (target.textContent === value) return;
    target.textContent = value;
    revealChange(target, motion, now);
  }

  function revealChange(target, motion, now) {
    const prior = changes.get(target);
    prior?.animation?.cancel();
    const animate = !prior || now - prior.at >= motion?.ms;
    changes.set(target, { at: now, animation: animate ? reveal(target, motion) : null });
  }

  function updateHeading(copy, h, motion, now) {
    updateValue(copy.firstElementChild, text(h.title), motion, now);
    const sub = copy.querySelector('small');
    if (!h.subtitle) sub?.remove();
    else if (sub) updateValue(sub, text(h.subtitle), motion, now);
    else copy.firstElementChild.after(node('small', '', text(h.subtitle)));
    const detail = copy.querySelector('code');
    if (!h.mono_detail) detail?.remove();
    else if (!detail) copy.append(node('code', '', h.mono_detail));
    else if (detail.textContent !== h.mono_detail) detail.textContent = h.mono_detail;
  }

  function press(cmd, fields = {}) {
    if (!state || disposed) return;
    const result = command({ cmd, rev: state.rev, ...fields });
    if (!result.ok) onError(new Error(result.error));
  }

  function bind(el, id, option) {
    el.dataset.duId = id;
    if (option != null) el.dataset.duOption = option;
    return el;
  }

  // The policy is resolved once by MoonBit from the safe viewport.
  // A pending confirmation hides both panes without changing their layout.
  const split = () => screen?.presentation?.split === true && state?.sheet === screen.presentation.id;
  const interactive = el => !confirm.open && main.contains(el) &&
    (split() || sheet.open === sheet.contains(el));

  function control(id, label, option, cls) {
    const el = button(label, () => {
      if (interactive(el) && el.getAttribute('aria-pressed') !== 'true' &&
          !el.matches('[role=radio][aria-checked=true]')) press('activate', { id, option });
    }, cls);
    return bind(el, id, option);
  }

  // The core has resolved the scope chain. Web uses the solid preset even
  // when another host can provide an interactive glass surface.
  function applyButtonStyle(el, b, fallback) {
    const look = b.appearance?.web ?? b.appearance?.base;
    const preset = look?.preset;
    // Remove absent paints too, since keyed controls survive theme changes.
    el.style.backgroundColor = paint(look?.background);
    el.style.color = paint(look?.foreground);
    if (look) {
      el.dataset.appearance = ['plain', 'outlined', 'filled'].includes(preset) ? preset
        : b.role === 'primary' ? 'filled' : b.role === 'secondary' ? 'outlined' : 'plain';
    } else if (fallback) el.dataset.appearance = fallback;
    else delete el.dataset.appearance;
    const dimension = n => Number.isInteger(n) && n >= 0 && n <= 512;
    el.style.borderRadius = dimension(look?.radius) ? look.radius + 'px' : '';
    // The host uses border-box. An explicit minimum replaces the theme's
    // default 3rem, while padding and wrapped text can still require more.
    el.style.minHeight = dimension(look?.min_height) ? Math.max(44, look.min_height) + 'px' : '';
  }

  function action(b) {
    const el = control(b.id, text(b.label), undefined, 'du-button du-' + b.role);
    if (b.appearance) applyButtonStyle(el, b);
    el.disabled = b.disabled;
    if (b.icon) el.prepend(symbol(b.icon));
    return el;
  }

  function heading(item) {
    const body = node('span', 'du-copy');
    body.append(node('strong', '', text(item.title)));
    if (item.subtitle) body.append(node('small', '', text(item.subtitle)));
    if (item.mono_detail) body.append(node('code', '', item.mono_detail));
    return body;
  }

  function leading(el, item) {
    if (item.icon) el.append(symbol(item.icon));
  }

  // A controlled field keeps the same DOM node while its slice is replaced.
  // Do not overwrite marked text, move the caret on echo or dispatch both
  // compositionend and the browser's final input event.
  const edits = new WeakMap();
  function applyFieldError(row, input, errEl, errVal) {
    const msg = errVal ? text(errVal) : '';
    row.classList.toggle('du-invalid', Boolean(msg));
    if (msg) {
      input.setAttribute('aria-invalid', 'true');
      errEl.textContent = msg;
      errEl.hidden = false;
    } else {
      input.removeAttribute('aria-invalid');
      errEl.textContent = '';
      errEl.hidden = true;
    }
  }
  function fieldInputType(item) {
    if (item.secure) return 'password';
    if (item.keyboard === 'email') return 'email';
    if (item.keyboard === 'url') return 'url';
    if (item.keyboard === 'phone') return 'tel';
    return 'text';
  }
  function fieldInputMode(item) {
    if (item.keyboard === 'email') return 'email';
    if (item.keyboard === 'number') return 'numeric';
    if (item.keyboard === 'decimal') return 'decimal';
    if (item.keyboard === 'phone') return 'tel';
    if (item.keyboard === 'url') return 'url';
    return null;
  }
  function textField(item, existing) {
    const row = existing ?? node('label', 'du-field');
    const multiline = item.kind === 'text_area';
    if (!existing) {
      const input = bind(node(multiline ? 'textarea' : 'input'), item.id);
      if (!multiline) input.type = fieldInputType(item);
      const errEl = node('small', 'du-field-error');
      errEl.setAttribute('role', 'alert');
      errEl.hidden = true;
      const state = { composing:false, value:item.value, hasSubmit: !!item.on_submit };
      edits.set(input, state);
      const commit = () => {
        if (!interactive(input) || input.disabled || state.composing || input.value === state.value) return;
        state.value = input.value;
        press('edit', { id: input.dataset.duId, value: input.value });
      };
      input.addEventListener('compositionstart', () => { state.composing = true; });
      input.addEventListener('compositionend', () => { state.composing = false; commit(); });
      input.addEventListener('input', event => { if (!event.isComposing) commit(); });
      if (!multiline) {
        input.addEventListener('keydown', (e) => {
          if (e.key === 'Enter' && !e.isComposing && !input.disabled && state.hasSubmit) {
            e.preventDefault?.();
            commit();
            if (interactive(input)) press('activate', { id: input.dataset.duId + '.$submit' });
          }
        });
      }
      row.append(node('span'), input, errEl);
      setElementSlotBindings(row, [
        {
          key: item.id,
          apply(cur, rawVal) {
            const nextVal = String(rawVal ?? '');
            cur.value = nextVal;
            if (!state.composing) {
              state.value = nextVal;
              if (input.value !== nextVal) input.value = nextVal;
            }
            return true;
          },
        },
        {
          key: item.id + '.$error',
          apply(cur, rawVal) {
            cur.error = rawVal == null ? null : decodeCompactUiText(rawVal);
            applyFieldError(row, input, errEl, cur.error);
            return true;
          },
        },
      ]);
    }
    const [label, input, errEl] = row.children;
    const edit = edits.get(input);
    edit.hasSubmit = !!item.on_submit;
    if (multiline && (edit.min !== item.min_lines || edit.max !== item.max_lines)) {
      input.rows = edit.min = item.min_lines;
      edit.max = item.max_lines;
      input.style.setProperty('--du-min-lines', edit.min);
      input.style.setProperty('--du-max-lines', edit.max);
    }
    if (!multiline) {
      const nextType = fieldInputType(item);
      if (input.type !== nextType) input.type = nextType;
      const mode = fieldInputMode(item);
      if (mode) {
        input.inputMode = mode;
        input.setAttribute('inputmode', mode);
      } else {
        input.removeAttribute('inputmode');
      }
      if (item.submit_label && item.submit_label !== 'default') {
        input.enterKeyHint = item.submit_label;
        input.setAttribute('enterkeyhint', item.submit_label);
      } else {
        input.removeAttribute('enterkeyhint');
      }
    }
    const title = text(item.title);
    if (label.textContent !== title) label.textContent = title;
    input.placeholder = text(item.placeholder);
    input.disabled = item.disabled;
    if (item.disabled) edit.composing = false;
    if (!edit.composing) {
      edit.value = item.value;
      if (input.value !== item.value) input.value = item.value;
    }
    applyFieldError(row, input, errEl, item.error);
    return row;
  }

  const pickers = new WeakMap();
  function searchPicker(item, existing) {
    const root = existing ?? node('div', 'du-field du-search-picker');
    if (!existing) {
      const label = node('span');
      const controls = node('div', 'du-picker-row');
      const trigger = bind(node('button', 'du-picker-trigger'), item.id);
      trigger.type = 'button';
      trigger.setAttribute('aria-haspopup', 'dialog');
      const triggerText = node('span', 'du-picker-trigger-label');
      const chevron = node('span', 'du-chevron', '›');
      chevron.setAttribute('aria-hidden', 'true');
      trigger.append(triggerText, chevron);

      const clearBtn = node('button', 'du-picker-clear', '×');
      clearBtn.type = 'button';
      clearBtn.setAttribute('aria-label', 'Clear');
      clearBtn.hidden = true;

      const dialog = node('dialog', 'du-dialog du-search-picker-dialog');
      const head = node('div', 'du-search-picker-head');
      const dialogTitle = node('strong', 'du-search-picker-title');
      const closeBtn = node('button', 'du-search-picker-close', '×');
      closeBtn.type = 'button';
      closeBtn.setAttribute('aria-label', 'Close');
      head.append(dialogTitle, closeBtn);

      const filterInput = node('input', 'du-search-picker-input');
      filterInput.type = 'search';
      filterInput.autocomplete = 'off';
      filterInput.setAttribute('aria-label', text(item.title));

      const list = node('div', 'du-search-picker-list');
      list.setAttribute('role', 'listbox');
      dialog.append(head, filterInput, list);
      controls.append(trigger, clearBtn);
      root.append(label, controls, dialog);

      const state = { item, selected: item.selected ?? null };
      pickers.set(root, state);

      const openDialog = () => {
        if (typeof dialog.showModal === 'function') showModal(dialog);
        else dialog.setAttribute('open', '');
      };
      const closeDialog = () => {
        if (typeof dialog.close === 'function' && dialog.open) dialog.close();
        else dialog.removeAttribute('open');
      };
      const renderTrigger = () => {
        const cur = state.item;
        const selectedOpt = state.selected == null
          ? null
          : cur.options.find((o) => o.value === state.selected) ?? null;
        if (selectedOpt) {
          const detailTxt = selectedOpt.detail ? ` · ${text(selectedOpt.detail)}` : '';
          triggerText.textContent = text(selectedOpt.label) + detailTxt;
          triggerText.classList.remove('du-placeholder');
        } else {
          triggerText.textContent = text(cur.placeholder) || 'Select';
          triggerText.classList.add('du-placeholder');
        }
        trigger.disabled = !!cur.disabled;
        clearBtn.hidden = !(cur.clearable && state.selected != null && !cur.disabled);
        clearBtn.disabled = !!cur.disabled;
      };
      const renderList = () => {
        const cur = state.item;
        const q = filterInput.value.trim().toLowerCase();
        const matches = cur.options.filter((opt) => {
          if (!q) return true;
          const lbl = text(opt.label).toLowerCase();
          const dtl = opt.detail ? text(opt.detail).toLowerCase() : '';
          return lbl.includes(q) || dtl.includes(q) || String(opt.value).toLowerCase().includes(q);
        });
        const items = matches.map((opt) => {
          const btn = node('button', 'du-search-picker-option');
          btn.type = 'button';
          btn.setAttribute('role', 'option');
          btn.dataset.value = opt.value;
          const isSel = opt.value === state.selected;
          btn.setAttribute('aria-selected', String(isSel));
          if (opt.icon) btn.append(symbol(opt.icon));
          const copy = node('span', 'du-copy');
          copy.append(node('strong', '', text(opt.label)));
          if (opt.detail) copy.append(node('small', '', text(opt.detail)));
          btn.append(copy);
          if (isSel) btn.append(checkmark());
          btn.addEventListener('click', () => {
            closeDialog();
            if (!cur.disabled && interactive(trigger)) {
              press('edit', { id: cur.id, value: opt.value });
            }
          });
          return btn;
        });
        list.replaceChildren(...items);
      };
      state.renderTrigger = renderTrigger;
      state.renderList = renderList;
      state.label = label;
      state.dialogTitle = dialogTitle;
      state.filterInput = filterInput;

      trigger.addEventListener('click', () => {
        if (state.item.disabled || !interactive(trigger)) return;
        filterInput.value = '';
        renderList();
        openDialog();
        filterInput.focus?.();
      });
      clearBtn.addEventListener('click', () => {
        if (!state.item.clearable || state.item.disabled || !interactive(trigger)) return;
        press('edit', { id: state.item.id, value: '' });
      });
      closeBtn.addEventListener('click', closeDialog);
      filterInput.addEventListener('input', renderList);
      dialog.addEventListener('cancel', (e) => { e.preventDefault(); closeDialog(); });

      setElementSlotBindings(root, [{
        key: item.id,
        apply(cur, rawVal) {
          const nextSel = rawVal == null ? null : String(rawVal);
          cur.selected = nextSel;
          state.selected = nextSel;
          renderTrigger();
          if (dialog.hasAttribute('open') || dialog.open) renderList();
          return true;
        },
      }]);
    }
    const state = pickers.get(root);
    state.item = item;
    state.selected = item.selected ?? null;
    const title = text(item.title);
    if (state.label.textContent !== title) state.label.textContent = title;
    if (state.dialogTitle.textContent !== title) state.dialogTitle.textContent = title;
    state.filterInput.placeholder = text(item.placeholder) || title;
    state.filterInput.setAttribute('aria-label', title);
    state.renderTrigger();
    if (root.children[2].hasAttribute('open') || root.children[2].open) state.renderList();
    return root;
  }

  function picker(item) {
    const label = text(item.title);
    if (item.style === 'menu') {
      const row = node('label', 'du-row du-menu');
      const select = bind(node('select'), item.id);
      for (const opt of item.options) select.add(new Option(text(opt.label), opt.value));
      select.value = item.selected;
      select.addEventListener('change', () => {
        const option = select.value;
        select.value = item.selected;
        if (interactive(select) && option !== item.selected) press('activate', { id: item.id, option });
      });
      row.append(node('strong', 'du-copy', label), select);
      return row;
    }
    const group = node('fieldset', 'du-picker');
    group.append(node('legend', '', label));
    const buttons = node('div', 'du-segments');
    for (const opt of item.options) {
      const selected = opt.value === item.selected;
      const btn = control(item.id, text(opt.label), opt.value, 'du-option');
      btn.setAttribute('aria-pressed', String(selected));
      buttons.append(btn);
    }
    group.append(buttons);
    return group;
  }

  const graphicCtx = { node, button, text, revealChange, interactive, press };
  function graphic(g, previous, motion, now) {
    return renderGraphic(g, previous, motion, now, graphicCtx);
  }

  const sliders = new WeakMap();
  function slider(item, existing) {
    const wrap = existing ?? node('div', 'du-slider');
    if (!existing) {
      const top = node('div', 'du-slider-header');
      top.append(node('strong'), node('span', 'du-slider-val'));
      const range = bind(node('input'), item.id);
      range.type = 'range';
      const state = {
        dragging: false,
        value: item.value,
        hasLabel: !!item.label,
        item,
        throttle: null,
      };
      state.throttle = createSliderThrottle(SLIDER_THROTTLE_MS, (next) => {
        if (!interactive(range) || range.disabled) return;
        press('edit', { id: state.item.id, value: next });
      });
      sliders.set(range, state);
      const onInput = () => {
        if (!interactive(range) || range.disabled) return;
        const next = Number(range.value);
        if (!Number.isFinite(next)) return;
        state.value = next;
        if (!state.hasLabel) top.lastElementChild.textContent = String(next);
        if (state.dragging) state.throttle.onInput(next);
        else state.throttle.flush(next);
      };
      const endDrag = () => {
        state.dragging = false;
        if (!interactive(range) || range.disabled) return;
        const next = Number(range.value);
        if (Number.isFinite(next)) {
          state.value = next;
          if (!state.hasLabel) top.lastElementChild.textContent = String(next);
          state.throttle.flush(next);
        }
      };
      range.addEventListener('pointerdown', () => { state.dragging = true; });
      range.addEventListener('pointerup', endDrag);
      range.addEventListener('pointercancel', endDrag);
      range.addEventListener('blur', () => { if (state.dragging) endDrag(); });
      range.addEventListener('input', onInput);
      range.addEventListener('change', endDrag);
      wrap.append(top, range);
      setElementSlotBindings(wrap, [
        {
          key: item.id,
          apply(cur, rawVal) {
            const nextVal = Number(rawVal);
            if (!Number.isFinite(nextVal)) return false;
            cur.value = nextVal;
            if (!state.dragging) {
              state.value = nextVal;
              state.throttle.syncExternal(nextVal);
              if (Number(range.value) !== nextVal) range.value = String(nextVal);
              if (!state.hasLabel) top.lastElementChild.textContent = String(nextVal);
            }
            return true;
          },
        },
        {
          key: item.id + '.$label',
          apply(cur, rawVal) {
            const nextLabel = decodeCompactUiText(rawVal);
            cur.label = nextLabel;
            state.hasLabel = !!nextLabel;
            top.lastElementChild.textContent = nextLabel
              ? text(nextLabel)
              : String(state.dragging ? state.value : cur.value);
            return true;
          },
        },
      ]);
    }
    const [top, range] = wrap.children;
    const state = sliders.get(range);
    state.item = item;
    state.hasLabel = !!item.label;
    top.firstElementChild.textContent = text(item.title);
    top.lastElementChild.textContent = item.label
      ? text(item.label)
      : String(state.dragging ? state.value : item.value);
    range.min = String(item.min);
    range.max = String(item.max);
    range.step = item.step > 0 ? String(item.step) : 'any';
    range.disabled = !!item.disabled;
    if (item.disabled) state.dragging = false;
    if (!state.dragging) {
      state.value = item.value;
      state.throttle.syncExternal(item.value);
      if (Number(range.value) !== item.value) range.value = String(item.value);
    }
    return wrap;
  }

  function datePicker(item, existing) {
    const row = existing ?? node('label', 'du-row du-date-picker');
    if (!existing) {
      const input = bind(node('input'), item.id);
      input.addEventListener('change', () => {
        if (!interactive(input) || input.disabled || !input.value) return;
        if (input.value !== input.dataset.duLast) {
          input.dataset.duLast = input.value;
          press('edit', { id: item.id, value: input.value });
        }
      });
      row.append(node('strong', 'du-copy'), input);
      setElementSlotBindings(row, [{
        key: item.id,
        apply(cur, rawVal) {
          const nextVal = String(rawVal ?? '');
          if (!isValidDateValue(nextVal, cur.mode)) return true;
          cur.value = nextVal;
          input.dataset.duLast = nextVal;
          if (input.value !== nextVal) input.value = nextVal;
          return true;
        },
      }]);
    }
    const [label, input] = row.children;
    label.textContent = text(item.title);
    input.type = item.mode === 'time' ? 'time' : item.mode === 'date_time' ? 'datetime-local' : 'date';
    input.min = item.min && isValidDateValue(item.min, item.mode) ? item.min : '';
    input.max = item.max && isValidDateValue(item.max, item.mode) ? item.max : '';
    input.disabled = !!item.disabled;
    const safeVal = isValidDateValue(item.value, item.mode) ? item.value : '';
    input.dataset.duLast = safeVal;
    if (input.value !== safeVal) input.value = safeVal;
    return row;
  }

  function menuItem(item) {
    const details = node('details', 'du-action-menu');
    const summary = node('summary', 'du-row');
    summary.dataset.duId = item.id;
    if (item.disabled) {
      summary.setAttribute('aria-disabled', 'true');
      details.tabIndex = -1;
      summary.addEventListener('click', e => e.preventDefault());
    }
    if (item.icon) summary.append(symbol(item.icon));
    summary.append(node('strong', 'du-copy', text(item.title)), node('span', 'du-chevron', '▾'));
    const panel = node('div', 'du-menu-panel');
    for (const btn of item.actions) {
      const el = action({ ...btn, disabled: !!item.disabled || !!btn.disabled });
      el.addEventListener('click', () => { details.open = false; });
      panel.append(el);
    }
    details.addEventListener('keydown', e => {
      if (e.key === 'Escape' && details.open) {
        e.preventDefault();
        details.open = false;
        summary.focus();
      }
    });
    details.append(summary, panel);
    return details;
  }

  function render(item, activateRow) {
    switch (item.kind) {
      case 'row': {
        const hasAction = !!item.action;
        const hasActions = Array.isArray(item.actions) && item.actions.length > 0;
        if (!hasAction && !hasActions && renderRow) {
          const custom = renderRow(item, text);
          if (custom) return custom;
        }
        const row = !hasAction ? node('div', 'du-row') :
          activateRow ? bind(button('', activateRow, 'du-row'), item.id) : control(item.id, '', undefined, 'du-row');
        if (hasAction && item.disabled) row.disabled = true;
        row.dataset.tone = item.tone;
        leading(row, item);
        row.append(heading(item));
        if (item.value) row.append(node('span', 'du-value', text(item.value)));
        const a = item.accessory;
        if (a?.kind === 'badge') row.append(node('span', 'du-badge', text(a.text)));
        if (a?.kind === 'chevron') row.append(node('span', 'du-chevron', '›'));
        if (a?.kind === 'checkmark') row.append(checkmark());
        const rowEl = row;
        const outEl = !hasActions ? row : (() => {
          const wrap = node('div', 'du-row-wrap');
          const bar = node('div', 'du-row-actions');
          for (const btn of item.actions) {
            bar.append(action({ ...btn, disabled: !!item.disabled || !!btn.disabled }));
          }
          wrap.append(row, bar);
          return wrap;
        })();
        const copyEl = rowEl.querySelector('.du-copy');
        if (item.id && copyEl) {
          setElementSlotBindings(outEl, [
            {
              key: item.id,
              apply(cur, rawVal, motion, now) {
                const nextTitle = decodeCompactUiText(rawVal);
                cur.title = nextTitle;
                if (copyEl.firstElementChild) {
                  updateValue(copyEl.firstElementChild, text(nextTitle), motion, now);
                }
                return true;
              },
            },
            {
              key: item.id + '.$subtitle',
              apply(cur, rawVal, motion, now) {
                cur.subtitle = decodeCompactUiText(rawVal);
                updateHeading(copyEl, cur, motion, now);
                return true;
              },
            },
            {
              key: item.id + '.$value',
              apply(cur, rawVal, motion, now) {
                const nextVal = decodeCompactUiText(rawVal);
                cur.value = nextVal;
                const valEl = rowEl.querySelector(':scope > .du-value');
                if (!nextVal) {
                  valEl?.remove();
                } else if (valEl) {
                  updateValue(valEl, text(nextVal), motion, now);
                } else {
                  const created = node('span', 'du-value', text(nextVal));
                  copyEl.after(created);
                  revealChange(created, motion, now);
                }
                return true;
              },
            },
          ]);
        }
        return outEl;
      }
      case 'picker': return picker(item);
      case 'search_picker': return searchPicker(item);
      case 'table': return dataTable(item);
      case 'menu': return menuItem(item);
      case 'toggle': {
        const row = control(item.id, '', undefined, 'du-row');
        row.setAttribute('role', 'switch');
        row.setAttribute('aria-checked', String(item.checked));
        row.append(heading(item), node('span', 'du-switch'));
        setElementSlotBindings(row, [{
          key: item.id,
          apply(cur, rawVal) {
            cur.checked = Boolean(rawVal);
            row.setAttribute('aria-checked', String(cur.checked));
            return true;
          },
        }]);
        return row;
      }
      case 'banner': {
        const b = item.banner;
        const el = node('div', 'du-banner');
        el.dataset.tone = b.tone;
        el.setAttribute('role', 'status');
        if (b.icon) el.append(symbol(b.icon));
        el.append(node('span', 'du-copy', text(b.text)));
        if (b.retry_action) {
          const retry = b.retry_label ? text(b.retry_label) : screen.labels?.retry ?? resolveText('app.retry', {});
          el.append(control(b.id, retry, undefined, 'du-link'));
        }
        return el;
      }
      case 'button': return action(item.button);
      case 'divider': return node('hr');
      default: throw new Error('Unknown semantic control ' + item.kind);
    }
  }

  // Keep the accessible state current even while the visual fill is
  // catching up. Transform transitions retarget from the displayed width.
  function progress(item, previous, motion) {
    const el = previous ?? node('div', 'du-progress');
    if (!previous) {
      el.setAttribute('role', 'progressbar');
      const caption = node('div', 'du-progress-caption');
      caption.append(node('span'), node('span'));
      const track = node('div', 'du-progress-track');
      track.append(node('div', 'du-progress-fill'));
      el.append(caption, track);
      setElementSlotBindings(el, [{
        key: item.id,
        apply(cur, rawVal, curMotion) {
          if (!rawVal || typeof rawVal !== 'object') return false;
          cur.completed = rawVal.completed ?? null;
          cur.label = decodeCompactUiText(rawVal.label);
          progress(cur, el, curMotion);
          return true;
        },
      }]);
    }
    const [title, label] = el.firstElementChild.children;
    const fill = el.lastElementChild.firstElementChild;
    title.textContent = text(item.title);
    label.textContent = text(item.label);
    el.setAttribute('aria-label', title.textContent);
    el.setAttribute('aria-valuetext', label.textContent);
    el.setAttribute('aria-valuemin', '0');
    el.setAttribute('aria-valuemax', item.total);
    const known = item.completed != null;
    const animate = known && el.hasAttribute('aria-valuenow') && motion?.ms;
    el.classList.toggle('du-progress-busy', !known);
    el.classList.toggle('du-running', !known && motion?.ms !== 0 && screen?.style?.motion_ms !== 0);
    fill.style.setProperty('--du-progress-ms', (animate ? motion.ms : 0) + 'ms');
    fill.style.setProperty('--du-progress-curve', curves[motion?.curve] ?? 'ease-out');
    if (known) {
      el.setAttribute('aria-valuenow', item.completed);
      fill.style.transform = 'scaleX(' + item.completed / item.total + ')';
    } else {
      el.removeAttribute('aria-valuenow');
      fill.style.removeProperty('transform');
    }
    return el;
  }

  function paintSections(container, sections, scope, motion, routes) {
    slotScopes.set(scope, new Map());
    const compositionCtx = {
      activateContainer(el, action) {
        if (!disposed && interactive(el)) core.dispatch(action.event_json);
      },
      emitGesture(gesture) {
        if (disposed || state?.confirm || (state?.sheet && scope !== "sheet" && !split())) return;
        core.dispatch({ gesture });
      },
      applyButtonStyle,
      resolveAsset,
      node,
      text,
      control,
      symbol,
      checkmark,
      reconcile,
      getDarkMedia: () => darkMedia,
      revealChange,
      mountCustomSlot,
      registerSlot(slotKey, applyFn) {
        registerScopeSlot(scope, slotKey, (rawVal, now) => {
          applyFn(rawVal, decodeCompactUiText, motion, now);
          return true;
        });
      },
    };
    const now = performance.now();
    const old = cache.get(scope) ?? new Map();
    const next = new Map();
    const nodes = [];
    const focused = container.contains(document.activeElement) ? document.activeElement.dataset : null;
    for (const section of sections) {
      const prev = old.get(section.id);
      const group = prev?.group ?? node('section', 'du-group');
      if (!prev) group.dataset.duSection = section.id;
      const list = prev?.list ?? node('div', 'du-list');
      const parts = [];
      const header = prev?.header ?? node('h2');
      const footer = prev?.footer ?? node('p', 'du-footer');
      if (!routes && section.header) {
        const label = text(section.header);
        if (header.textContent !== label) header.textContent = label;
        parts.push(header);
      }
      group.classList.toggle('du-sticky-header', Boolean(!routes && section.sticky_header && section.header));
      const tree = section.composition;
      const passive = new Set();
      function collect(n) {
        if (n.control || n.kind === 'text' || n.kind === 'image') passive.add(n.slot);
        for (const child of n.children) collect(child);
      }
      if (tree) collect(tree);
      const rows = new Map();
      const order = prev?.rows.keys();
      let changed = !!prev && prev.rows.size !== section.items.length;
      let inserted;
      for (const [idx, item] of section.items.entries()) {
        const id = item.id ?? item.button?.id ?? item.banner?.id ?? item.graphic?.id ?? idx;
        const prior = prev?.rows.get(id);
        if (prev && !changed && (order.next().value !== id || prior?.kind !== item.kind)) changed = true;
        if (routes?.has(id)) {
          rows.set(id,{kind:item.kind,el:routes.get(id).el});
          continue;
        }
        if (passive.has(idx)) {
          rows.set(id,{kind:item.kind,el:null});
          continue;
        }
        const signature = item.kind === 'banner' && !item.banner.retry_label
          ? JSON.stringify([item,screen.labels?.retry]) : JSON.stringify(item);
        const field = item.kind === 'text_field' || item.kind === 'text_area';
        const liveInput = field || item.kind === 'slider' || item.kind === 'date_picker' || item.kind === 'search_picker';
        if (prior?.signature === signature && !liveInput &&
            (item.kind !== 'progress' || (prior.ms === motion?.ms && prior.curve === motion?.curve))) {
          bindScopeItemSlots(scope, prior, { ...item }, motion);
          rows.set(id, prior);
          continue;
        }
        let el;
        if (field) {
          el = textField(item, prior?.kind === item.kind ? prior.el : null);
        } else if (item.kind === 'search_picker') {
          el = searchPicker(item, prior?.kind === item.kind ? prior.el : null);
        } else if (item.kind === 'slider') {
          el = slider(item, prior?.kind === item.kind ? prior.el : null);
        } else if (item.kind === 'date_picker') {
          el = datePicker(item, prior?.kind === item.kind ? prior.el : null);
        } else if (item.kind === 'graphic') {
          el = graphic(item.graphic, prior?.kind === item.kind ? prior.el : null, motion, now);
        } else if (item.kind === 'progress') {
          el = progress(item, prior?.kind === item.kind ? prior.el : null, motion);
        } else {
          el = render(item);
        }
        if (prev && prior?.kind !== item.kind && motion?.ms &&
            (item.kind === 'row' || item.kind === 'banner')) {
          (inserted ??= []).push(el);
        }
        const entry = { signature, el, kind: item.kind };
        if (item.kind === 'progress') {
          entry.ms = motion?.ms;
          entry.curve = motion?.curve;
        }
        bindScopeItemSlots(scope, entry, { ...item }, motion);
        rows.set(id, entry);
      }
      list.classList.toggle('du-composition',!!tree);
      const isReorderable = Boolean(section.reorderable && !tree);
      list.classList.toggle('du-reorderable', isReorderable);
      if (tree) renderComposition(list, tree, section.items, [...rows.values()], compositionCtx, motion, now);
      else if (isReorderable) renderReorderableList(list, section, rows);
      else reconcile(list, Array.from(rows.values(), (r) => r.el));
      // The clock follows structural changes, including removals and reorders.
      // Settle retained rows without interrupting independent text effects.
      let changedAt = prev?.changedAt;
      let entering = prev?.entering;
      if (changed || !motion?.ms || reduced.matches) {
        entering?.forEach(a => a?.cancel());
        entering = undefined;
        if (motion?.ms && !reduced.matches) {
          if (inserted && (changedAt == null || now - changedAt >= motion.ms)) {
            entering = inserted.map(el => reveal(el, motion));
          }
          changedAt = now;
        } else changedAt = undefined;
      }
      parts.push(list);
      if (section.footer) {
        const label = text(section.footer);
        if (footer.textContent !== label) footer.textContent = label;
        parts.push(footer);
      }
      reconcile(group, parts);
      next.set(section.id, { group, list, rows, header, footer, changedAt, entering });
      nodes.push(group);
    }
    reconcile(container, nodes);
    cache.set(scope, next);
    if (focused?.duId && !container.contains(document.activeElement)) {
      const match = Array.from(container.querySelectorAll('[data-du-id]')).find(
        (el) => el.dataset.duId === focused.duId && el.dataset.duOption === focused.duOption
      );
      match?.focus({ preventScroll: true });
    }
  }

  function dataTable(item) {
    const wrap = node('div', 'du-table-wrap');
    const table = node('table', 'du-table');
    table.dataset.duId = item.id;
    table.setAttribute('aria-label', text(item.title));
    if (item.striped) table.dataset.striped = 'true';
    const thead = node('thead');
    const headRow = node('tr');
    for (const col of item.columns) {
      const th = node('th');
      th.dataset.align = col.align ?? 'start';
      if (col.width != null) th.style.minWidth = `${col.width}px`;
      const isActiveSort = item.sort?.column === col.id;
      const curDir = isActiveSort ? item.sort.direction : null;
      if (col.sortable) {
        th.setAttribute('aria-sort', curDir === 'asc' ? 'ascending' : curDir === 'desc' ? 'descending' : 'none');
        const nextDir = curDir === 'asc' ? 'desc' : 'asc';
        const btn = node('button', 'du-table-sort');
        btn.type = 'button';
        btn.dataset.column = col.id;
        bind(btn, item.id, col.id);
        const indicator = curDir === 'asc' ? ' ▲' : curDir === 'desc' ? ' ▼' : ' ⇅';
        btn.textContent = text(col.title) + indicator;
        btn.addEventListener('click', () => {
          if (interactive(btn)) {
            press('edit', { id: item.id, value: { column: col.id, direction: nextDir } });
          }
        });
        th.append(btn);
      } else {
        th.textContent = text(col.title);
      }
      headRow.append(th);
    }
    thead.append(headRow);
    const tbody = node('tbody');
    for (const r of item.rows) {
      const tr = node('tr');
      tr.dataset.rowId = r.id;
      if (r.action) {
        tr.className = 'du-table-row-action';
        tr.dataset.duId = r.id;
        tr.tabIndex = 0;
        const triggerRow = () => {
          if (interactive(tr)) press('activate', { id: r.id });
        };
        tr.addEventListener('click', triggerRow);
        tr.addEventListener('keydown', (e) => {
          if ((e.key === 'Enter' || e.key === ' ') && !e.isComposing) {
            e.preventDefault?.();
            triggerRow();
          }
        });
      }
      for (const [ci, cellText] of r.cells.entries()) {
        const td = node('td', '', text(cellText));
        td.dataset.align = item.columns[ci]?.align ?? 'start';
        tr.append(td);
      }
      tbody.append(tr);
    }
    table.append(thead, tbody);
    wrap.append(table);
    return wrap;
  }

  // Keep drag controls outside buttons, labels and editors. Reuse wrappers by
  // row identity, but detach them entirely when the section stops reordering.
  const reorderRows = new WeakMap();
  const reorderState = new WeakMap();
  function renderReorderableList(list, section, rows) {
    const state = reorderState.get(list) ?? { dragging: null };
    state.ids = Array.from(rows.keys());
    reorderState.set(list, state);
    const wrappers = [];
    for (const [id, { el }] of rows) {
      let wrap = reorderRows.get(el);
      if (!wrap) {
        wrap = node('div', 'du-reorder-row');
        wrap.dataset.duReorderId = id;
        const handle = node('span', 'du-drag-handle', '⋮⋮');
        handle.tabIndex = 0;
        handle.draggable = true;
        handle.setAttribute('aria-keyshortcuts', 'Alt+ArrowUp Alt+ArrowDown');
        handle.setAttribute('role', 'group');
        handle.dataset.duId = section.id;
        handle.dataset.duOption = id;
        wrap.append(el, handle);
        reorderRows.set(el, wrap);
        const move = (from, to) => {
          if (!interactive(wrap) || from < 0 || to < 0 || to >= state.ids.length || from === to) return;
          const next = [...state.ids];
          next.splice(to, 0, next.splice(from, 1)[0]);
          press('edit', { id: section.id, value: next });
        };
        handle.addEventListener('dragstart', e => {
          state.dragging = id;
          if (e.dataTransfer) {
            e.dataTransfer.effectAllowed = 'move';
            e.dataTransfer.setData('text/plain', id);
          }
          wrap.classList.add('du-dragging');
        });
        handle.addEventListener('dragend', () => {
          wrap.classList.remove('du-dragging');
          state.dragging = null;
        });
        wrap.addEventListener('dragover', e => {
          if (state.dragging != null) e.preventDefault();
        });
        wrap.addEventListener('drop', e => {
          if (state.dragging == null) return;
          e.preventDefault();
          const from = state.ids.indexOf(state.dragging);
          state.dragging = null;
          move(from, state.ids.indexOf(id));
        });
        handle.addEventListener('keydown', e => {
          if (!e.altKey || e.isComposing || (e.key !== 'ArrowUp' && e.key !== 'ArrowDown')) return;
          e.preventDefault();
          const from = state.ids.indexOf(id);
          move(from, from + (e.key === 'ArrowUp' ? -1 : 1));
        });
      }
      if (wrap.firstElementChild !== el) wrap.prepend(el);
      const item = section.items[wrappers.length];
      wrap.lastElementChild.setAttribute('aria-label', text(item.title ?? item.button?.label) || id);
      wrappers.push(wrap);
    }
    reconcile(list, wrappers);
  }

  // Keep editable page contents mounted when the same destinations move
  // from a bottom bar to a rail. Selection always follows the reducer.
  function navigationKey(e) {
    if (e.altKey || e.ctrlKey || e.metaKey || e.isComposing || e.defaultPrevented) return;
    const tools = navigation.getAttribute('role') === 'toolbar';
    const enabled = [...navigation.querySelectorAll(tools ? 'button:enabled'
      : '.du-destination:is(button:enabled,a[href])')];
    const index = enabled.indexOf(e.target);
    if (index < 0) return;
    // Follow the actual axis of the destination group, including custom
    // headers whose links stack only when the mobile menu opens.
    const group = e.target.closest('[data-du-node=row],[data-du-node=column]');
    const layout = group && navigation.contains(group) ? getComputedStyle(group) : null;
    const vertical = layout ? layout.display === 'block' || layout.flexDirection === 'column'
      : main.dataset.duNavigation === 'rail' || navigation.dataset.style === 'menu';
    const next = vertical ? 'ArrowDown' : 'ArrowRight';
    const prev = vertical ? 'ArrowUp' : 'ArrowLeft';
    let target;
    if (e.key === 'Home') target = enabled[0];
    else if (e.key === 'End') target = enabled.at(-1);
    else if (e.key === next || e.key === prev) {
      const dir = !vertical && getComputedStyle(navigation).direction === 'rtl' ? -1 : 1;
      target = enabled[(index + (e.key === next ? dir : -dir) + enabled.length) % enabled.length];
    } else return;
    e.preventDefault();
    if (tools) {
      e.target.tabIndex = -1;
      target.tabIndex = 0;
    }
    target.focus();
  }

  function clearNavigation() {
    if (!navigation) return;
    navigation.removeEventListener('keydown', navigationKey);
    document.removeEventListener('click', closeMenu);
    cache.delete('navigation');
    navigation.remove();
    navigation = null;
    destinations.clear();
    delete main.dataset.duNavigation;
    main.style.removeProperty('--du-rail');
  }

  function closeMenu(event) {
    const menu = navigation?.querySelector(':scope > details[open]');
    if (menu && (!menu.contains(event.target) || event.target.closest('.du-destination'))) menu.open = false;
  }

  function paintToolbar(section) {
    if (navigation?.getAttribute('role') !== 'toolbar') clearNavigation();
    if (!navigation) {
      navigation = node('div', 'du-navigation du-floating');
      navigation.setAttribute('role', 'toolbar');
      navigation.addEventListener('keydown', navigationKey);
      navigation.addEventListener('focusin', event => {
        for (const control of event.currentTarget.children) {
          control.tabIndex = control === event.target ? 0 : -1;
        }
      });
      main.append(navigation);
    }
    main.dataset.duNavigation = 'bar';
    navigation.setAttribute('aria-label', text(section.header));
    const focused = navigation.contains(document.activeElement);
    const previous = navigation.querySelector('[tabindex="0"]')?.dataset.duId;
    const next = new Map();
    const controls = section.items.map(({button:b}) => {
      const signature = JSON.stringify([text(b.label), b]);
      let item = destinations.get(b.id);
      if (item?.signature !== signature) item = { el:action(b), signature };
      next.set(b.id, item);
      return item.el;
    });
    const selected = controls.find(c => !c.disabled && c.dataset.duId === previous)
      ?? controls.find(c => !c.disabled);
    for (const control of controls) control.tabIndex = control === selected ? 0 : -1;
    reconcile(navigation, controls);
    destinations = next;
    if (focused && document.activeElement !== selected) selected?.focus({preventScroll:true});
  }

  function paintNavigation(nav, section, floating) {
    if (navigation?.getAttribute('role') === 'toolbar') clearNavigation();
    if (!nav) return clearNavigation();
    if (!navigation) {
      navigation = node('nav', 'du-navigation');
      navigation.addEventListener('keydown', navigationKey);
      document.addEventListener('click', closeMenu);
      main.prepend(navigation);
    }
    const layout = nav.rail_width ? 'rail' : ['top','menu','tabs'].includes(nav.style) ? 'top' : 'bar';
    const style = nav.style ?? 'automatic';
    navigation.dataset.style = style;
    navigation.classList.toggle('du-floating', floating);
    navigation.classList.toggle('du-custom', !!section.composition);
    let panel = navigation;
    if (style === 'menu') {
      let menu = navigation.querySelector(':scope > details');
      if (!menu) {
        menu = node('details');
        const toggle = node('summary');
        menu.append(toggle, node('div','du-menu'));
        menu.addEventListener('keydown', e => {
          if (e.key === 'Escape' && menu.open) {
            e.preventDefault?.();
            menu.open = false;
            toggle.focus();
          }
        });
        navigation.replaceChildren(menu);
      }
      menu.firstElementChild.textContent = text(section.header);
      panel = menu.lastElementChild;
    }
    const moved = main.dataset.duNavigation !== layout;
    main.dataset.duNavigation = layout;
    main.style.setProperty('--du-rail', nav.rail_width + 'px');
    navigation.setAttribute('aria-label', text(section.header));
    const focus = navigation.contains(document.activeElement) ? document.activeElement.dataset.duId : null;
    const next = new Map();
    let changed = false;
    const ids = nav.destinations && new Set(nav.destinations);
    const customized = new Set();
    function collectControls(n) {
      if (n.control) customized.add(section.items[n.slot].button?.id);
      else for (const child of n.children) collectControls(child);
    }
    if (section.composition) collectControls(section.composition);
    const nodes = section.items.filter(item => !ids || ids.has(item.button?.id)).map(({button:b}) => {
      const label = text(b.label);
      // Only local fragment links may bypass native button behavior. A
      // confirmation must always complete before any navigation happens.
      const target = !b.disabled && !b.action.confirm && destinationHref?.(b.id);
      const href = typeof target === 'string' && target.startsWith('#') ? target : null;
      const signature = JSON.stringify([label, b.icon, b.disabled, b.action, href, customized.has(b.id)]);
      let entry = destinations.get(b.id);
      if (entry?.signature !== signature) {
        const el = href ? bind(node('a','du-destination'), b.id) : control(b.id, '', undefined, 'du-destination');
        if (href) {
          el.href = href;
          el.addEventListener('click', event => {
            if (!interactive(el)) return event.preventDefault();
            if (!event.defaultPrevented && !event.ctrlKey && !event.metaKey && !event.shiftKey && !event.altKey) {
              press('activate', {id:b.id});
            }
          });
        }
        if (b.icon) el.append(symbol(b.icon));
        el.append(node('span', '', label));
        el.disabled = b.disabled;
        entry = {el, signature};
      }
      if (b.id === nav.selected) {
        changed = !entry.el.hasAttribute('aria-current');
        entry.el.setAttribute('aria-current', href ? 'location' : 'page');
      } else entry.el.removeAttribute('aria-current');
      next.set(b.id, entry);
      return entry.el;
    });
    if (section.composition) {
      paintSections(panel,[section],'navigation',null,next);
    } else {
      cache.delete('navigation');
      reconcile(panel, nodes);
    }
    destinations = next;
    if (focus && !navigation.contains(document.activeElement)) {
      next.get(focus)?.el.focus({preventScroll:true});
    }
    if ((changed || moved) && !section.composition && style !== "menu") {
      const selected = next.get(nav.selected).el;
      const box = navigation.getBoundingClientRect(), item = selected.getBoundingClientRect();
      navigation.scrollBy({
        left: Math.min(0, item.left - box.left) + Math.max(0, item.right - box.right),
        top: Math.min(0, item.top - box.top) + Math.max(0, item.bottom - box.bottom),
        behavior: 'instant',
      });
    }
  }

  function paintRoot(initial) {
    seenCustomSlots = new Set();
    try {
      const { sections, style, navigation:nav } = screen;
      // presentScreen validated both references before this render. A
      // contextual toolbar occupies the same bottom slot as navigation.
      const bars = screen.floating_bars;
      const toolbar = bars?.toolbar ? sections[nav ? 1 : 0] : null;
      const first = (nav ? 1 : 0) + (toolbar ? 1 : 0);
      const layout = first ? screen.layout.slice(first) : screen.layout;
      const grouped = content.classList.contains('du-layout');
      if (grouped !== !!layout) {
        content.replaceChildren();
        content.classList.toggle('du-layout', !!layout);
        cache.clear();
        slotScopes.clear();
      }
      if (toolbar) paintToolbar(toolbar);
      else paintNavigation(nav, sections[0], !!bars?.navigation);
      if (!layout) {
        paintSections(content, sections, 'root', {
          ms: style?.motion_ms, curve: 'EaseOut', fade: true, rise: 0, scale: 100,
        });
        return;
      }
      let offset = first;
      for (const [i, group] of layout.entries()) {
        let grid = content.children[i];
        const added = !grid;
        if (added) {
          grid = node('div', 'du-grid');
          content.append(grid);
        }
        grid.style.setProperty('--du-count', Math.min(group.columns, group.count));
        grid.style.setProperty('--du-min', columnMin(group.min_column));
        if (!group.motion.ms && grid.style.getPropertyValue('--du-motion') !== '0ms') cancelReveals(grid);
        grid.style.setProperty('--du-motion', group.motion.ms + 'ms');
        paintSections(grid, sections.slice(offset, offset + group.count), i, group.motion);
        if (added && !initial) reveal(grid, group.motion);
        offset += group.count;
      }
      while (content.childElementCount > layout.length) {
        const dropScope = content.childElementCount - 1;
        cache.delete(dropScope);
        slotScopes.delete(dropScope);
        content.lastElementChild.remove();
      }
    } finally {
      pruneCustomSlots(seenCustomSlots);
      seenCustomSlots = null;
    }
  }

  // Keep the page mounted under a native dialog. Dispatch and inspection
  // always use the visible owner, even when both owners use the same key.
  const sources = new Map();
  // Only the mounted window needs a selection update. Selection is page
  // metadata and never invalidates the row descriptor or its height index.
  function markCurrent(el) {
    const id = el.dataset.duId ?? el.dataset.duRowId;
    if (id && screen.selected_row === id) el.setAttribute('aria-current', 'true');
    else el.removeAttribute('aria-current');
    return el;
  }
  function activeRows(key) {
    const page = sources.get(main);
    if (state?.sheet == null || (split() && key != null && key === page?.key)) return page;
    return sources.get(sheet);
  }
  function detachRows(owner) {
    const binding = sources.get(owner);
    if (!binding) return;
    sources.delete(owner);
    binding.unsubscribe?.();
    binding.list?.destroy();
    binding.port.remove();
    if (owner === main) {
      pagePane.classList.remove('du-scroll');
      pagePane.removeAttribute('tabindex');
    }
  }

  function attachRows(owner, source, slices) {
    const page = owner === main;
    const inline = !page && split();
    const gap = screen.style?.gap ?? (page || inline ? 12 : 0);
    const previous = sources.get(owner);
    if (previous && previous.key === source) {
      const reflow = previous.gap !== gap || previous.inline !== inline;
      previous.gap = gap;
      previous.inline = inline;
      // The page and a list can change together. Use the new generation
      // even when the list's own notification has not yet arrived.
      const next = slices ? (Object.hasOwn(slices,source) ? slices[source] : null) : previous.descriptor;
      previous.refresh(next,reflow);
      return;
    }
    detachRows(owner);
    if (!source) return;
    const port = node('div',page ? 'du-page-rows' : 'du-sheet-rows');
    if (page) {
      pagePane.classList.add('du-scroll');
      pagePane.tabIndex = 0;
      pagePane.append(port);
    } else {
      sheet.append(port);
    }
    const binding = {key:source,port,gap,inline,refresh};
    const entries = new WeakMap();
    function rowNode(item, index, previous, action) {
      // We have checked the complete address against this source and slot.
      // A trailing checkmark is decoration. Keep keyboard focus and the
      // accessible control when it changes. A new label, role, address,
      // disabled state, confirmation or custom content needs a new control.
      // A retained button dispatches only against the last verified version.
      const reusable = !action?.confirm && !avatar && resolveText === defaultText;
      const checked = !!action && item.accessory?.kind === 'checkmark';
      const accessory = checked || item.accessory?.kind === 'none' ? null : item.accessory;
      const signature = reusable ? JSON.stringify({...item,action:null,accessory}) : null;
      const prior = previous && entries.get(previous);
      if (prior && prior.signature === signature) {
        if (checked !== prior.checked) {
          const control = previous.firstElementChild;
          if (checked) control.append(checkmark());
          else control.querySelector(':scope > .du-checkmark')?.remove();
          prior.checked = checked;
        }
        prior.version = binding.descriptor;
        return previous;
      }
      const entry = {signature, checked, version:binding.descriptor};
      const el = action ? node('div') : render(item);
      if (action) {
        const {id} = item;
        const control = render(item, () => {
          if (sources.get(owner) === binding && (owner !== main || state.sheet == null || split()) &&
              binding.descriptor === entry.version && !state.confirm && port.contains(el)) {
            press('activate_row',{key:source,generation:entry.version.generation,index,id});
          }
        });
        el.append(page ? markCurrent(control) : control);
      } else if (page) {
        el.dataset.duRowId = item.id;
        markCurrent(el);
      }
      if (reusable) entries.set(el,entry);
      return el;
    }
    sources.set(owner,binding);
    binding.unsubscribe = core.subscribeSlice(source, (descriptor, meta) => {
      // A pending screen notification owns layout and may remove this list.
      // The ordinary independent subscription still works with custom cores.
      if (meta?.slices && meta.slices[key] !== screen) return;
      refresh(descriptor);
    });
    function refresh(descriptor, reflow = false) {
      if (binding !== sources.get(owner) || (!reflow && binding.descriptor === descriptor)) return;
      const scroll = page ? pagePane : binding.inline ? sheet : port;
      if (scroll === port && port.tabIndex !== 0) port.tabIndex = 0;
      else if (scroll !== port && port.hasAttribute('tabindex')) port.removeAttribute('tabindex');
      const sameCount = binding.descriptor?.count === descriptor?.count;
      if (state.confirm_row && binding === activeRows(state.confirm_row.key) &&
          (!sameCount || state.confirm_row.generation !== descriptor?.generation)) {
        press('cancel');
      }
      const saved = sameCount ? binding.list : undefined;
      const initialAnchor = saved?.anchor();
      const initialHeaderScroll = saved?.headerScroll();
      const focus = port.contains(document.activeElement) ? document.activeElement.dataset.duId : null;
      binding.descriptor = descriptor;
      const retain = saved && !reflow && descriptor?.count;
      if (!retain) {
        binding.list?.destroy();
        binding.list = null;
        scroll.scrollTop = 0;
      }
      if (port.hidden !== !descriptor?.count) port.hidden = !descriptor?.count;
      if (port.hidden) return;
      const {count,generation} = descriptor;
      try {
        const sourceRows = {
          read: (start,n) => core.readRows(source,start,n,generation).items,
          render(item,index,previous) {
            if (item.kind === 'row' && item.id && !item.action) {
              return rowNode(item,index,previous);
            }
            const action = item.action;
            const ref = action?.event_json?.$dengui_row;
            if (item.kind !== 'row' || !item.id || !action || !ref ||
                (item.tone === 'destructive' && action.confirm?.destructive !== true) ||
                action.open_sheet != null || action.dismiss_sheet ||
                Object.keys(action.event_json).length !== 1 || Object.keys(ref).length !== 4 ||
                ref.key !== source || ref.generation !== generation || ref.index !== index || ref.id !== item.id) {
              throw new Error('Invalid paged control');
            }
            return rowNode(item,index,previous,action);
          },
        };
        if (retain) saved.replaceData(sourceRows.read, sourceRows.render);
        else binding.list = bindMeasuredRows(scroll,{
          index:measured,count,estimate:60,gap:binding.gap,mount:port,initialAnchor,initialHeaderScroll,
          ...sourceRows,
        });
        if (focus && !port.contains(document.activeElement)) {
          const next = [...port.querySelectorAll('button')].find(el => el.dataset.duId === focus);
          (next ?? scroll).focus({preventScroll:true});
        }
      } catch (error) {
        binding.list?.destroy();
        binding.list = null;
        port.textContent = '—';
        onError(error);
      }
    }
  }

  function paintDialogs(slices) {
    if (confirm.open && !state.confirm) confirm.close();
    const next = screen.sheets?.find((s) => s.id === state.sheet);
    const inline = split();
    const moved = main.classList.contains('du-split') !== inline;
    const focus = document.activeElement;
    main.classList.toggle('du-split', inline);
    if (next?.id !== activeSheet?.id && activeSheet) {
      detachRows(sheet);
      sheet.close();
      sheet.replaceChildren();
      sheet.scrollTop = 0;
      cache.delete('sheet');
      slotScopes.delete('sheet');
    }
    if (next && (next !== activeSheet || moved)) {
      // Respect split layouts. Sheet placement is independent of the
      // semantic session and never changes confirmation dialog modality.
      const placement = inline ? null : sheetPlacement?.(next.id);
      if (placement === 'bottom' || placement === 'fullscreen') sheet.dataset.placement = placement;
      else delete sheet.dataset.placement;
      sheet.dataset.duSheet = next.id;
      const name = text(next.title);
      const doneLabel = screen.labels?.done ?? resolveText('app.done', {});
      sheet.setAttribute('aria-label', name);
      if (!sheet.open) {
        const bar = node('div', 'du-toolbar');
        const done = button(doneLabel, () => {
          if (sheet.open && !confirm.open && sheet.contains(done)) press('dismiss');
        }, 'du-link');
        bar.append(node('h2', '', name), done);
        sheetSections = node('div', 'du-sections');
        sheet.replaceChildren(bar, sheetSections);
      } else {
        sheet.querySelector('h2').textContent = name;
        sheet.querySelector('.du-toolbar button').textContent = doneLabel;
      }
      paintSections(sheetSections, next.sections, 'sheet', {
        ms: screen.style?.motion_ms, curve: 'EaseOut', fade: true, rise: 0, scale: 100,
      });
      // Changing modality requires closing the native dialog. Keep the
      // same nodes, subscriptions and scroll position for this selection.
      if (moved && sheet.open) sheet.close();
      if (!sheet.open) {
        if (inline) {
          if (embeddedDialogs) {
            sheet.style.inset = sheet.style.maxWidth = sheet.style.maxHeight = '';
          }
          sheet.show();
        }
        else showModal(sheet);
        if (interactive(focus)) focus.focus({preventScroll:true});
      }
    }
    if (next) attachRows(sheet, Object.hasOwn(screen.sheet_rows ?? {},next.id) ? screen.sheet_rows[next.id] : null, slices);
    activeSheet = next;
    const cfg = state.confirm;
    if (cfg && !confirm.open) {
      const name = text(cfg.title);
      confirm.setAttribute('aria-label', name);
      confirm.replaceChildren(node('h2', '', name));
      if (cfg.body) confirm.append(node('p', '', text(cfg.body)));
      const buttons = node('div', 'du-actions');
      const rev = state.rev;
      const cancelLabel = cfg.cancel_label ? text(cfg.cancel_label) : screen.labels?.cancel ?? resolveText('app.cancel', {});
      const cancel = button(cancelLabel, () => press('cancel', { rev }));
      const accept = button(text(cfg.confirm_label), () => press('confirm', { rev }), 'du-button ' + (cfg.destructive ? 'du-destructive' : 'du-primary'));
      buttons.append(cancel, accept);
      confirm.append(buttons);
      showModal(confirm);
      cancel.focus();
    }
  }

  function command(input) {
    if (!screen || disposed) return { ok: false, error: 'No screen mounted' };
    const pending = input.cmd === 'confirm' && state.confirm_row;
    const currentSource = activeRows((pending || input).key);
    if (input.cmd === 'rows' || (input.cmd === 'actions' && Object.hasOwn(input,'key'))) {
      try {
        return JSON.parse(uiRowsCommand(session, JSON.stringify(input), (key, start, limit, generation) => {
          if (currentSource?.key !== key || !currentSource.descriptor) throw new Error('Missing row source');
          return JSON.stringify(core.readRows(key, start, limit, generation || currentSource.descriptor.generation));
        }));
      } catch (e) {
        return {ok:false, rev:state.rev, error:String(e)};
      }
    }
    let reply;
    if (pending || input.cmd === 'row_control' || input.cmd === 'activate_row') {
      // A confirmation always targets the staged slot, regardless of caller fields.
      const {key,index,generation} = pending || input;
      if (!currentSource || (!pending && state.confirm) || key !== currentSource.key ||
          generation !== currentSource.descriptor?.generation || !Number.isInteger(index) ||
          (input.cmd !== 'row_control' && input.rev !== state.rev)) {
        return {ok:false, rev:state.rev, error:'Stale or hidden row'};
      }
      try {
        const row = core.readRows(key,index,1,generation).items[0];
        reply = JSON.parse(uiRowCommand(session,JSON.stringify(input),JSON.stringify(row ?? null)));
      } catch (e) {
        return {ok:false, rev:state.rev, error:String(e)};
      }
    } else {
      reply = JSON.parse(uiCommand(session, JSON.stringify(input)));
    }
    if (!reply.ok || ['inspect', 'state', 'actions', 'content', 'control', 'layout', 'row_control'].includes(input.cmd)) return reply;
    state = reply;
    paintDialogs();
    if (Object.hasOwn(reply, 'event_json')) core.dispatch(reply.event_json);
    return reply;
  }

  function applyValuesSlots(values) {
    const now = performance.now();
    const titleMotion = {
      ms: screen?.style?.motion_ms,
      curve: 'EaseOut',
      fade: false,
      rise: 0,
      scale: 100,
    };
    let allApplied = true;
    for (const [slotKey, rawVal] of Object.entries(values)) {
      if (slotKey === '$title') {
        const nextTitle = text(decodeCompactUiText(rawVal));
        updateValue(title, nextTitle, titleMotion, now);
        continue;
      }
      let matched = false;
      for (const map of slotScopes.values()) {
        const updaters = map.get(slotKey);
        if (!updaters) continue;
        for (const applyFn of updaters) {
          if (applyFn(rawVal, now)) matched = true;
        }
      }
      if (!matched) allApplied = false;
    }
    return allApplied;
  }

  function clear() {
    bindRefresh(pagePane, null);
    clearNavigation();
    cancelRouteTransitions(main);
    activeRoute = null;
    activeAllowsExit = false;
    navBridge?.dispose();
    navBridge = null;
    routeScroll.clear();
    pagePane.classList.remove('du-routed');
    applyMotionTheme(null);
    detachRows(sheet);
    detachRows(main);
    clearScreen(session);
    applyStyle(null);
    if (confirm.open) confirm.close();
    if (sheet.open) sheet.close();
    screen = state = activeSheet = null;
    main.classList.remove('du-split');
    cache.clear();
    slotScopes.clear();
    pruneCustomSlots(null);
    paintToast(null);
    paintSearch(null);
    lastFocusKey = null;
    content.replaceChildren();
    sheet.replaceChildren();
    confirm.replaceChildren();
    main.hidden = true;
  }

  sheet.addEventListener('click', e => {
    if (e.target !== sheet || !sheet.open || confirm.open || sheet.dataset.placement !== 'bottom') return;
    const r = sheet.getBoundingClientRect();
    if (e.clientX < r.left || e.clientX >= r.right || e.clientY < r.top || e.clientY >= r.bottom) press('dismiss');
  });
  sheet.addEventListener('cancel', e => {
    e.preventDefault();
    if (sheet.open && !split() && !confirm.open) press('dismiss');
  });
  main.addEventListener('keydown', e => {
    if (e.key === 'Escape' && !e.isComposing && !e.defaultPrevented && split() && !confirm.open) {
      e.preventDefault();
      press('dismiss');
    }
  });
  function normalizeShortcutKey(k) {
    if (typeof k !== 'string' || k.length === 0) return null;
    if (k === '/') return 'slash';
    if (k === 'Enter') return 'enter';
    if (k === 'Escape') return 'escape';
    if (k === 'Backspace') return 'backspace';
    if (k === 'Tab') return 'tab';
    if (k.length === 1) {
      const lower = k.toLowerCase();
      if ((lower >= 'a' && lower <= 'z') || (lower >= '0' && lower <= '9')) return lower;
    }
    return null;
  }
  function isTextInputElement(el) {
    if (!el || typeof el !== 'object') return false;
    const tag = String(el.tagName || el.localName || '').toUpperCase();
    if (tag === 'TEXTAREA') return true;
    if (tag === 'INPUT') {
      const t = String(el.type || 'text').toLowerCase();
      return !['button', 'checkbox', 'radio', 'range', 'submit', 'reset'].includes(t);
    }
    return Boolean(el.isContentEditable);
  }
  const onShortcutKeyDown = (e) => {
    if (disposed || !screen || !main.isConnected || e.isComposing || e.defaultPrevented ||
        confirm.open || (sheet.open && !split())) return;
    const list = screen.shortcuts;
    if (!Array.isArray(list) || list.length === 0) return;
    const norm = normalizeShortcutKey(e.key);
    if (!norm) return;
    const hasPrimary = !!(e.metaKey || e.ctrlKey);
    const inInput = isTextInputElement(document.activeElement) || isTextInputElement(e.target);
    for (const sc of list) {
      const mods = Array.isArray(sc.modifiers) ? sc.modifiers : [];
      const wantPrimary = mods.includes('primary');
      if (inInput && !sc.allow_in_input && !wantPrimary) continue;
      if (sc.key !== norm) continue;
      if (hasPrimary !== wantPrimary || !!e.shiftKey !== mods.includes('shift') ||
          !!e.altKey !== mods.includes('alt')) continue;
      e.preventDefault?.();
      press('activate', { id: sc.id });
      return;
    }
  };
  const keyTarget = (typeof window !== 'undefined' && typeof window.addEventListener === 'function') ? window : main;
  keyTarget.addEventListener('keydown', onShortcutKeyDown);
  confirm.addEventListener('cancel', (e) => { e.preventDefault(); press('cancel'); });
  main.hidden = true;
  const unsubscribe = core.subscribeSlice(key, (next, meta) => {
    if (disposed) return;
    if (next == null) return clear();
    if (isValuesPatch(next) && screen) {
      const response = JSON.parse(presentScreen(session, JSON.stringify(next)));
      if (!response.ok) {
        clear();
        onError(new Error(response.error));
        return;
      }
      screen = meta?.slices?.[key] ?? applyValuesPatchToScreen(screen, next.$values);
      state = response;
      if (confirm.open && !state.confirm) confirm.close();
      if (main.hidden) main.hidden = false;
      if (!applyValuesSlots(next.$values)) {
        paintRoot(false);
        paintDialogs(meta?.slices);
      }
      if (meta?.slices && sources.size > 0) {
        attachRows(main, screen.row_source, meta.slices);
        if (activeSheet) {
          attachRows(sheet, Object.hasOwn(screen.sheet_rows ?? {}, activeSheet.id) ? screen.sheet_rows[activeSheet.id] : null, meta.slices);
        }
      }
      return;
    }
    const response = JSON.parse(presentScreen(session, JSON.stringify(next)));
    if (!response.ok) {
      clear();
      onError(new Error(response.error));
      return;
    }
    const initial = screen?.id !== next.id;
    if (JSON.stringify(screen?.style) !== JSON.stringify(next.style)) applyStyle(next.style);
    if (JSON.stringify(rawMotionTheme) !== JSON.stringify(next.motion_theme)) applyMotionTheme(next.motion_theme);
    const nextRoute = isValidRoute(next.route) ? next.route : null;
    const pendingMove = routeMovement(activeRoute, nextRoute);
    const pendingSpec = routeTransitionSpec(
      pendingMove,
      motionTheme,
      reduced.matches,
      activeAllowsExit && next.allows_exit === true,
    );
    startExitTransition(pendingMove, pendingSpec);
    const restoreScroll = nextRoute ? routeScroll.transition(activeRoute, nextRoute, pagePane.scrollTop) : null;
    // Route memory reads the pane, including pages without tabs or a row source.
    pagePane.classList.toggle('du-routed', !!nextRoute);
    if (!nextRoute && screen?.navigation?.selected !== next.navigation?.selected) pagePane.scrollTop = 0;
    const selectionChanged = screen?.selected_row !== next.selected_row;
    if (screen?.style?.motion_ms && !next.style?.motion_ms) cancelReveals(main);
    if (initial) cache.clear();
    screen = next;
    state = response;
    if (main.hidden) main.hidden = false;
    const label = text(next.title);
    if (title.textContent !== label) title.textContent = label;
    if (title.dataset.mode !== next.title_mode) title.dataset.mode = next.title_mode;
    bindRefresh(pagePane, next.refresh, () => refreshBtn.click(), true);
    if (next.refresh) {
      refreshBtn.hidden = false;
      refreshBtn.disabled = !!next.refresh.refreshing;
      refreshBtn.classList.toggle('du-refreshing', !!next.refresh.refreshing);
      refreshBtn.setAttribute('aria-label', resolveText('app.refresh', {}) || 'Refresh');
    } else {
      refreshBtn.hidden = true;
      refreshBtn.disabled = false;
      refreshBtn.classList.remove('du-refreshing');
    }
    paintSearch(next.search);
    paintRoot(initial);
    syncRoute(next, nextRoute, pendingMove, pendingSpec, restoreScroll);
    if (initial) detachRows(main);
    attachRows(main, screen.row_source, meta?.slices);
    if (selectionChanged && !initial) sources.get(main)?.port.querySelectorAll('.du-row').forEach(markCurrent);
    paintDialogs(meta?.slices);
    paintToast(screen.toast);
    applyFocus(screen.focus);
  });
  return {
    command,
    setColorScheme,
    inspect: () => command({ cmd: 'inspect' }),
    destroy() {
      disposed = true;
      if (boundsObserver) {
        boundsObserver.disconnect();
        window.removeEventListener('resize', positionDialogs);
        window.removeEventListener('scroll', positionDialogs, true);
      }
      keyTarget.removeEventListener('keydown', onShortcutKeyDown);
      reduced.removeEventListener('change', stopMotion);
      unsubscribe();
      clear();
      main.remove();
    },
  };
}
