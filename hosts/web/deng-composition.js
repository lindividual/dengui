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
      borderRadius: px(n.radius), overflow: n.radius && n.kind !== 'scroll' ? 'hidden' : '',
      backgroundImage: n.gradient ? gradientCss(n.gradient) : '',
      backgroundColor: n.gradient ? '' : paint(n.background),
      border: n.border ? '1px solid ' + paint(n.border) : '',
      columnGap: px(n.gap),
      rowGap: px(n.kind === 'wrap' ? n.run_gap : n.gap),
      alignItems: n.align, justifyItems: n.kind === 'overlay' ? n.align : '',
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
    return el;
  }

  reconcile(list, [visit(tree, list.firstElementChild)]);
  for (const [el, below] of collapsible) applyCollapse(el, below);
}
