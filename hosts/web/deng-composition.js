// Semantic section composition tree renderer.
// Keep each native control in its original keyed row cache. Container
// reflow changes only a CSS class, preserving focus, selection and IME.
export const paint = p => {
  if (!p) return '';
  const hex = n => '#' + n.toString(16).padStart(6, '0') +
    Math.round(p.opacity * 2.55).toString(16).padStart(2, '0');
  return 'light-dark(' + hex(p.light) + ',' + hex(p.dark) + ')';
};

export function renderComposition(list, tree, items, rows, ctx, motion, now) {
  const { node, text, control, symbol, checkmark, reconcile, getDarkMedia, revealChange, registerSlot } = ctx;
  const collapsible = [];
  function applyCollapse(el, below, width) {
    const scale = Math.max(1, parseFloat(getComputedStyle(document.documentElement).fontSize) / 16);
    el.classList.toggle('du-vertical', (width ?? (el.getBoundingClientRect().width || innerWidth)) < below * scale);
  }
  const gradientCss = g => {
    if (!g || !Array.isArray(g.stops) || g.stops.length < 2) return '';
    const stops = [...g.stops]
      .sort((a, b) => a.position - b.position)
      .map(s => paint(s.paint) + ' ' + s.position + '%')
      .join(', ');
    if (g.kind === 'radial') {
      return 'radial-gradient(circle at ' + g.cx + '% ' + g.cy + '%, ' + stops + ')';
    }
    return 'linear-gradient(' + g.angle + 'deg, ' + stops + ')';
  };

  function optionKey(e) {
    if (e.defaultPrevented || e.altKey || e.ctrlKey || e.metaKey || e.isComposing) return;
    const group = e.currentTarget.parentElement;
    const buttons = [...group.children];
    const rtl = getComputedStyle(group).direction === 'rtl';
    const delta = { ArrowLeft: rtl ? 1 : -1, ArrowRight: rtl ? -1 : 1, ArrowUp: -1, ArrowDown: 1 }[e.key];
    const i = buttons.indexOf(e.currentTarget);
    const target = e.key === 'Home' ? buttons[0] : e.key === 'End' ? buttons.at(-1)
      : delta && buttons[(i + delta + buttons.length) % buttons.length];
    if (!target) return;
    e.preventDefault();
    target.focus();
    target.click();
  }

  // Each label is passive. Bind one real button to each original target
  // and read live state on every render, including during confirmation.
  function paintControl(el, n) {
    const item = items[n.slot];
    const picker = item.kind === 'picker', toggle = item.kind === 'toggle';
    const source = item.button ?? item;
    const id = source.id;
    const route = rows[n.slot].el;
    const options = picker ? item.options : [source];
    const previous = new Map([...el.children].filter(c => c.dataset.duId === id &&
      c.dataset.kind === item.kind).map(c => [c.dataset.duOption, c]));
    if (picker) {
      el.setAttribute('role', 'radiogroup');
      el.setAttribute('aria-label', text(item.title));
      el.setAttribute('aria-orientation', n.control.vertical ? 'vertical' : 'horizontal');
    }
    const controls = options.map((option, i) => {
      const value = picker ? option.value : undefined;
      const title = text(option.label ?? option.title);
      const selected = picker ? value === item.selected : toggle ? item.checked : !!route?.hasAttribute('aria-current');
      const btn = route ?? previous.get(value) ?? control(id, '', value, 'du-custom-control');
      btn.dataset.kind = item.kind;
      if (item.button && !route) ctx.applyButtonStyle(btn, source, n.control.style);
      else btn.dataset.appearance = n.control.style;
      btn.classList.add('du-custom-control');
      btn.classList.toggle('du-selected', selected);
      btn.classList.toggle('du-danger-control', source.role === 'destructive' || source.tone === 'destructive');
      btn.setAttribute('aria-label', title);
      if (btn.localName === 'button') btn.disabled = !!source.disabled;
      if (toggle || picker) {
        btn.setAttribute('role', toggle ? 'switch' : 'radio');
        btn.setAttribute('aria-checked', String(selected));
      }
      if (toggle && registerSlot) {
        registerSlot(id, (rawVal) => {
          const checked = Boolean(rawVal);
          item.checked = checked;
          btn.classList.toggle('du-selected', checked);
          btn.setAttribute('aria-checked', String(checked));
          if (!n.children[i]) {
            const parts = [];
            if (source.icon) parts.push(symbol(source.icon));
            if (checked) parts.push(checkmark());
            parts.push(node('span', '', text(source.title)));
            reconcile(btn, parts);
          }
        });
      }
      if (picker) {
        btn.tabIndex = selected ? 0 : -1;
        btn.onkeydown = optionKey;
      }
      if (n.children[i]) {
        const label = visit(n.children[i], btn.firstElementChild);
        label.setAttribute('aria-hidden', 'true');
        reconcile(btn, [label]);
      } else {
        const parts = [];
        if (source.icon) parts.push(symbol(source.icon));
        if (selected) parts.push(checkmark());
        parts.push(node('span', '', title));
        reconcile(btn, parts);
      }
      return btn;
    });
    reconcile(el, controls);
  }

  function visit(n, old, basis = '0%') {
    const t = n.typography;
    const tag = t?.heading ? 'h' + t.heading : n.kind === 'text' ? 'p' : 'div';
    const kind = n.control ? items[n.slot].kind : n.kind;
    const reuse = old?.dataset.duNode === kind && old.localName === tag;
    const el = reuse ? old : node(tag, 'du-node');
    el.dataset.duNode = kind;
    if (n.kind === 'text' && !n.caption && items[n.slot]?.id) {
      el.dataset.duId = items[n.slot].id;
    } else if (!n.control) {
      delete el.dataset.duId;
    }
    if (n.elevation) el.dataset.elevation = String(n.elevation);
    else delete el.dataset.elevation;
    if (n.material) el.dataset.material = n.material;
    else delete el.dataset.material;
    if (n.kind === 'scroll') el.dataset.axis = n.axis || 'horizontal';
    else delete el.dataset.axis;
    el.classList.remove('du-text-gradient');
    const px = v => v ? v + 'px' : '';
    // Weighted rows can switch synchronously when the root font changes.
    // Above the breakpoint each child grows from zero. Below it each
    // starts at full width, forcing one child per flex line.
    const adaptive = n.kind === 'row' && n.below > 0;
    const wrapRow = adaptive && n.align === 'stretch' && n.children.every(c => c.weight > 0 && !c.width);
    Object.assign(el.style, {
      flex: n.weight ? n.weight + ' 1 ' + basis : '',
      flexWrap: wrapRow ? 'wrap' : '',
      width: px(n.width), height: px(n.height),
      paddingTop: px(n.pad_top), paddingBottom: px(n.pad_bottom),
      paddingInlineStart: px(n.pad_leading), paddingInlineEnd: px(n.pad_trailing),
      borderRadius: px(n.radius), overflow: n.radius && !['scroll', 'pager', 'refresh'].includes(n.kind) ? 'hidden' : '',
      backgroundImage: n.gradient ? gradientCss(n.gradient) : '',
      backgroundColor: n.gradient ? '' : paint(n.background),
      border: n.border ? '1px solid ' + paint(n.border) : '',
      columnGap: px(n.gap),
      rowGap: px(n.kind === 'wrap' ? n.run_gap : n.gap),
      alignItems: n.align, justifyItems: n.kind === 'overlay' ? n.align : '',
      justifySelf: n.weight ? "stretch" : "",
    });
    if (adaptive && !wrapRow) {
      if (+el.dataset.below !== n.below) {
        el.dataset.below = n.below;
        el.duResize?.disconnect();
        el.duResize = new ResizeObserver(([entry]) => applyCollapse(el, n.below, entry.contentRect.width));
        el.duResize.observe(el);
      }
      collapsible.push([el, n.below]);
    } else if (el.duResize) {
      el.duResize.disconnect();
      delete el.duResize;
      delete el.dataset.below;
      el.classList.remove('du-vertical');
    }
    if (n.control) {
      el.classList.toggle('du-options-vertical', n.control.vertical);
      paintControl(el, n);
    } else if (n.kind === 'item') {
      reconcile(el, [rows[n.slot].el]);
    } else if (t) {
      const value = text(n.caption ?? items[n.slot].title);
      if (el.textContent !== value) {
        el.textContent = value;
        if (reuse && revealChange) revealChange(el, motion, now);
      }
      if (n.kind === 'text' && !n.caption && items[n.slot]?.id && registerSlot) {
        const slotItem = items[n.slot];
        registerSlot(slotItem.id, (rawVal, decodeText, patchMotion, patchNow) => {
          const nextTitle = decodeText(rawVal);
          slotItem.title = nextTitle;
          const nextStr = text(nextTitle);
          if (el.textContent !== nextStr) {
            el.textContent = nextStr;
            if (revealChange) revealChange(el, patchMotion ?? motion, patchNow);
          }
        });
      }
      const textGrad = t.gradient ? gradientCss(t.gradient) : '';
      el.classList.toggle('du-text-gradient', Boolean(textGrad));
      Object.assign(el.style, {
        fontSize: t.size / 16 + 'rem', fontWeight: t.weight, lineHeight: t.line_height,
        letterSpacing: t.tracking / 16 + 'rem',
        color: textGrad ? '' : paint(t.color),
        backgroundImage: textGrad || (n.gradient ? gradientCss(n.gradient) : ''),
      });
    } else if (n.image) {
      // Bundlers may fingerprint local assets. Never pass remote URLs to
      // the local resolver and keep the serialized layout platform neutral.
      const resolve = path => path.startsWith('https://') ? path : ctx.resolveAsset?.(path) ?? path;
      const image = { ...n.image, src: resolve(n.image.src), dark: resolve(n.image.dark) };
      el.style.aspectRatio = image.ratio;
      if (!reuse) {
        const picture = node('picture'), dark = node('source'), img = node('img');
        dark.media = getDarkMedia();
        img.loading = 'lazy';
        img.addEventListener('load', () => {
          el.classList.remove('du-img-loading', 'du-img-error');
        });
        img.addEventListener('error', () => {
          el.classList.remove('du-img-loading');
          el.classList.add('du-img-error');
        });
        picture.append(dark, img);
        el.append(picture);
      }
      const [dark, img] = el.firstElementChild.children;
      if (dark.srcset !== image.dark) dark.srcset = image.dark;
      if (img.getAttribute('src') !== image.src) {
        el.classList.remove('du-img-error');
        el.classList.add('du-img-loading');
        img.src = image.src;
      } else if (!img.complete) {
        el.classList.add('du-img-loading');
      } else if (img.naturalWidth === 0) {
        el.classList.remove('du-img-loading');
        el.classList.add('du-img-error');
      } else {
        el.classList.remove('du-img-loading', 'du-img-error');
      }
      if (image.src.startsWith('https://')) img.referrerPolicy = 'no-referrer';
      else img.removeAttribute('referrerpolicy');
      img.alt = text(n.caption ?? items[n.slot].title);
      img.style.objectFit = image.fit;
    } else if (n.custom) {
      const fallbackText = text(n.caption ?? items[n.slot].title);
      el.dataset.duSlotId = n.custom.id;
      el.dataset.duSlice = n.custom.slice;
      el.style.aspectRatio = n.custom.ratio > 0 ? String(n.custom.ratio) : '';
      const handled = ctx.mountCustomSlot?.(el, n.custom, fallbackText);
      if (!handled) {
        const fb = node('span', 'du-custom-fallback', fallbackText);
        reconcile(el, [fb]);
      }
    } else {
      const childBasis = wrapRow
        ? `clamp(0px, (max(${n.below}px, ${n.below / 16}rem) - 100%) * 10000, 100%)`
        : '0%';
      reconcile(el, n.children.map((child, i) => visit(child, el.children[i], childBasis)));
    }
    if (n.gesture || el.duGestures) bindGestures(el, n.gesture, ctx.emitGesture);
    if (n.pager) bindPager(el, n.pager, ctx.activateContainer);
    if (n.refresh) bindRefresh(el, n.refresh, () => ctx.activateContainer(el, n.refresh.action));
    return el;
  }

  reconcile(list, [visit(tree, list.firstElementChild)]);
  for (const [el, below] of collapsible) applyCollapse(el, below);
}

