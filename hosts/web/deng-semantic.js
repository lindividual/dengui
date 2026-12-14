// Semantic DOM host. All action lookup, revision checks and modal transitions
// are shared with the headless MoonBit UiSession in dengui/ui.
import { clearScreen, createSession, presentScreen, uiCommand, uiRowCommand, uiRowsCommand } from './semantic.js';
import { reconcile, bindMeasuredRows } from './deng-keyed.js';
import * as measured from './measured.js';

// Draw the semantic icon set on a 24-unit grid. No font fallback, remote
// assets or application-supplied SVG markup are needed in offline builds.
const circle = 'M12 2.5a9.5 9.5 0 1 1 0 19 9.5 9.5 0 1 1 0-19Z';
const symbols = {
  sparkles: 'M10 5q.6 7 8 8-7 1-8 8-1-7-8-8 7-1 8-8Z M18 2v6m-3-3h6',
  person: 'M12 3a4.2 4.2 0 1 1 0 8.4A4.2 4.2 0 0 1 12 3Z M4 21c0-8.4 16-8.4 16 0',
  globe: circle + ' M2.5 12h19 M12 2.5c-6 4.8-6 14.2 0 19 6-4.8 6-14.2 0-19Z',
  buildings: 'M3 21V3h11v18m0-13h7v13H3 M7 7h3m-3 4h3m-3 4h3m7-3h.4m-.4 4h.4',
  chat: 'M6 4h12a3.5 3.5 0 0 1 3.5 3.5v7A3.5 3.5 0 0 1 18 18H10l-6 3v-4a4 4 0 0 1-1.5-3V7.5A3.5 3.5 0 0 1 6 4Z M7 9h10m-10 4h6',
  wrench: 'M20.8 6.4l-4.2 4.2-3.2-3.2 4.2-4.2a6 6 0 0 0-7.7 7.5l-6.4 6.4a2.4 2.4 0 0 0 3.4 3.4l6.4-6.4a6 6 0 0 0 7.5-7.7Z',
  sign_out: 'M10 3H4v18h6m-1-9h12m-5-5 5 5-5 5',
  search: 'M10.5 3a7.5 7.5 0 1 1 0 15 7.5 7.5 0 1 1 0-15Z M16 16l5 5',
  check: 'M4 12.5 9.4 18 20 6',
  refresh: 'M20 9a8.6 8.6 0 1 0-.1 6M20 4v5h-5',
  info: circle + ' M11 11h1v5m-1.5 0h3M12 7.5v.2',
  warning: 'M10.5 4a1.7 1.7 0 0 1 3 0l8 14a1.6 1.6 0 0 1-1.5 2.5H4A1.6 1.6 0 0 1 2.5 18Z M12 9v4.5m0 3v.1',
  shield: 'M12 2 4 5v6q0 7.3 8 11 8-3.7 8-11V5Z M8.5 11.6l2.5 2.5 4.8-5',
  clock: circle + ' M12 6.5V12l4 2.5',
  home: 'M2 11 12 2.7 22 11m-17.5-2v12H10v-7h4v7h5.5V9',
  bookmark: 'M5 5q0-2 2-2h10q2 0 2 2v16l-7-4.7L5 21Z',
  settings: 'M10 2.5h4l.5 2.2 2.3 1.4 2.3-.6 2 3.5-1.8 1.7v2.6l1.8 1.7-2 3.5-2.3-.6-2.3 1.4-.5 2.2h-4l-.5-2.2-2.3-1.4-2.3.6-2-3.5 1.8-1.7v-2.6L2.9 9l2-3.5 2.3.6 2.3-1.4Z M12 8.5a3.5 3.5 0 1 1 0 7 3.5 3.5 0 1 1 0-7Z',
  heart: 'M12 21Q2.5 14 2.5 9A5.3 5.3 0 0 1 12 5.8 5.3 5.3 0 0 1 21.5 9Q21.5 14 12 21Z',
  plus: 'M12 4v16M4 12h16',
  trash: 'M3 6h18m-12 0V3h6v3M6 6l1 15h10l1-15m-8 4 .4 7m3.6-7-.4 7',
  calendar: 'M3.5 5.5h17v15h-17Zm0 5h17M8 3v5m8-5v5',
  mail: 'M2.5 5h19v14h-19Zm0 .5L12 13l9.5-7.5',
};
const symbolTemplates = new Map();
const fallback = { 'app.cancel': 'Cancel', 'app.done': 'Done', 'app.retry': 'Retry' };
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

