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
import { bindRefresh, paint, renderComposition } from './deng-composition.js';
import { applyValuesPatchToScreen, decodeCompactUiText, isValuesPatch } from './deng-core.js';
import {
  SLIDER_THROTTLE_MS,
  createSliderThrottle,
  defaultText,
  node,
  button,
  columnMin,
  CURVES as curves,
  cloneInertNode,
  applyButtonStyle,
  normalizeShortcutKey,
  isTextInputElement,
} from './deng-semantic-models.js';
import { createSemanticControls } from './deng-semantic-controls.js';

export { SLIDER_THROTTLE_MS, createSliderThrottle };

export function mountSemantic(root, core, key, { resolveText = defaultText, resolveAsset, embeddedDialogs = false, sheetPlacement, avatar, renderRow, renderCustomSlot, renderShaderEffect, destinationHref, historyHost, onRouteRestore, onError = console.error } = {}) {
  const session = createSession();
  const text = (label) => label?.kind === 'key' ? resolveText(label.key, label.args ?? {}) : label?.kind === 'rich' ? (label.spans ?? []).map((s) => s.text ?? '').join('') : label?.text ?? '';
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
  const navStackEl = node('div', 'du-nav-stack');
  navStackEl.hidden = true;
  const sheet = node('dialog', 'du-sheet');
  const popoverBackdrop = node('div', 'du-popover-backdrop');
  popoverBackdrop.hidden = true;
  const popoverEl = node('div', 'du-popover');
  popoverEl.setAttribute('role', 'dialog');
  popoverEl.hidden = true;
  popoverBackdrop.addEventListener('click', (e) => {
    if (e.target === popoverBackdrop && !confirm.open) press('dismiss_popover');
  });
  const confirm = node('dialog', 'du-confirm');
  const toastEl = node('div', 'du-toast');
  toastEl.setAttribute('role', 'status');
  toastEl.setAttribute('aria-live', 'polite');
  toastEl.hidden = true;
  pagePane.append(pageHeader, searchWrap, content);
  main.append(pagePane, navStackEl, sheet, popoverBackdrop, popoverEl, confirm, toastEl);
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
  const elementSlots = new WeakMap();
  const slotScopes = new Map();
  const customSlots = new Map();
  let seenCustomSlots = null;
  const hostVarOverrides = {};
  const hostVarListeners = new Set();
  function subscribeHostVarOverride(fn) {
    hostVarListeners.add(fn);
    if (Object.keys(hostVarOverrides).length > 0) fn(hostVarOverrides);
    return () => { hostVarListeners.delete(fn); };
  }
  function simulateHostVar(vars) {
    if (vars == null) {
      for (const k of Object.keys(hostVarOverrides)) delete hostVarOverrides[k];
    } else if (typeof vars === 'object') {
      for (const [k, v] of Object.entries(vars)) {
        if (v == null) delete hostVarOverrides[k];
        else if (Number.isFinite(Number(v))) hostVarOverrides[k] = Number(v);
      }
    }
    for (const fn of hostVarListeners) fn(hostVarOverrides);
    return { ...hostVarOverrides };
  }
  let activeToastId = null;
  let dismissedToastId = null;
  let toastTimer = null;
  let searchState = null;
  let lastFocusKey = null;
  let lastScrollKey = null;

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

  function applyScrollTo(scrollTo) {
    if (!scrollTo || !scrollTo.id) return;
    const scrollKey = scrollTo.id + '\0' + scrollTo.seq;
    if (scrollKey === lastScrollKey) return;
    lastScrollKey = scrollKey;
    const target = [...main.querySelectorAll('[data-du-id], [data-du-section], [data-du-row-id]')].find(
      (el) => el.dataset.duId === scrollTo.id || el.dataset.duSection === scrollTo.id || el.dataset.duRowId === scrollTo.id
    );
    if (target && typeof target.scrollIntoView === 'function') {
      const block = scrollTo.anchor === 'center' ? 'center' : scrollTo.anchor === 'end' ? 'end' : 'start';
      const behavior = scrollTo.animated === false ? 'instant' : 'smooth';
      target.scrollIntoView({ behavior, block });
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
  function applyRichText(target, label) {
    const isSafeUrl = (u) => typeof u === 'string' && (u.startsWith('https://') || u.startsWith('http://') || u.startsWith('mailto:'));
    const frag = document.createDocumentFragment();
    for (const sp of (label.spans ?? [])) {
      const el = isSafeUrl(sp.link) ? document.createElement('a') : document.createElement('span');
      el.textContent = sp.text ?? '';
      if (el.tagName === 'A') {
        el.href = sp.link;
        el.target = '_blank';
        el.rel = 'noopener noreferrer';
      }
      if (sp.bold) el.style.fontWeight = '600';
      if (sp.italic) el.style.fontStyle = 'italic';
      if (sp.code) el.style.fontFamily = 'ui-monospace, SFMono-Regular, Menlo, monospace';
      const decs = [];
      if (sp.strikethrough) decs.push('line-through');
      if (sp.underline) decs.push('underline');
      if (decs.length) el.style.textDecoration = decs.join(' ');
      if (sp.tone && sp.tone !== 'default') el.dataset.tone = sp.tone;
      frag.append(el);
    }
    target.replaceChildren(frag);
    if (typeof label.line_limit === 'number' && label.line_limit >= 1) {
      target.style.display = '-webkit-box';
      target.style.webkitBoxOrient = 'vertical';
      target.style.webkitLineClamp = String(label.line_limit);
      target.style.overflow = 'hidden';
    } else {
      target.style.removeProperty('-webkit-line-clamp');
    }
    target.style.userSelect = label.selectable ? 'text' : '';
  }

  function updateTextLabel(target, label, motion, now) {
    if (label?.kind === 'rich') {
      const sig = JSON.stringify(label);
      if (target.dataset.duRichSig === sig) return;
      target.dataset.duRichSig = sig;
      applyRichText(target, label);
      revealChange(target, motion, now);
      return;
    }
    delete target.dataset.duRichSig;
    updateValue(target, text(label), motion, now);
  }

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
    updateTextLabel(copy.firstElementChild, h.title, motion, now);
    const sub = copy.querySelector('small');
    if (!h.subtitle) sub?.remove();
    else if (sub) updateTextLabel(sub, h.subtitle, motion, now);
    else {
      const nextSub = node('small', '');
      updateTextLabel(nextSub, h.subtitle, null, now);
      copy.firstElementChild.after(nextSub);
    }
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


  const {
    action,
    heading,
    textField,
    searchPicker,
    graphic,
    slider,
    datePicker,
    progress,
    render,
    renderReorderableList,
  } = createSemanticControls({
    text,
    resolveText,
    interactive,
    press,
    bind,
    control,
    showModal,
    renderRow,
    setElementSlotBindings,
    updateValue,
    updateHeading,
    revealChange,
    getScreen: () => screen,
  });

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
      renderShaderEffect,
      subscribeHostVarOverride,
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
        const renderSlot = (slotNode) => {
          const host = node('div', 'du-slot-host');
          renderComposition(host, slotNode, [], [], compositionCtx, motion, now);
          return host;
        };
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
          el = render(item, undefined, renderSlot);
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
      const grid = !tree && !isReorderable && section.grid ? section.grid : null;
      list.classList.toggle('du-lazy-grid', Boolean(grid));
      if (grid) {
        const gap = Math.max(0, Math.min(64, Number(grid.spacing ?? 12)));
        list.style.display = 'grid';
        list.style.gap = `${gap}px`;
        list.style.gridTemplateColumns = grid.min_width != null
          ? `repeat(auto-fill, minmax(${Math.max(40, Number(grid.min_width))}px, 1fr))`
          : `repeat(${Math.max(1, Math.min(12, Number(grid.columns ?? 2)))}, minmax(0, 1fr))`;
      } else {
        list.style.display = '';
        list.style.gap = '';
        list.style.gridTemplateColumns = '';
      }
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
      const screenPlacement = screen.presentation?.id === next.id ? screen.presentation.placement : null;
      const placement = inline ? null : (screenPlacement && screenPlacement !== 'modal' ? screenPlacement : sheetPlacement?.(next.id));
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

  function paintNavStack(navStack) {
    const prevEntry = navStackEl.dataset.duNavEntry ?? null;
    const nextEntry = (navStack && Array.isArray(navStack.entries) && navStack.entries.length > 0)
      ? navStack.entries[navStack.entries.length - 1].id
      : null;
    const applyNavDom = () => {
      if (!navStack || !Array.isArray(navStack.entries) || navStack.entries.length === 0) {
        navStackEl.hidden = true;
        navStackEl.replaceChildren();
        delete navStackEl.dataset.duNavEntry;
        cache.delete('nav_stack');
        slotScopes.delete('nav_stack');
        return;
      }
      const top = navStack.entries[navStack.entries.length - 1];
      navStackEl.dataset.duNavEntry = top.id;
      const bar = node('div', 'du-nav-stack-bar');
      const back = button('\u2190', () => {
        if (!confirm.open) press('pop');
      }, 'du-nav-back du-link');
      back.setAttribute('aria-label', screen?.labels?.back || resolveText('app.back', {}) || 'Back');
      const headingEl = node('h2', 'du-nav-stack-title', text(top.title));
      const body = node('div', 'du-sections');
      bar.append(back, headingEl);
      navStackEl.replaceChildren(bar, body);
      paintSections(body, top.sections ?? [], 'nav_stack', {
        ms: screen?.style?.motion_ms, curve: 'EaseOut', fade: true, rise: 0, scale: 100,
      });
      navStackEl.hidden = false;
    };
    const hasMatched = prevEntry !== nextEntry && !reduced.matches &&
      typeof document.startViewTransition === 'function' &&
      Boolean(main.querySelector('[data-du-matched-id]'));
    if (hasMatched) {
      try {
        document.startViewTransition(applyNavDom);
        return;
      } catch (_) {}
    }
    applyNavDom();
  }

  function paintPopover(popover) {
    if (!popover) {
      popoverBackdrop.hidden = true;
      popoverEl.hidden = true;
      popoverEl.replaceChildren();
      delete popoverEl.dataset.duPopover;
      delete popoverEl.dataset.edge;
      delete popoverEl.dataset.resolvedEdge;
      cache.delete('popover');
      slotScopes.delete('popover');
      return;
    }
    popoverEl.dataset.duPopover = popover.id;
    const preferredEdge = popover.edge ?? 'bottom';
    popoverEl.dataset.edge = preferredEdge;
    const body = node('div', 'du-sections');
    popoverEl.replaceChildren(body);
    paintSections(body, popover.sections ?? [], 'popover', {
      ms: screen?.style?.motion_ms, curve: 'EaseOut', fade: true, rise: 0, scale: 100,
    });
    popoverBackdrop.hidden = false;
    popoverEl.hidden = false;
    const anchor = [...main.querySelectorAll('[data-du-id], [data-du-section]')].find(
      (el) => el.dataset.duId === popover.anchor_id || el.dataset.duSection === popover.anchor_id
    );
    if (anchor && typeof anchor.getBoundingClientRect === 'function') {
      const r = anchor.getBoundingClientRect();
      if (r && (r.width > 0 || r.height > 0)) {
        const gap = 8;
        const pad = 12;
        const vw = (typeof window !== 'undefined' && window.innerWidth) ? window.innerWidth : 1024;
        const vh = (typeof window !== 'undefined' && window.innerHeight) ? window.innerHeight : 768;
        const pr = typeof popoverEl.getBoundingClientRect === 'function' ? popoverEl.getBoundingClientRect() : null;
        const popW = (pr && pr.width > 0) ? pr.width : 240;
        const popH = (pr && pr.height > 0) ? pr.height : 160;
        const spaceAbove = r.top - gap - pad;
        const spaceBelow = vh - r.bottom - gap - pad;
        const spaceLeft = r.left - gap - pad;
        const spaceRight = vw - r.right - gap - pad;
        let resolvedEdge = preferredEdge;
        if (preferredEdge === 'bottom' && spaceBelow < popH && spaceAbove > spaceBelow) {
          resolvedEdge = 'top';
        } else if (preferredEdge === 'top' && spaceAbove < popH && spaceBelow > spaceAbove) {
          resolvedEdge = 'bottom';
        } else if (preferredEdge === 'trailing' && spaceRight < popW && spaceLeft > spaceRight) {
          resolvedEdge = 'leading';
        } else if (preferredEdge === 'leading' && spaceLeft < popW && spaceRight > spaceLeft) {
          resolvedEdge = 'trailing';
        }
        popoverEl.dataset.resolvedEdge = resolvedEdge;
        let left = r.left;
        let top = r.bottom + gap;
        if (resolvedEdge === 'top') {
          top = r.top - popH - gap;
        } else if (resolvedEdge === 'trailing') {
          left = r.right + gap;
          top = r.top;
        } else if (resolvedEdge === 'leading') {
          left = r.left - popW - gap;
          top = r.top;
        }
        left = Math.min(Math.max(pad, left), Math.max(pad, vw - popW - pad));
        top = Math.min(Math.max(pad, top), Math.max(pad, vh - popH - pad));
        popoverEl.style.left = Math.round(left) + 'px';
        popoverEl.style.top = Math.round(top) + 'px';
      }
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
      if (slotKey === '$lists') {
        allApplied = false;
        continue;
      }
      if (slotKey === '$title') {
        const nextTitle = text(decodeCompactUiText(rawVal));
        updateValue(title, nextTitle, titleMotion, now);
        continue;
      }
      if (slotKey === '$selected_row') {
        sources.get(main)?.port.querySelectorAll('.du-row').forEach(markCurrent);
        continue;
      }
      if (slotKey === '$toast') {
        paintToast(rawVal ?? null);
        continue;
      }
      if (slotKey === '$focus') {
        applyFocus(rawVal ?? null);
        continue;
      }
      if (slotKey === '$scroll_to') {
        applyScrollTo(rawVal ?? null);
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
    paintNavStack(null);
    paintPopover(null);
    paintToast(null);
    paintSearch(null);
    lastFocusKey = null;
    lastScrollKey = null;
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
    if (e.key === 'Escape' && !e.isComposing && !e.defaultPrevented && !confirm.open) {
      if (!popoverEl.hidden) {
        e.preventDefault();
        press('dismiss_popover');
        return;
      }
      if (split()) {
        e.preventDefault();
        press('dismiss');
      }
    }
  });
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
    paintNavStack(screen.nav_stack ?? null);
    paintPopover(screen.popover ?? null);
    paintToast(screen.toast);
    applyFocus(screen.focus);
    applyScrollTo(screen.scroll_to);
  });
  return {
    command,
    setColorScheme,
    simulateHostVar,
    inspect: () => command({ cmd: 'inspect' }),
    destroy() {
      disposed = true;
      hostVarListeners.clear();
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