function clampWithRubberBand(value, min, max, rubberBand) {
  if (value < min) return min + (value - min) * rubberBand;
  if (value > max) return max + (value - max) * rubberBand;
  return value;
}

export function evaluateGestureBindings(spec, delta, scale = 1, rotation = 0) {
  const out = { offsetX: 0, offsetY: 0, scale: 1, rotation: 0, opacity: 1 };
  if (Array.isArray(spec?.bindings) && spec.bindings.length > 0) {
    for (const b of spec.bindings) {
      let rawInput;
      if (b.source === 'Drag') {
        rawInput = b.property === 'OffsetY' ? delta.y : (spec.axis === 'vertical' ? delta.y : delta.x);
      } else if (b.source === 'Pinch') {
        rawInput = scale - 1;
      } else if (b.source === 'Rotate') {
        rawInput = rotation;
      } else {
        continue;
      }
      const base = (b.property === 'Scale' || b.property === 'Opacity') ? 1 : 0;
      const signedInput = (b.property === 'Opacity' && b.factor < 0) ? Math.abs(rawInput) : rawInput;
      const rawVal = base + signedInput * b.factor;
      const val = clampWithRubberBand(rawVal, b.min, b.max, b.rubber_band);
      if (b.property === 'OffsetX') out.offsetX = val;
      else if (b.property === 'OffsetY') out.offsetY = val;
      else if (b.property === 'Scale') out.scale = Math.max(0.0001, val);
      else if (b.property === 'Rotation') out.rotation = val;
      else if (b.property === 'Opacity') out.opacity = Math.min(1, Math.max(0, val));
    }
    return out;
  }
  if (spec?.preview) {
    out.offsetX = delta.x;
    out.offsetY = delta.y;
    out.scale = Math.max(0.0001, scale);
    out.rotation = rotation;
  }
  return out;
}

