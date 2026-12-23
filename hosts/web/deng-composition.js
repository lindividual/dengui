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
    delete el.dataset.elevation;
    delete el.dataset.material;
    if (n.kind === 'scroll') {
      el.dataset.axis = n.axis || 'horizontal';
      if (n.snap) {
        el.dataset.snap = n.snap;
        el.style.scrollSnapType = `${n.axis === 'vertical' ? 'y' : 'x'} mandatory`;
      } else {
        delete el.dataset.snap;
        el.style.scrollSnapType = '';
      }
    } else {
      delete el.dataset.axis;
      delete el.dataset.snap;
      el.style.scrollSnapType = '';
    }
    el.classList.remove('du-text-gradient');
    const px = v => v ? v + 'px' : '';
    const hasExplicitWidth = node => Array.isArray(node.modifiers) && node.modifiers.some(m => m.kind === 'size' && m.width > 0);
    // Weighted rows can switch synchronously when the root font changes.
    // Above the breakpoint each child grows from zero. Below it each
    // starts at full width, forcing one child per flex line.
    const adaptive = n.kind === 'row' && n.below > 0;
    const wrapRow = adaptive && n.align === 'stretch' && n.children.every(c => c.weight > 0 && !hasExplicitWidth(c));
    Object.assign(el.style, {
      flex: n.weight ? n.weight + ' 1 ' + basis : '',
      flexWrap: wrapRow ? 'wrap' : '',
      width: '', height: '',
      paddingTop: '', paddingBottom: '',
      paddingInlineStart: '', paddingInlineEnd: '',
      borderRadius: '', overflow: '',
      backgroundImage: '', backgroundColor: '', border: '',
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
        backgroundImage: textGrad,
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
      if (n.kind === 'scroll') {
        const inner = el.firstElementChild;
        const snapTargets = inner && inner.children && inner.children.length > 0 ? Array.from(inner.children) : (inner ? [inner] : []);
        for (const t of snapTargets) {
          if (t && t.style) {
            t.style.scrollSnapAlign = n.snap ? 'start' : '';
            t.style.scrollSnapStop = n.snap === 'page' ? 'always' : '';
          }
        }
      }
    }
    if (n.gesture || el.duGestures) bindGestures(el, n.gesture, ctx.emitGesture);
    if (n.pager) bindPager(el, n.pager, ctx.activateContainer);
    if (n.refresh) bindRefresh(el, n.refresh, () => ctx.activateContainer(el, n.refresh.action));
    applyModifiers(el, n.modifiers, ctx.activateContainer, ctx.renderShaderEffect, ctx.subscribeHostVarOverride);
    return el;
  }

  function applyModifiers(el, modifiers, activateContainer, renderShaderEffect, subscribeHostVarOverride) {
    if (el.duTapCleanup) {
      el.duTapCleanup();
      delete el.duTapCleanup;
    }
    if (el.duContextMenuCleanup) {
      el.duContextMenuCleanup();
      delete el.duContextMenuCleanup;
    }
    if (el.duSwipeCleanup) {
      el.duSwipeCleanup();
      delete el.duSwipeCleanup;
    }
    if (el.duDragCleanup) {
      el.duDragCleanup();
      delete el.duDragCleanup;
    }
    if (el.duDropCleanup) {
      el.duDropCleanup();
      delete el.duDropCleanup;
    }
    if (el.duHostBindCleanup) {
      el.duHostBindCleanup();
      delete el.duHostBindCleanup;
    }
    if (el.duEffectCleanup) {
      el.duEffectCleanup();
      delete el.duEffectCleanup;
    }
    if (el.duHoverCleanup) {
      el.duHoverCleanup();
      delete el.duHoverCleanup;
    }
    if (el.duA11yCleanup) {
      el.duA11yCleanup();
      delete el.duA11yCleanup;
    }
    el.draggable = false;
    el.style.minWidth = '';
    el.style.minHeight = '';
    el.style.maxWidth = '';
    el.style.maxHeight = '';
    el.style.opacity = '';
    el.style.transform = '';
    el.style.filter = '';
    el.style.boxShadow = '';
    el.style.cursor = '';
    el.style.transition = '';
    el.style.viewTransitionName = '';
    delete el.dataset.duMatchedId;
    delete el.dataset.duMatchedGroup;
    delete el.dataset.duContextMenu;
    delete el.dataset.duSwipeLeading;
    delete el.dataset.duSwipeTrailing;
    delete el.dataset.duDraggable;
    delete el.dataset.duDragType;
    delete el.dataset.duDropTarget;
    delete el.dataset.duAccepts;
    delete el.dataset.duHostBind;
    delete el.dataset.duEffect;
    delete el.dataset.duSafeArea;
    delete el.dataset.duHoverStyle;
    delete el.dataset.duA11yRole;
    el.classList.remove('du-drop-over');
    if (!Array.isArray(modifiers) || modifiers.length === 0) return;
    const cssEasing = (m) => {
      switch (m.curve) {
        case 'linear': return { dur: m.ms ?? 220, easing: 'linear' };
        case 'ease_in': return { dur: m.ms ?? 220, easing: 'ease-in' };
        case 'ease_out': return { dur: m.ms ?? 220, easing: 'ease-out' };
        case 'ease_in_out': return { dur: m.ms ?? 220, easing: 'ease-in-out' };
        case 'spring': {
          const k = m.stiffness ?? 300;
          const dur = Math.round(Math.min(800, Math.max(180, (1000 * 2 * Math.PI) / Math.sqrt(k))));
          return { dur, easing: 'cubic-bezier(0.22, 1, 0.36, 1)' };
        }
        default: return { dur: 220, easing: 'ease-out' };
      }
    };
    const transforms = [];
    for (const m of modifiers) {
      switch (m.kind) {
        case 'padding':
          if (m.top != null) el.style.paddingTop = m.top + 'px';
          if (m.bottom != null) el.style.paddingBottom = m.bottom + 'px';
          if (m.leading != null) el.style.paddingInlineStart = m.leading + 'px';
          if (m.trailing != null) el.style.paddingInlineEnd = m.trailing + 'px';
          break;
        case 'background':
          el.style.backgroundImage = '';
          el.style.backgroundColor = paint(m.paint);
          break;
        case 'gradient':
          if (m.gradient) {
            el.style.backgroundColor = '';
            el.style.backgroundImage = gradientCss(m.gradient);
          }
          break;
        case 'material':
          if (m.material) el.dataset.material = m.material;
          break;
        case 'border':
          el.style.border = `${m.width ?? 1}px solid ${paint(m.paint)}`;
          if (m.radius != null && m.radius > 0) el.style.borderRadius = m.radius + 'px';
          break;
        case 'clip_rounded':
          if (m.radius != null) {
            el.style.borderRadius = m.radius + 'px';
            if (!['scroll', 'pager', 'refresh'].includes(el.dataset.duNode)) el.style.overflow = 'hidden';
          }
          break;
        case 'clip_circle':
          el.style.borderRadius = '9999px';
          el.style.overflow = 'hidden';
          break;
        case 'shadow': {
          const e = m.elevation ?? 0;
          if (e > 0) {
            el.dataset.elevation = String(e);
            el.style.boxShadow = `0 ${e * 2}px ${e * 6}px rgba(0, 0, 0, ${0.08 + e * 0.05})`;
          }
          break;
        }
        case 'size':
          if (m.width != null) el.style.width = m.width + 'px';
          if (m.height != null) el.style.height = m.height + 'px';
          break;
        case 'min_size':
          if (m.width != null) el.style.minWidth = m.width + 'px';
          if (m.height != null) el.style.minHeight = m.height + 'px';
          break;
        case 'max_size':
          if (m.width != null) el.style.maxWidth = m.width + 'px';
          if (m.height != null) el.style.maxHeight = m.height + 'px';
          break;
        case 'aspect_ratio':
          if (m.ratio != null) el.style.aspectRatio = String(m.ratio);
          break;
        case 'opacity':
          if (m.alpha != null) el.style.opacity = String(m.alpha);
          break;
        case 'offset':
          transforms.push(`translate(${m.x ?? 0}px, ${m.y ?? 0}px)`);
          break;
        case 'scale':
          if (m.factor != null) transforms.push(`scale(${m.factor})`);
          break;
        case 'rotation':
          if (m.degrees != null) transforms.push(`rotate(${m.degrees}deg)`);
          break;
        case 'on_tap':
          if (m.id && m.action) {
            el.dataset.duId = m.id;
            el.setAttribute('role', 'button');
            el.tabIndex = 0;
            el.style.cursor = 'pointer';
            const onClick = e => {
              e.stopPropagation();
              activateContainer(el, m.action);
            };
            const onKeyDown = e => {
              if (e.key === 'Enter' || e.key === ' ') {
                e.preventDefault();
                e.stopPropagation();
                activateContainer(el, m.action);
              }
            };
            el.addEventListener('click', onClick);
            el.addEventListener('keydown', onKeyDown);
            el.duTapCleanup = () => {
              el.removeEventListener('click', onClick);
              el.removeEventListener('keydown', onKeyDown);
              el.removeAttribute('role');
              el.removeAttribute('tabindex');
            };
          }
          break;
        case 'context_menu':
          if (Array.isArray(m.actions) && m.actions.length > 0) {
            el.dataset.duContextMenu = m.actions.map(b => b.id).join(',');
            let activeMenu = null;
            const closeMenu = () => {
              if (activeMenu) {
                activeMenu.remove();
                activeMenu = null;
              }
              document.removeEventListener('click', closeMenu);
              document.removeEventListener('keydown', onEsc);
            };
            const onEsc = e => { if (e.key === 'Escape') closeMenu(); };
            const onContextMenu = e => {
              e.preventDefault();
              e.stopPropagation();
              closeMenu();
              const menu = node('div', 'du-context-menu');
              menu.setAttribute('role', 'menu');
              menu.style.position = 'fixed';
              menu.style.left = (e.clientX ?? 0) + 'px';
              menu.style.top = (e.clientY ?? 0) + 'px';
              menu.style.zIndex = '9999';
              for (const btn of m.actions) {
                const item = node('button', 'du-context-menu-item', text(btn.label));
                item.type = 'button';
                item.setAttribute('role', 'menuitem');
                item.dataset.duId = btn.id;
                if (btn.disabled) item.disabled = true;
                if (btn.role === 'destructive') item.classList.add('du-danger-control');
                item.addEventListener('click', ev => {
                  ev.stopPropagation();
                  closeMenu();
                  if (!btn.disabled && btn.action) activateContainer(el, btn.action);
                });
                menu.append(item);
              }
              document.body?.append(menu);
              const rect = typeof menu.getBoundingClientRect === 'function' ? menu.getBoundingClientRect() : null;
              const menuW = rect && rect.width > 0 ? rect.width : 180;
              const menuH = rect && rect.height > 0 ? rect.height : m.actions.length * 38 + 12;
              const vw = (typeof window !== 'undefined' && window.innerWidth) ? window.innerWidth : 1024;
              const vh = (typeof window !== 'undefined' && window.innerHeight) ? window.innerHeight : 768;
              const placed = clampContextMenuPosition(e.clientX ?? 0, e.clientY ?? 0, menuW, menuH, vw, vh);
              menu.style.left = placed.x + 'px';
              menu.style.top = placed.y + 'px';
              activeMenu = menu;
              document.addEventListener('click', closeMenu);
              document.addEventListener('keydown', onEsc);
            };
            el.addEventListener('contextmenu', onContextMenu);
            el.duContextMenuCleanup = () => {
              closeMenu();
              el.removeEventListener('contextmenu', onContextMenu);
            };
          }
          break;
        case 'swipe_actions': {
          const leading = Array.isArray(m.leading_actions) ? m.leading_actions : [];
          const trailing = Array.isArray(m.trailing_actions) ? m.trailing_actions : [];
          if (leading.length > 0 || trailing.length > 0) {
            if (leading.length > 0) el.dataset.duSwipeLeading = leading.map(b => b.id).join(',');
            if (trailing.length > 0) el.dataset.duSwipeTrailing = trailing.map(b => b.id).join(',');
            let startX = null;
            let startY = null;
            let swiping = false;
            let activeOffset = 0;
            let tray = null;
            const snapDuration = '220ms cubic-bezier(0.22, 1, 0.36, 1)';
            const setOffset = (px, animate = false) => {
              activeOffset = px;
              el.style.transition = animate ? `translate ${snapDuration}` : '';
              el.style.translate = px === 0 ? '' : `${px}px 0`;
            };
            const closeTray = (animate = true) => {
              setOffset(0, animate);
              if (tray) {
                tray.remove();
                tray = null;
              }
            };
            const showTray = (buttons, edge) => {
              if (tray) {
                tray.remove();
                tray = null;
              }
              if (!buttons.length) {
                setOffset(0, true);
                return;
              }
              tray = node('div', 'du-swipe-tray du-swipe-' + edge);
              tray.setAttribute('role', 'toolbar');
              for (const btn of buttons) {
                const b = node('button', 'du-swipe-action', text(btn.label));
                b.type = 'button';
                b.dataset.duId = btn.id;
                if (btn.disabled) b.disabled = true;
                if (btn.role === 'destructive') b.classList.add('du-danger-control');
                b.addEventListener('click', ev => {
                  ev.stopPropagation();
                  closeTray(true);
                  if (!btn.disabled && btn.action) activateContainer(el, btn.action);
                });
                tray.append(b);
              }
              el.append(tray);
              setOffset(edge === 'leading' ? 12 : -12, true);
            };
            const onDown = e => {
              if (e.button != null && e.button !== 0) return;
              startX = e.clientX;
              startY = e.clientY;
              swiping = false;
            };
            const onMove = e => {
              if (startX == null) return;
              const dx = e.clientX - startX;
              const dy = (e.clientY ?? startY) - startY;
              if (!swiping) {
                if (Math.abs(dx) < 8) return;
                if (Math.abs(dy) > Math.abs(dx)) {
                  startX = null;
                  return;
                }
                swiping = true;
              }
              const maxPos = leading.length > 0 ? 120 : 0;
              const minNeg = trailing.length > 0 ? -120 : 0;
              const clamped = clampWithRubberBand(dx, minNeg, maxPos, 0.28);
              setOffset(Math.round(clamped), false);
            };
            const onUp = e => {
              if (startX == null) return;
              const dx = e.clientX - startX;
              startX = null;
              startY = null;
              swiping = false;
              if (dx >= 48 && leading.length > 0) showTray(leading, 'leading');
              else if (dx <= -48 && trailing.length > 0) showTray(trailing, 'trailing');
              else if (Math.abs(dx) < 12) closeTray(true);
              else setOffset(0, true);
            };
            const onCancel = () => {
              startX = null;
              startY = null;
              swiping = false;
              if (activeOffset !== 0 && !tray) setOffset(0, true);
            };
            el.addEventListener('pointerdown', onDown);
            el.addEventListener('pointermove', onMove);
            el.addEventListener('pointerup', onUp);
            el.addEventListener('pointercancel', onCancel);
            el.duSwipeCleanup = () => {
              closeTray(false);
              el.removeEventListener('pointerdown', onDown);
              el.removeEventListener('pointermove', onMove);
              el.removeEventListener('pointerup', onUp);
              el.removeEventListener('pointercancel', onCancel);
            };
          }
          break;
        }
        case 'animate': {
          const { dur, easing } = cssEasing(m);
          el.style.transition = `all ${dur}ms ${easing}`;
          break;
        }
        case 'transition': {
          el.dataset.duTransition = '1';
          if (!el.duTransitionPlayed && typeof el.animate === 'function') {
            el.duTransitionPlayed = true;
            const { dur, easing } = cssEasing(m);
            const from = {};
            const to = {};
            if (m.fade !== false) {
              from.opacity = 0;
              to.opacity = 1;
            }
            const tParts = [];
            if ((m.x ?? 0) !== 0 || (m.y ?? 0) !== 0) {
              tParts.push(`translate(${m.x ?? 0}px, ${m.y ?? 0}px)`);
            }
            if (m.factor != null && Math.abs(m.factor - 1) > 0.001) {
              tParts.push(`scale(${m.factor})`);
            }
            if (tParts.length > 0) {
              from.transform = tParts.join(' ');
              to.transform = 'none';
            }
            if (Object.keys(from).length > 0) {
              try {
                el.animate([from, to], { duration: dur, easing, fill: 'both' });
              } catch (_) {}
            }
          }
          break;
        }
        case 'matched_id':
          if (m.id) {
            const grp = m.group || 'default';
            el.dataset.duMatchedId = m.id;
            el.dataset.duMatchedGroup = grp;
            el.style.viewTransitionName = `${grp}-${m.id}`.replace(/[^a-zA-Z0-9_-]/g, '-');
          }
          break;
        case 'draggable':
          if (m.id && m.drag_type != null && m.payload != null) {
            el.draggable = true;
            el.dataset.duId = m.id;
            el.dataset.duDraggable = m.id;
            el.dataset.duDragType = m.drag_type;
            const onDragStart = e => {
              e.stopPropagation();
              const wire = JSON.stringify({
                source_id: m.id,
                drag_type: m.drag_type,
                payload: String(m.payload),
              });
              try {
                e.dataTransfer?.setData('application/x-dengui-drag', wire);
                e.dataTransfer?.setData('text/plain', `dengui:${m.drag_type}:${m.id}:${m.payload}`);
                if (e.dataTransfer) e.dataTransfer.effectAllowed = 'move';
              } catch (_) {}
            };
            el.addEventListener('dragstart', onDragStart);
            el.duDragCleanup = () => {
              el.removeEventListener('dragstart', onDragStart);
              el.draggable = false;
            };
          }
          break;
        case 'drop_target':
          if (m.id && Array.isArray(m.accepts) && m.accepts.length > 0) {
            el.dataset.duId = m.id;
            el.dataset.duDropTarget = m.id;
            el.dataset.duAccepts = m.accepts.join(',');
            const parseTransfer = dt => {
              if (!dt) return null;
              const rawJson = dt.getData?.('application/x-dengui-drag');
              if (rawJson) {
                try {
                  const parsed = JSON.parse(rawJson);
                  if (parsed && typeof parsed.drag_type === 'string' && typeof parsed.payload === 'string') {
                    return parsed;
                  }
                } catch (_) {}
              }
              const rawText = dt.getData?.('text/plain');
              if (typeof rawText === 'string' && rawText.startsWith('dengui:')) {
                const rest = rawText.slice(7);
                const first = rest.indexOf(':');
                if (first > 0) {
                  const drag_type = rest.slice(0, first);
                  const tail = rest.slice(first + 1);
                  const second = tail.indexOf(':');
                  if (second > 0) {
                    return {
                      drag_type,
                      source_id: tail.slice(0, second),
                      payload: tail.slice(second + 1),
                    };
                  }
                }
              }
              return null;
            };
            const onDragOver = e => {
              e.preventDefault();
              if (e.dataTransfer) e.dataTransfer.dropEffect = 'move';
              el.classList.add('du-drop-over');
            };
            const onDragLeave = () => {
              el.classList.remove('du-drop-over');
            };
            const onDrop = e => {
              e.preventDefault();
              e.stopPropagation();
              el.classList.remove('du-drop-over');
              const info = parseTransfer(e.dataTransfer);
              if (!info || !m.accepts.includes(info.drag_type)) return;
              if (m.action) {
                activateContainer(el, m.action);
              } else {
                const value = { drag_type: info.drag_type, payload: info.payload };
                if (info.source_id) value.source_id = info.source_id;
                activateContainer(el, {
                  event_json: { $dengui_input: { id: m.id, kind: 'drop', value } },
                });
              }
            };
            el.addEventListener('dragover', onDragOver);
            el.addEventListener('dragleave', onDragLeave);
            el.addEventListener('drop', onDrop);
            el.duDropCleanup = () => {
              el.removeEventListener('dragover', onDragOver);
              el.removeEventListener('dragleave', onDragLeave);
              el.removeEventListener('drop', onDrop);
              el.classList.remove('du-drop-over');
            };
          }
          break;
        case 'host_bind':
          if (Array.isArray(m.bindings) && m.bindings.length > 0) {
            el.dataset.duHostBind = m.bindings.map(b => b.target).join(',');
            const boundTargets = new Set(m.bindings.map(b => b.target));
            const baseTransforms = transforms.slice();
            const applyEvaluated = (vars) => {
              const res = evaluateHostBindings(m.bindings, vars);
              const parts = baseTransforms.slice();
              if (res.offsetX !== 0 || res.offsetY !== 0) parts.push(`translate(${res.offsetX}px, ${res.offsetY}px)`);
              if (res.scale !== 1) parts.push(`scale(${res.scale})`);
              if (res.rotation !== 0) parts.push(`rotate(${res.rotation}deg)`);
              if (boundTargets.has('offset_x') || boundTargets.has('offset_y') || boundTargets.has('scale') || boundTargets.has('rotation')) {
                el.style.transform = parts.join(' ');
              }
              if (boundTargets.has('opacity')) el.style.opacity = res.opacity === 1 ? '' : String(res.opacity);
              if (boundTargets.has('corner_radius')) el.style.borderRadius = res.cornerRadius > 0 ? `${res.cornerRadius}px` : '';
              if (boundTargets.has('blur_radius')) el.style.filter = res.blurRadius > 0 ? `blur(${res.blurRadius}px)` : '';
            };
            el.duHostBindCleanup = connectHostVarSources(el, m.bindings, applyEvaluated, subscribeHostVarOverride);
          }
          break;
        case 'effect':
          if (m.id) {
            el.dataset.duEffect = m.id;
            const uniforms = Array.isArray(m.uniforms) ? m.uniforms : [];
            const bindings = Array.isArray(m.bindings) ? m.bindings : [];
            for (const u of uniforms) {
              if (u.kind === 'float' && Number.isFinite(u.value)) {
                el.style.setProperty(`--du-uniform-${u.name}`, String(u.value));
              } else if (u.kind === 'vec2' && Number.isFinite(u.x) && Number.isFinite(u.y)) {
                el.style.setProperty(`--du-uniform-${u.name}`, `${u.x} ${u.y}`);
              }
            }
            const cleanups = [];
            let shaderHandle = null;
            if (typeof renderShaderEffect === 'function') {
              shaderHandle = renderShaderEffect({ id: m.id, uniforms, bindings }, el);
              if (typeof shaderHandle === 'function') cleanups.push(shaderHandle);
              else if (shaderHandle && typeof shaderHandle.destroy === 'function') cleanups.push(() => shaderHandle.destroy());
            } else {
              const blurU = uniforms.find(u => u.name === 'u_blur' && u.kind === 'float' && u.value > 0);
              if (blurU) el.style.filter = `blur(${blurU.value}px)`;
            }
            if (bindings.length > 0) {
              const stopVars = connectHostVarSources(el, bindings, (vars) => {
                const res = evaluateHostBindings(bindings, vars);
                for (const [uName, uVal] of Object.entries(res.uniforms)) {
                  el.style.setProperty(`--du-uniform-${uName}`, String(uVal));
                  if (typeof renderShaderEffect !== 'function' && uName === 'u_blur') {
                    el.style.filter = uVal > 0 ? `blur(${uVal}px)` : '';
                  }
                }
                if (shaderHandle && typeof shaderHandle.updateVars === 'function') {
                  shaderHandle.updateVars(vars, res);
                }
              }, subscribeHostVarOverride);
              cleanups.push(stopVars);
            }
            if (cleanups.length > 0) {
              el.duEffectCleanup = () => { for (const fn of cleanups) fn(); };
            }
          }
          break;
        case 'safe_area_inset': {
          const edges = [];
          const applyEdge = (prop, insetName) => {
            const envVal = `env(safe-area-inset-${insetName}, 0px)`;
            const cur = el.style[prop];
            el.style[prop] = cur ? `calc(${cur} + ${envVal})` : envVal;
          };
          if (m.safe_top) { edges.push('top'); applyEdge('paddingTop', 'top'); }
          if (m.safe_trailing) { edges.push('trailing'); applyEdge('paddingInlineEnd', 'right'); }
          if (m.safe_bottom) { edges.push('bottom'); applyEdge('paddingBottom', 'bottom'); }
          if (m.safe_leading) { edges.push('leading'); applyEdge('paddingInlineStart', 'left'); }
          if (edges.length > 0) el.dataset.duSafeArea = edges.join(',');
          break;
        }
        case 'hover_style': {
          el.dataset.duHoverStyle = '1';
          let savedBg = null, savedTransform = null, savedOpacity = null;
          const onEnter = () => {
            savedBg = el.style.backgroundColor;
            savedTransform = el.style.transform;
            savedOpacity = el.style.opacity;
            if (m.paint) el.style.backgroundColor = paint(m.paint);
            if (m.factor != null) {
              el.style.transform = savedTransform ? `${savedTransform} scale(${m.factor})` : `scale(${m.factor})`;
            }
            if (m.alpha != null) el.style.opacity = String(m.alpha);
          };
          const onLeave = () => {
            if (savedBg !== null) el.style.backgroundColor = savedBg;
            if (savedTransform !== null) el.style.transform = savedTransform;
            if (savedOpacity !== null) el.style.opacity = savedOpacity;
          };
          el.addEventListener('pointerenter', onEnter);
          el.addEventListener('pointerleave', onLeave);
          el.duHoverCleanup = () => {
            el.removeEventListener('pointerenter', onEnter);
            el.removeEventListener('pointerleave', onLeave);
          };
          break;
        }
        case 'accessibility': {
          const addedAttrs = [];
          if (m.label) {
            el.setAttribute('aria-label', text(m.label));
            addedAttrs.push('aria-label');
          }
          if (m.hint) {
            el.setAttribute('aria-description', text(m.hint));
            addedAttrs.push('aria-description');
          }
          if (m.role) {
            const roleMap = { button: 'button', header: 'heading', link: 'link', image: 'img', summary: 'region' };
            if (roleMap[m.role]) {
              el.setAttribute('role', roleMap[m.role]);
              addedAttrs.push('role');
            }
            el.dataset.duA11yRole = m.role;
          }
          if (addedAttrs.length > 0) {
            el.duA11yCleanup = () => {
              for (const attr of addedAttrs) el.removeAttribute(attr);
            };
          }
          break;
        }
      }
    }
    if (transforms.length > 0) el.style.transform = transforms.join(' ');
  }

  reconcile(list, [visit(tree, list.firstElementChild)]);
  for (const [el, below] of collapsible) applyCollapse(el, below);
}