function symbol(name) {
  const template = symbolTemplates.get(name);
  if (template) return template.cloneNode(true);
  const el = node('span', 'du-icon');
  el.setAttribute('aria-hidden', 'true');
  if (!Object.hasOwn(symbols, name)) return el;
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('viewBox', '0 0 24 24');
  svg.setAttribute('focusable', 'false');
  const path = document.createElementNS(svg.namespaceURI, 'path');
  path.setAttribute('d', symbols[name]);
  svg.append(path);
  el.append(svg);
  symbolTemplates.set(name, el.cloneNode(true));
  return el;
}

function checkmark() {
  const icon = symbol('check');
  icon.classList.add('du-checkmark');
  return icon;
}

export function mountSemantic(root, core, key, { resolveText = defaultText, avatar, onError = console.error } = {}) {
  const session = createSession();
  const text = (label) => label?.kind === 'key' ? resolveText(label.key, label.args ?? {}) : label?.text ?? '';
  const main = node('div', 'du-screen');
  let navigation = null;
  let destinations = new Map();
  const pagePane = node('div', 'du-page');
  const title = node('h1', 'du-title');
  const content = node('div', 'du-sections');
  const sheet = node('dialog', 'du-sheet');
  const confirm = node('dialog', 'du-confirm');
  pagePane.append(title, content);
  main.append(pagePane, sheet, confirm);
  root.replaceChildren(main);
  let screen = null;
  let state = null;
  let disposed = false;
  let cache = new Map();
  let activeSheet = null;
  let sheetSections;
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  const columnMin = n => 'max(' + n + 'px, ' + n / 16 + 'rem)';

  function applyStyle(style) {
    main.removeAttribute('style');
    main.classList.toggle('du-styled', !!style);
    main.classList.toggle('du-serif', !!style?.serif);
    main.classList.toggle('du-rings', !!style?.rings);
    if (!style) return;
    const hex = (rgb) => '#' + rgb.toString(16).padStart(6, '0');
    for (const key of ['page', 'surface', 'ink', 'muted', 'accent', 'hero', 'on_hero', 'highlight']) {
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
  function stopMotion() {
    if (reduced.matches) cancelReveals(main);
  }
  reduced.addEventListener('change', stopMotion);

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
      if (interactive(el) && el.getAttribute('aria-pressed') !== 'true') press('activate', { id, option });
    }, cls);
    return bind(el, id, option);
  }

  function action(b) {
    const el = control(b.id, text(b.label), undefined, 'du-button du-' + b.role);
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
    const custom = item.avatar_seed ? avatar?.(item.avatar_seed, item.icon) : null;
    if (custom) el.append(custom);
    else if (item.icon || item.avatar_seed) el.append(symbol(item.icon ?? 'person'));
  }

  // A controlled field keeps the same DOM node while its slice is replaced.
  // Do not overwrite marked text, move the caret on echo or dispatch both
  // compositionend and the browser's final input event.
  const edits = new WeakMap();
  function textField(item, existing) {
    const row = existing ?? node('label', 'du-field');
    const multiline = item.kind === 'text_area';
    if (!existing) {
      const input = bind(node(multiline ? 'textarea' : 'input'), item.id);
      if (!multiline) input.type = 'text';
      const state = { composing:false, value:item.value };
      edits.set(input, state);
      const commit = () => {
        if (!interactive(input) || input.disabled || state.composing || input.value === state.value) return;
        state.value = input.value;
        press('edit', { id: input.dataset.duId, value: input.value });
      };
      input.addEventListener('compositionstart', () => { state.composing = true; });
      input.addEventListener('compositionend', () => { state.composing = false; commit(); });
      input.addEventListener('input', event => { if (!event.isComposing) commit(); });
      row.append(node('span'), input);
    }
    const [label, input] = row.children;
    const edit = edits.get(input);
    if (multiline && (edit.min !== item.min_lines || edit.max !== item.max_lines)) {
      input.rows = edit.min = item.min_lines;
      edit.max = item.max_lines;
      input.style.setProperty('--du-min-lines', edit.min);
      input.style.setProperty('--du-max-lines', edit.max);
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
    return row;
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

  // MoonBit computes all geometry. A nested viewBox scales paths, while
  // non-scaling strokes and markers in the outer SVG keep their thickness.
  function graphic(g, previous, motion, now) {
    const svg = tag => document.createElementNS('http://www.w3.org/2000/svg',tag);
    const el = previous ?? node('div', 'du-graphic');
    if (!previous) {
      const plot = svg('svg');
      plot.setAttribute('aria-hidden','true');
      el.setAttribute('role','img');
      el.append(node('strong'),node('span'),plot);
    }
    const [title,summary,plot] = el.children;
    title.textContent = text(g.title);
    summary.textContent = text(g.summary);
    el.setAttribute('aria-label',title.textContent + ', ' + summary.textContent);
    let paths, pad = 0;
    const layers = document.createDocumentFragment();
    const hex = rgb => '#' + rgb.toString(16).padStart(6,'0');
    for (const {points,kind,size,paint,square} of g.shapes) {
      const color = 'light-dark('+hex(paint.light)+','+hex(paint.dark)+')';
      const mark = svg(kind === 'stroke' ? 'polyline' : kind === 'fill' ? 'polygon' : square ? 'rect' : 'circle');
      mark.setAttribute('opacity', paint.opacity / 100);
      if (kind === 'dot') {
        paths = null;
        const [[x,y]] = points;
        if (square) {
          mark.setAttribute('x', x / 10 + '%');
          mark.setAttribute('y', y / 10 + '%');
          mark.setAttribute('width', size * 2);
          mark.setAttribute('height', size * 2);
          mark.setAttribute('transform', 'translate(' + -size + ' ' + -size + ')');
        } else {
          mark.setAttribute('cx', x / 10 + '%');
          mark.setAttribute('cy', y / 10 + '%');
          mark.setAttribute('r', size);
        }
        mark.style.fill = color;
        pad = Math.max(pad, size);
        layers.append(mark);
      } else {
        if (!paths) {
          paths = svg('svg');
          paths.setAttribute('viewBox','0 0 1000 1000');
          paths.setAttribute('preserveAspectRatio','none');
          paths.style.overflow = 'visible';
          layers.append(paths);
        }
        mark.setAttribute('points',points.join(' '));
        if (kind === 'stroke') {
          mark.style.fill = 'none';
          mark.style.stroke = color;
          mark.setAttribute('stroke-width',size);
          mark.setAttribute('vector-effect','non-scaling-stroke');
          mark.setAttribute('stroke-linejoin','round');
          mark.setAttribute('stroke-linecap','round');
          pad = Math.max(pad, size / 2);
        } else mark.style.fill = color;
        paths.append(mark);
      }
    }
    plot.style.height = g.height+'px';
    plot.style.padding = Math.min(pad, g.height / 2)+'px';
    plot.replaceChildren(layers);
    if (previous) revealChange(plot, motion, now);
    return el;
  }

  function render(item, activateRow) {
    switch (item.kind) {
      case 'hero': {
        const hero = item.hero;
        const el = node('div', 'du-hero');
        const row = node('div', 'du-row');
        leading(row, hero);
        row.append(heading(hero));
        el.append(row);
        const actions = node('div', 'du-actions');
        for (const b of [hero.primary_action, hero.secondary_action]) if (b) actions.append(action(b));
        if (actions.childElementCount) el.append(actions);
        return el;
      }
      case 'row':
      case 'action_row': {
        const row = item.kind === 'row' ? node('div', 'du-row') :
          activateRow ? bind(button('', activateRow, 'du-row'), item.id) : control(item.id, '', undefined, 'du-row');
        if (item.disabled) row.disabled = true;
        row.dataset.tone = item.tone;
        leading(row, item);
        row.append(heading(item));
        if (item.value) row.append(node('span', 'du-value', text(item.value)));
        const a = item.accessory;
        if (a?.kind === 'badge') row.append(node('span', 'du-badge', text(a.text)));
        if (a?.kind === 'chevron') row.append(node('span', 'du-chevron', '›'));
        if (a?.kind === 'checkmark') row.append(checkmark());
        return row;
      }
      case 'picker': return picker(item);
      case 'toggle': {
        const row = control(item.id, '', undefined, 'du-row');
        row.setAttribute('role', 'switch');
        row.setAttribute('aria-checked', String(item.checked));
        row.append(heading(item), node('span', 'du-switch'));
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
      case 'metric_strip': {
        const el = node('dl', 'du-metrics');
        for (const m of item.items) {
          const pair = node('div');
          pair.append(node('dt', '', text(m.label)), node('dd', '', text(m.value)));
          el.append(pair);
        }
        return el;
      }
      case 'button': return action(item.button);
      case 'empty_state': {
        const el = node('div', 'du-empty');
        if (item.icon) el.append(symbol(item.icon));
        el.append(node('h3', '', text(item.title)), node('p', '', text(item.body)));
        if (item.action) el.append(action(item.action));
        return el;
      }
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

  function paintSections(container, sections, scope, motion) {
    const now = performance.now();
    const old = cache.get(scope) ?? new Map();
    const next = new Map();
    const nodes = [];
    const focused = container.contains(document.activeElement) ? document.activeElement.dataset : null;
    for (const section of sections) {
      const prev = old.get(section.id);
      const group = prev?.group ?? node('section', 'du-group');
      const list = prev?.list ?? node('div', 'du-list');
      const parts = [];
      const header = prev?.header ?? node('h2');
      const footer = prev?.footer ?? node('p', 'du-footer');
      if (section.header) {
        const label = text(section.header);
        if (header.textContent !== label) header.textContent = label;
        parts.push(header);
      }
      const rows = new Map();
      const order = prev?.rows.keys();
      let changed = !!prev && prev.rows.size !== section.items.length;
      let inserted;
      for (const [idx, item] of section.items.entries()) {
        const id = item.id ?? item.button?.id ?? item.hero?.id ?? item.banner?.id ?? item.graphic?.id ?? idx;
        const prior = prev?.rows.get(id);
        if (prev && !changed && (order.next().value !== id || prior?.kind !== item.kind)) changed = true;
        const signature = item.kind === 'banner' && !item.banner.retry_label
          ? JSON.stringify([item,screen.labels?.retry]) : JSON.stringify(item);
        const field = item.kind === 'text_field' || item.kind === 'text_area';
        if (prior?.signature === signature && !field &&
            (item.kind !== 'progress' || (prior.ms === motion?.ms && prior.curve === motion?.curve))) {
          rows.set(id, prior);
          continue;
        }
        // Keep the actual buttons (including focus) while the summary changes.
        const h = item.hero;
        const frame = h && JSON.stringify([h.icon, h.avatar_seed, h.primary_action, h.secondary_action]);
        let el;
        if (field) {
          el = textField(item, prior?.kind === item.kind ? prior.el : null);
        } else if (item.kind === 'graphic') {
          el = graphic(item.graphic, prior?.kind === item.kind ? prior.el : null, motion, now);
        } else if (item.kind === 'progress') {
          el = progress(item, prior?.kind === item.kind ? prior.el : null, motion);
        } else if (h && prior?.frame) {
          const copy = prior.el.querySelector('.du-row > .du-copy');
          el = prior.frame === frame ? prior.el : render(item);
          if (el !== prior.el) el.querySelector('.du-row > .du-copy').replaceWith(copy);
          updateHeading(copy, h, motion, now);
        } else if (item.kind === 'metric_strip' && prior?.kind === item.kind &&
                   prior.el.childElementCount === item.items.length) {
          el = prior.el;
          item.items.forEach((metric, i) => {
            const [label, value] = el.children[i].children;
            const name = text(metric.label);
            if (label.textContent !== name) label.textContent = name;
            updateValue(value, text(metric.value), motion, now);
          });
        } else {
          el = render(item);
        }
        if (prev && prior?.kind !== item.kind && motion?.ms &&
            (item.kind === 'row' || item.kind === 'banner' || item.kind === 'action_row')) {
          (inserted ??= []).push(el);
        }
        const entry = { signature, el, frame, kind:item.kind };
        if (item.kind === 'progress') {
          entry.ms = motion?.ms;
          entry.curve = motion?.curve;
        }
        rows.set(id, entry);
      }
      reconcile(list, Array.from(rows.values(), (r) => r.el));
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
    const enabled = [...navigation.querySelectorAll('button:enabled')];
    const index = enabled.indexOf(e.target);
    if (index < 0) return;
    const rail = main.dataset.duNavigation === 'rail';
    const next = rail ? 'ArrowDown' : 'ArrowRight';
    const prev = rail ? 'ArrowUp' : 'ArrowLeft';
    let target;
    if (e.key === 'Home') target = enabled[0];
    else if (e.key === 'End') target = enabled.at(-1);
    else if (e.key === next || e.key === prev) {
      const dir = !rail && getComputedStyle(navigation).direction === 'rtl' ? -1 : 1;
      target = enabled[(index + (e.key === next ? dir : -dir) + enabled.length) % enabled.length];
    } else return;
    e.preventDefault();
    target.focus();
  }

  function clearNavigation() {
    if (!navigation) return;
    navigation.removeEventListener('keydown', navigationKey);
    navigation.remove();
    navigation = null;
    destinations.clear();
    delete main.dataset.duNavigation;
    main.style.removeProperty('--du-rail');
  }

  function paintNavigation(nav, section) {
    if (!nav) return clearNavigation();
    if (!navigation) {
      navigation = node('nav', 'du-navigation');
      navigation.addEventListener('keydown', navigationKey);
      main.prepend(navigation);
    }
    const layout = nav.rail_width ? 'rail' : 'bar';
    const moved = main.dataset.duNavigation !== layout;
    main.dataset.duNavigation = layout;
    main.style.setProperty('--du-rail', nav.rail_width + 'px');
    navigation.setAttribute('aria-label', text(section.header));
    const focus = navigation.contains(document.activeElement) ? document.activeElement.dataset.duId : null;
    const next = new Map();
    let changed = false;
    const nodes = section.items.map(({button:b}) => {
      const label = text(b.label);
      const signature = JSON.stringify([label, b.icon, b.disabled, b.action]);
      let entry = destinations.get(b.id);
      if (entry?.signature !== signature) {
        const el = control(b.id, '', undefined, 'du-destination');
        if (b.icon) el.append(symbol(b.icon));
        el.append(node('span', '', label));
        el.disabled = b.disabled;
        entry = {el, signature};
      }
      if (b.id === nav.selected) {
        changed = !entry.el.hasAttribute('aria-current');
        entry.el.setAttribute('aria-current', 'page');
      } else entry.el.removeAttribute('aria-current');
      next.set(b.id, entry);
      return entry.el;
    });
    reconcile(navigation, nodes);
    destinations = next;
    if (focus && !navigation.contains(document.activeElement)) {
      next.get(focus)?.el.focus({preventScroll:true});
    }
    if (changed || moved) {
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
    const { sections, style, navigation:nav } = screen;
    paintNavigation(nav, sections[0]);
    const layout = nav ? screen.layout.slice(1) : screen.layout;
    const grouped = content.classList.contains('du-layout');
    if (grouped !== !!layout) {
      content.replaceChildren();
      content.classList.toggle('du-layout', !!layout);
      cache.clear();
    }
    if (!layout) {
      paintSections(content, sections, 'root', {
        ms: style?.motion_ms, curve: 'EaseOut', fade: true, rise: 0, scale: 100,
      });
      return;
    }
    let offset = nav ? 1 : 0;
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
      cache.delete(content.childElementCount - 1);
      content.lastElementChild.remove();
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
            if (item.kind === 'row' && item.id) {
              return rowNode(item,index,previous);
            }
            const action = item.action;
            const ref = action?.event_json?.$dengui_row;
            if (item.kind !== 'action_row' || !item.id || !ref ||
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
    }
    if (next && (next !== activeSheet || moved)) {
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
        if (inline) sheet.show();
        else sheet.showModal();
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
      confirm.showModal();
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

  function clear() {
    clearNavigation();
    detachRows(sheet);
    detachRows(main);
    clearScreen(session);
    applyStyle(null);
    if (confirm.open) confirm.close();
    if (sheet.open) sheet.close();
    screen = state = activeSheet = null;
    main.classList.remove('du-split');
    cache.clear();
    content.replaceChildren();
    sheet.replaceChildren();
    confirm.replaceChildren();
    main.hidden = true;
  }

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
  confirm.addEventListener('cancel', (e) => { e.preventDefault(); press('cancel'); });
  main.hidden = true;
  const unsubscribe = core.subscribeSlice(key, (next, meta) => {
    if (disposed) return;
    if (next == null) return clear();
    const response = JSON.parse(presentScreen(session, JSON.stringify(next)));
    if (!response.ok) {
      clear();
      onError(new Error(response.error));
      return;
    }
    const initial = screen?.id !== next.id;
    if (screen?.navigation?.selected !== next.navigation?.selected) pagePane.scrollTop = 0;
    const selectionChanged = screen?.selected_row !== next.selected_row;
    if (screen?.style?.motion_ms && !next.style?.motion_ms) cancelReveals(main);
    if (initial) cache.clear();
    if (JSON.stringify(screen?.style) !== JSON.stringify(next.style)) applyStyle(next.style);
    screen = next;
    state = response;
    if (main.hidden) main.hidden = false;
    const label = text(next.title);
    if (title.textContent !== label) title.textContent = label;
    if (title.dataset.mode !== next.title_mode) title.dataset.mode = next.title_mode;
    paintRoot(initial);
    if (initial) detachRows(main);
    attachRows(main, screen.row_source, meta?.slices);
    if (selectionChanged && !initial) sources.get(main)?.port.querySelectorAll('.du-row').forEach(markCurrent);
    paintDialogs(meta?.slices);
  });
  return {
    command,
    inspect: () => command({ cmd: 'inspect' }),
    destroy() {
      disposed = true;
      reduced.removeEventListener('change', stopMotion);
      unsubscribe();
      clear();
      main.remove();
    },
  };
}