export function evaluateGestureSnap(spec, delta, velocity) {
  const snap = spec?.snap;
  if (!snap) return null;
  const useY = spec.axis === 'vertical' || (spec.axis === 'both' && Math.abs(delta.y) > Math.abs(delta.x));
  const primaryDelta = useY ? delta.y : delta.x;
  const primaryVelocity = useY ? velocity.y : velocity.x;
  const committed = Math.abs(primaryDelta) >= snap.threshold ||
    (snap.velocity_threshold > 0 && Math.abs(primaryVelocity) >= snap.velocity_threshold && primaryDelta * primaryVelocity >= 0);
  const direction = primaryDelta >= 0 ? 1 : -1;
  const targetOffset = committed ? direction * snap.commit_target : 0;
  return { committed, direction, targetOffset };
}

// Keep pointer capture and pending taps across keyed layout updates.
export function bindGestures(el, spec, emit) {
  const buttons = !!el.querySelector?.('button');
  const key = JSON.stringify([spec, buttons]);
  if (el.duGestures?.key === key) return;
  el.duGestures?.dispose();
  if (!spec) return;
  const has = k => spec.kinds.includes(k);
  const pan = has('Drag') || has('Swipe');
  const multi = has('Pinch') || has('Rotate');
  const hasBindings = Array.isArray(spec.bindings) && spec.bindings.length > 0;
  const hasLocal = hasBindings || !!spec.preview;
  const points = new Map();
  let mode, origin, base, lastAngle, rotation, dx, dy, scale;
  let vx = 0, vy = 0, prevX = 0, prevY = 0, prevTime = 0;
  let hold, pending, firstTap, childPress, pinching, rotating;
  const clickGuard = guardClicks(el);
  const distance = (a, b) => Math.hypot(b.clientX - a.clientX, b.clientY - a.clientY);
  const angle = (a, b) => Math.atan2(b.clientY - a.clientY, b.clientX - a.clientX);
  const applyTransform = (t, animate = false) => {
    if (!hasLocal) return;
    if (animate && spec.snap) {
      el.style.transition = 'translate 240ms cubic-bezier(0.22, 1, 0.36, 1), scale 240ms cubic-bezier(0.22, 1, 0.36, 1), rotate 240ms cubic-bezier(0.22, 1, 0.36, 1), opacity 240ms ease-out';
    } else if (el.style.transition) {
      el.style.transition = '';
    }
    if (t.offsetX === 0 && t.offsetY === 0) el.style.translate = '';
    else el.style.translate = t.offsetX + 'px ' + t.offsetY + 'px';
    el.style.scale = t.scale === 1 ? '' : String(t.scale);
    el.style.rotate = t.rotation === 0 ? '' : t.rotation + 'rad';
    if (hasBindings || t.opacity !== 1) el.style.opacity = t.opacity === 1 ? '' : String(t.opacity);
  };
  const send = (kind, phase = 'Ended', decision = null) => {
    if (hasLocal && (hasBindings || has(kind))) {
      const reset = phase === 'Ended' || phase === 'Cancelled';
      if (reset) {
        const target = { offsetX: 0, offsetY: 0, scale: 1, rotation: 0, opacity: 1 };
        if (decision?.committed) {
          if (spec.axis === 'vertical') target.offsetY = decision.targetOffset;
          else target.offsetX = decision.targetOffset;
        }
        applyTransform(target, true);
      } else {
        applyTransform(evaluateGestureBindings(spec, { x: dx, y: dy }, scale, rotation), false);
      }
    }
    const allowDispatch = !spec.snap || spec.live || (kind !== 'Drag' && kind !== 'Swipe') || Boolean(decision?.committed);
    if (!allowDispatch || !has(kind) || (!spec.live && phase !== 'Ended') || !el.isConnected) return;
    const move = kind === 'Drag' || kind === 'Swipe';
    emit({ id: spec.id, kind, phase, dx: move ? dx : 0, dy: move ? dy : 0,
      scale: kind === 'Pinch' ? scale : 1, rotation: kind === 'Rotate' ? rotation : 0 });
  };
  function tap(e) {
    if (!has('DoubleTap')) return send('Tap');
    if (pending) {
      clearTimeout(pending);
      pending = null;
      if (distance(firstTap, e) <= 32) return send('DoubleTap');
      send('Tap');
    }
    firstTap = e;
    pending = setTimeout(() => { pending = null; send('Tap'); }, 300);
  }
  function finish(phase) {
    clearTimeout(hold);
    const previous = mode;
    mode = 'done';
    if (previous === 'drag') {
      const decision = phase === 'Ended' ? evaluateGestureSnap(spec, { x: dx, y: dy }, { x: vx, y: vy }) : null;
      send('Drag', phase, decision);
      if (phase === 'Ended' && Math.max(Math.abs(dx), Math.abs(dy)) >= 48) send('Swipe', 'Ended', decision);
    } else if (previous === 'transform') {
      if (pinching) send('Pinch', phase);
      if (rotating) send('Rotate', phase);
    }
  }
  function down(e) {
    if (e.button !== 0) return;
    const child = e.target.closest?.('button');
    if (!child) el.setPointerCapture(e.pointerId);
    else child.setPointerCapture(e.pointerId);
    points.set(e.pointerId, e);
    if (points.size === 1) {
      origin = e;
      childPress = !!child;
      dx = dy = rotation = 0;
      vx = vy = prevX = prevY = 0;
      prevTime = e.timeStamp ?? 0;
      scale = 1;
      mode = 'press';
      if (!childPress && has('LongPress')) hold = setTimeout(() => {
        mode = 'done';
        send('LongPress');
      }, 500);
    } else {
      clickGuard.block();
      const canTransform = mode !== 'done' && multi && points.size === 2;
      finish('Cancelled');
      if (canTransform) {
        mode = 'transform';
        base = Math.max(1, distance(...points.values()));
        lastAngle = angle(...points.values());
        pinching = rotating = false;
      }
    }
  }
  function move(e, final = false) {
    if (!points.has(e.pointerId) || mode === 'done') return;
    points.set(e.pointerId, e);
    if (mode === 'transform') {
      scale = Math.max(1, distance(...points.values())) / base;
      const next = angle(...points.values());
      const diff = next - lastAngle;
      rotation += Math.atan2(Math.sin(diff), Math.cos(diff));
      lastAngle = next;
      if (!pinching && Math.abs(scale - 1) >= 0.05) {
        pinching = true;
        send('Pinch', 'Started');
      }
      if (!rotating && Math.abs(rotation) >= 0.1) {
        rotating = true;
        send('Rotate', 'Started');
      }
      if (!final && pinching) send('Pinch', 'Changed');
      if (!final && rotating) send('Rotate', 'Changed');
      return;
    }
    dx = e.clientX - origin.clientX;
    dy = e.clientY - origin.clientY;
    const now = e.timeStamp ?? prevTime;
    const dt = now - prevTime;
    if (dt > 0) {
      vx = ((dx - prevX) / dt) * 1000;
      vy = ((dy - prevY) / dt) * 1000;
      prevX = dx;
      prevY = dy;
      prevTime = now;
    }
    if (mode === 'press' && Math.hypot(dx, dy) >= 8) {
      clearTimeout(hold);
      clickGuard.block();
      const axis = Math.abs(dx) >= Math.abs(dy) ? 'horizontal' : 'vertical';
      if (!pan || (spec.axis !== 'both' && axis !== spec.axis)) {
        mode = 'done';
        return;
      }
      mode = 'drag';
      send('Drag', 'Started');
    }
    if (mode === 'drag' && !final) send('Drag', 'Changed');
  }
  function up(e) {
    if (!points.has(e.pointerId)) return;
    move(e, true);
    points.delete(e.pointerId);
    const tapped = mode === 'press' && !childPress;
    finish('Ended');
    if (tapped) tap(e);
  }
  function cancel(e) {
    if (points.delete(e.pointerId)) finish('Cancelled');
  }
  const prevent = e => e.preventDefault();
  const handlers = { pointerdown: down, pointermove: move, pointerup: up,
    pointercancel: cancel, lostpointercapture: cancel, dragstart: prevent };
  if (has('Tap')) {
    el.setAttribute('role', buttons ? 'group' : 'button');
    el.tabIndex = 0;
    handlers.keydown = e => {
      if (e.target === el && (e.key === 'Enter' || e.key === ' ')) {
        e.preventDefault();
        if (!e.repeat) send('Tap');
      }
    };
    handlers.click = e => { if (e.target === el && e.detail === 0) send('Tap'); };
  }
  if (has('LongPress')) handlers.contextmenu = prevent;
  el.style.touchAction = pan ? ({ horizontal: 'pan-y', vertical: 'pan-x', both: 'none' })[spec.axis]
    : multi ? 'pan-x pan-y' : 'manipulation';
  el.style.userSelect = 'none';
  for (const [name, fn] of Object.entries(handlers)) el.addEventListener(name, fn);
  el.duGestures = { key, horizontal: pan && spec.axis !== "vertical", vertical: pan && spec.axis !== "horizontal", dispose() {
    clickGuard.dispose();
    for (const [name, fn] of Object.entries(handlers)) el.removeEventListener(name, fn);
    clearTimeout(pending);
    if (has('Tap')) {
      el.removeAttribute('role');
      el.removeAttribute('tabindex');
    }
    points.clear();
    el.style.touchAction = el.style.userSelect = '';
    delete el.duGestures;
    finish('Cancelled');
  }};
}