export function clampContextMenuPosition(x, y, menuW, menuH, vw, vh, pad = 8) {
  const maxX = Math.max(pad, vw - menuW - pad);
  const maxY = Math.max(pad, vh - menuH - pad);
  return {
    x: Math.round(Math.min(Math.max(pad, x), maxX)),
    y: Math.round(Math.min(Math.max(pad, y), maxY)),
  };
}

function findScrollContainer(el) {
  for (let p = el?.parentElement; p; p = p.parentElement) {
    if (typeof getComputedStyle === 'function') {
      const oy = getComputedStyle(p).overflowY;
      const ox = getComputedStyle(p).overflowX;
      if (/(auto|scroll|overlay)/.test(oy) || /(auto|scroll|overlay)/.test(ox)) return p;
    }
  }
  return typeof window !== 'undefined' ? window : null;
}

export function connectHostVarSources(el, bindings, onUpdate, subscribeOverride) {
  const vars = {};
  let overrideVars = {};
  const cleanups = [];
  const interactionBindings = bindings.filter(b => b.source?.kind === 'interaction');
  const scrollBindings = bindings.filter(b => b.source?.kind === 'scroll');
  const geometryBindings = bindings.filter(b => b.source?.kind === 'geometry');
  const clockBindings = bindings.filter(b => b.source?.kind === 'clock');

  const notify = () => onUpdate(Object.keys(overrideVars).length > 0 ? { ...vars, ...overrideVars } : vars);

  if (interactionBindings.length > 0) {
    const setCh = (ch, val) => {
      let dirty = false;
      for (const b of interactionBindings) {
        if (b.source.channel === ch) {
          const k = `interaction:${b.source.id}:${ch}`;
          if (vars[k] !== val) {
            vars[k] = val;
            dirty = true;
          }
        }
      }
      if (dirty) notify();
    };
    const onEnter = () => setCh('hovered', 1);
    const onLeave = () => setCh('hovered', 0);
    const onDown = () => setCh('pressed', 1);
    const onUp = () => setCh('pressed', 0);
    const onFocusIn = () => setCh('focused', 1);
    const onFocusOut = () => setCh('focused', 0);
    el.addEventListener('pointerenter', onEnter);
    el.addEventListener('pointerleave', onLeave);
    el.addEventListener('pointerdown', onDown);
    el.addEventListener('pointerup', onUp);
    el.addEventListener('pointercancel', onUp);
    el.addEventListener('focusin', onFocusIn);
    el.addEventListener('focusout', onFocusOut);
    cleanups.push(() => {
      el.removeEventListener('pointerenter', onEnter);
      el.removeEventListener('pointerleave', onLeave);
      el.removeEventListener('pointerdown', onDown);
      el.removeEventListener('pointerup', onUp);
      el.removeEventListener('pointercancel', onUp);
      el.removeEventListener('focusin', onFocusIn);
      el.removeEventListener('focusout', onFocusOut);
    });
  }

  if (scrollBindings.length > 0) {
    const scroller = findScrollContainer(el);
    const readScroll = () => {
      let sx = 0, sy = 0, maxY = 1;
      if (scroller && scroller !== window) {
        sx = scroller.scrollLeft ?? 0;
        sy = scroller.scrollTop ?? 0;
        maxY = Math.max(1, (scroller.scrollHeight ?? 0) - (scroller.clientHeight ?? 0));
      } else if (typeof window !== 'undefined') {
        sx = window.scrollX ?? 0;
        sy = window.scrollY ?? 0;
        const doc = document?.documentElement;
        maxY = Math.max(1, (doc?.scrollHeight ?? 0) - (window.innerHeight ?? 0));
      }
      const progress = Math.min(1, Math.max(0, sy / maxY));
      for (const b of scrollBindings) {
        const ch = b.source.channel;
        const k = `scroll:${b.source.id}:${ch}`;
        vars[k] = ch === 'offset_x' ? sx : ch === 'offset_y' ? sy : progress;
      }
      notify();
    };
    if (scroller && typeof scroller.addEventListener === 'function') {
      scroller.addEventListener('scroll', readScroll, { passive: true });
      cleanups.push(() => scroller.removeEventListener('scroll', readScroll));
    }
    readScroll();
  }

  if (geometryBindings.length > 0 && typeof el.getBoundingClientRect === 'function') {
    const readGeo = () => {
      const r = el.getBoundingClientRect();
      for (const b of geometryBindings) {
        const ch = b.source.channel;
        const k = `geometry:${b.source.id}:${ch}`;
        vars[k] = ch === 'width' ? r.width : ch === 'height' ? r.height : ch === 'min_x' ? r.left : r.top;
      }
      notify();
    };
    if (typeof ResizeObserver === 'function') {
      const ro = new ResizeObserver(readGeo);
      ro.observe(el);
      cleanups.push(() => ro.disconnect());
    }
    readGeo();
  }

  if (clockBindings.length > 0 && typeof requestAnimationFrame === 'function') {
    let rafId = 0;
    const start = typeof performance !== 'undefined' ? performance.now() : Date.now();
    const reduced = typeof matchMedia === 'function' && matchMedia('(prefers-reduced-motion: reduce)').matches;
    const tick = (now) => {
      const elapsed = Math.max(0, (now - start) / 1000);
      for (const b of clockBindings) {
        vars[`clock:${b.source.id}:${b.source.channel}`] = elapsed;
      }
      notify();
      if (!reduced) rafId = requestAnimationFrame(tick);
    };
    if (!reduced) rafId = requestAnimationFrame(tick);
    else tick(start);
    cleanups.push(() => { if (rafId) cancelAnimationFrame(rafId); });
  }

  if (typeof subscribeOverride === 'function') {
    const stopOverride = subscribeOverride((overrides) => {
      overrideVars = overrides ? { ...overrides } : {};
      notify();
    });
    if (typeof stopOverride === 'function') cleanups.push(stopOverride);
  }

  notify();
  return () => {
    for (const fn of cleanups) fn();
  };
}

function clampWithRubberBand(value, min, max, rubberBand) {
  if (value < min) return min + (value - min) * rubberBand;
  if (value > max) return max + (value - max) * rubberBand;
  return value;
}

export function evaluateHostExpr(expr, input) {
  if (!expr) return input;
  if (expr.kind === 'clamp') {
    const raw = input * (expr.scale ?? 1) + (expr.offset ?? 0);
    return Math.min(expr.max ?? raw, Math.max(expr.min ?? raw, raw));
  }
  if (expr.kind === 'interpolate') {
    const pts = expr.stops;
    if (!Array.isArray(pts) || pts.length === 0) return input;
    if (input <= pts[0][0]) return pts[0][1];
    for (let i = 0; i < pts.length - 1; i++) {
      const [x0, y0] = pts[i];
      const [x1, y1] = pts[i + 1];
      if (input <= x1) {
        const span = x1 - x0;
        const t = span === 0 ? 0 : (input - x0) / span;
        return y0 + (y1 - y0) * t;
      }
    }
    return pts[pts.length - 1][1];
  }
  if (expr.kind === 'spring') {
    return input * (expr.scale ?? 1) + (expr.offset ?? 0);
  }
  return input;
}

export function evaluateHostBindings(bindings, vars = {}) {
  const out = { offsetX: 0, offsetY: 0, scale: 1, rotation: 0, opacity: 1, cornerRadius: 0, blurRadius: 0, uniforms: {} };
  if (!Array.isArray(bindings)) return out;
  for (const b of bindings) {
    const key = b.source ? `${b.source.kind}:${b.source.id}:${b.source.channel}` : '';
    const input = Number.isFinite(vars[key]) ? vars[key] : 0;
    const v = evaluateHostExpr(b.expr, input);
    switch (b.target) {
      case 'offset_x': out.offsetX = v; break;
      case 'offset_y': out.offsetY = v; break;
      case 'scale': out.scale = Math.max(0.01, v); break;
      case 'rotation': out.rotation = v; break;
      case 'opacity': out.opacity = Math.min(1, Math.max(0, v)); break;
      case 'corner_radius': out.cornerRadius = Math.max(0, v); break;
      case 'blur_radius': out.blurRadius = Math.max(0, v); break;
      default:
        if (typeof b.target === 'string' && b.target.startsWith('uniform:')) {
          out.uniforms[b.target.slice(8)] = v;
        }
        break;
    }
  }
  return out;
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