// A button retains pointer capture until release. Cancel the subsequent
// synthetic click only for a drag, never the next press or keyboard action.
function guardClicks(el) {
  let suppress = false;
  function reset() { suppress = false; }
  function click(e) {
    if (!suppress || !e.detail) return;
    reset();
    e.preventDefault();
    e.stopImmediatePropagation();
  }
  el.addEventListener('pointerdown', reset, true);
  el.addEventListener('click', click, true);
  return {
    block() { suppress = true; },
    dispose() {
      el.removeEventListener('pointerdown', reset, true);
      el.removeEventListener('click', click, true);
    },
  };
}

function bindPager(el, spec, activate) {
  if (el.duPager) return el.duPager.update(spec);
  el.tabIndex = 0;
  el.setAttribute('role', 'group');
  let index, timer, mouse;
  const guard = guardClicks(el);
  const direction = () => getComputedStyle(el).direction === 'rtl' ? -1 : 1;
  function show(i) {
    index = Math.max(0, Math.min(i, spec.actions.length - 1));
    el.scrollLeft = direction() * index * el.clientWidth;
    Array.from(el.children).forEach((page, k) => { page.inert = k !== index; });
  }
  function settle(i) {
    if (!el.isConnected) return;
    const previous = index;
    show(i);
    if (index !== previous) activate(el, spec.actions[index]);
  }
  function end() {
    clearTimeout(timer);
    if (!mouse && el.clientWidth) settle(Math.round(Math.abs(el.scrollLeft) / el.clientWidth));
  }
  el.addEventListener('scrollend', end);
  if (!('onscrollend' in el)) el.addEventListener('scroll', () => {
    clearTimeout(timer);
    timer = setTimeout(end, 150);
  });
  el.addEventListener('keydown', e => {
    if (e.target !== el || !['ArrowLeft', 'ArrowRight'].includes(e.key)) return;
    e.preventDefault();
    settle(index + direction() * (e.key === 'ArrowLeft' ? -1 : 1));
  });
  // Touch and trackpad scrolling use the browser's native snap physics.
  el.addEventListener('pointerdown', e => {
    if (e.pointerType !== 'mouse' || e.button !== 0) return;
    for (let n = e.target; n && n !== el; n = n.parentElement) {
      if (n.duPager || n.duGestures?.horizontal || n.matches('input,textarea,select,[data-axis=horizontal],.du-graphic')) return;
    }
    mouse = { id: e.pointerId, x: e.clientX, y: e.clientY, start: el.scrollLeft };
  });
  el.addEventListener('pointermove', e => {
    if (!mouse || mouse.id !== e.pointerId) return;
    const dx = e.clientX - mouse.x;
    if (!mouse.active) {
      if (Math.abs(e.clientY - mouse.y) > Math.max(8, Math.abs(dx))) { mouse = null; return; }
      if (Math.abs(dx) < 8) return;
      mouse.active = true;
      guard.block();
      el.setPointerCapture(e.pointerId);
      el.style.scrollSnapType = 'none';
    }
    el.scrollLeft = mouse.start - dx;
  });
  function release(e) {
    if (!mouse || mouse.id !== e.pointerId) return;
    const active = mouse.active;
    const dx = mouse.x - e.clientX;
    mouse = null;
    el.style.scrollSnapType = '';
    if (active) settle(index + (e.type === 'pointerup' && Math.abs(dx) >= el.clientWidth / 4
      ? Math.sign(dx) * direction() : 0));
  }
  el.addEventListener('pointerup', release);
  el.addEventListener('pointercancel', release);
  el.addEventListener('lostpointercapture', e => { if (e.target === el) release(e); });
  el.addEventListener('dragstart', e => { if (mouse) e.preventDefault(); });
  el.duPager = { update(next) {
    const changed = index == null || spec.id !== next.id || spec.selected !== next.selected ||
      spec.actions.length !== next.actions.length;
    spec = next;
    el.dataset.duPager = spec.id;
    if (changed) {
      mouse = null;
      el.style.scrollSnapType = '';
      index = spec.selected;
      // The first render builds the subtree before inserting it into the list.
      queueMicrotask(() => { if (el.isConnected) show(index); });
    }
    Array.from(el.children).forEach((page, k) => { page.inert = k !== index; });
  }};
  el.duPager.update(spec);
}

// A local refresh viewport owns the pull even if the whole page can refresh.
// Wait for a downward axis lock before preventing the native scroll.
export function bindRefresh(el, spec, refresh, root = false) {
  if (el.duPull) return el.duPull.update(spec, refresh);
  if (!spec) return;
  let origin, distance = 0;
  function reset() {
    origin = null;
    distance = 0;
    delete el.dataset.duPull;
    el.style.removeProperty('--du-pull');
  }
  function top(target) {
    for (let n = target; n; n = n.parentElement) {
      if (n !== el && n.duPull) return false;
      if (n.scrollTop > 0) return false;
      if (n === el) return !root || el.scrollHeight > el.clientHeight || window.scrollY <= 0;
    }
    return false;
  }
  function start(e) {
    reset();
    if (spec.refreshing || e.touches.length !== 1 || !top(e.target)) return;
    if (e.target.closest('input,textarea,select,.du-graphic')) return;
    for (let n = e.target; n && n !== el; n = n.parentElement) {
      if (n.duGestures?.vertical) return;
    }
    origin = e.touches[0];
  }
  function move(e) {
    if (!origin) return;
    if (e.touches.length !== 1 || !e.cancelable || !top(e.target)) return reset();
    const dy = e.touches[0].clientY - origin.clientY;
    const dx = e.touches[0].clientX - origin.clientX;
    if (!distance && Math.max(Math.abs(dx), Math.abs(dy)) < 5) return;
    if (!distance && dy <= Math.abs(dx)) return reset();
    e.preventDefault();
    distance = Math.max(0, dy);
    el.dataset.duPull = distance >= 64 ? 'ready' : 'pull';
    el.style.setProperty('--du-pull', Math.min(48, distance / 2) + 'px');
  }
  function end(e) {
    const ready = distance >= 64 && !spec.refreshing && top(e.target);
    reset();
    if (ready) refresh();
  }
  el.addEventListener('touchstart', start, { passive: true });
  el.addEventListener('touchmove', move, { passive: false });
  el.addEventListener('touchend', end);
  el.addEventListener('touchcancel', reset);
  el.duPull = { update(next, callback) {
    if (!next || next.id !== spec.id || next.refreshing) reset();
    if (!next) {
      el.removeEventListener('touchstart', start);
      el.removeEventListener('touchmove', move);
      el.removeEventListener('touchend', end);
      el.removeEventListener('touchcancel', reset);
      delete el.duPull;
      delete el.dataset.duRefresh;
      el.removeAttribute('aria-busy');
      return;
    }
    spec = next;
    refresh = callback;
    el.dataset.duRefresh = next.id ?? '$refresh';
    el.setAttribute('aria-busy', String(next.refreshing));
  }};
  el.duPull.update(spec, refresh);
}
