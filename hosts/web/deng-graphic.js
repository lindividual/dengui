// SVG charts, interactive zoom/pan camera, and tooltip/keyboard navigation.
let chartClipId = 0;

// Keep gestures local to each plot. Project the original coordinates on every
// change so that marker radii and stroke widths never grow with the data.
function chartNavigation(el, plot, pad, g, select, ctx) {
  const { node, button } = ctx;
  const view = g.viewport;
  let scale = 1, dx = 0, dy = 0, dragged = false;
  const x = a => a * scale + dx;
  const y = b => view.vertical ? b * scale + dy : b;
  const local = e => {
    const box = plot.getBoundingClientRect();
    return [(e.clientX - box.left - pad) * 1000 / Math.max(1, box.width - 2 * pad),
            (e.clientY - box.top - pad) * 1000 / Math.max(1, box.height - 2 * pad)];
  };
  const visible = (a, b, mode) => (!(mode & 1) || a >= view.left && a <= view.right) &&
    (!(mode & 2) || b >= view.top && b <= view.bottom);
  const api = {
    x, local, click: () => !dragged, inside: a => !view || visible(x(a), 0, 1),
    key: () => false, point: () => {},
  };
  plot.style.touchAction = '';
  plot.style.cursor = '';
  plot.onwheel = plot.onpointerup = plot.onlostpointercapture = null;
  if (!view) { delete el._duCamera; return api; }

  const marks = plot.querySelectorAll('circle,rect,polygon,polyline');
  const labels = plot.querySelectorAll('text');
  const { left, right, top, bottom, vertical, pan, limit } = view;
  const mid = [(left + right) / 2, (top + bottom) / 2];
  const clamp = (v, lo, hi) => Math.max(lo, Math.min(v, hi));
  const camKey = [g.id, left, right, top, bottom, limit, pan, vertical].join(':');
  if (el._duCamera?.key === camKey) {
    scale = clamp(el._duCamera.scale, 1, limit);
    dx = clamp(el._duCamera.dx, right * (1 - scale), left * (1 - scale));
    dy = clamp(el._duCamera.dy, bottom * (1 - scale), top * (1 - scale));
  } else {
    el._duCamera = { key: camKey, scale, dx, dy };
  }
  const clip = document.createElementNS(plot.namespaceURI, 'clipPath');
  clip.id = 'du-plot-' + (++chartClipId);
  const rect = document.createElementNS(plot.namespaceURI, 'rect');
  for (const [k, v] of Object.entries({ x: left, y: top, width: right - left, height: bottom - top })) {
    rect.setAttribute(k, v);
  }
  clip.append(rect);
  plot.prepend(clip);
  const controls = node('div', 'du-chart-zoom');
  const less = button('−', () => change(1 / 1.5), '');
  const more = button('+', () => change(1.5), '');
  const reset = button('1×', () => change(1 / scale), '');
  less.setAttribute('aria-label', 'Zoom out');
  more.setAttribute('aria-label', 'Zoom in');
  reset.setAttribute('aria-label', 'Reset zoom');
  controls.append(less, reset, more);
  el.append(controls);
  plot.style.touchAction = vertical ? 'none' : 'pan-y';
  function paint() {
    select(-1);
    less.disabled = reset.disabled = scale <= 1;
    more.disabled = scale >= limit;
    reset.textContent = Number(scale.toFixed(2)) + '×';
    plot.style.cursor = pan && scale > 1 ? 'grab' : 'crosshair';
    marks.forEach((mark, i) => {
      const mode = view.shapes[i];
      if (!mode) return;
      const shape = g.shapes[i];
      const points = shape.points.map(([a, b]) => [(mode & 1) ? x(a) : a, (mode & 2) ? y(b) : b]);
      const [a, b] = points[0];
      if (shape.kind === 'dot') {
        mark.setAttribute(shape.square ? 'x' : 'cx', a / 10 + '%');
        mark.setAttribute(shape.square ? 'y' : 'cy', b / 10 + '%');
      } else {
        mark.setAttribute('points', points.join(' '));
      }
      if (mode === 3 && shape.kind !== 'dot') {
        mark.setAttribute('clip-path', 'url(#' + clip.id + ')');
      } else mark.style.display = visible(a, b, mode) ? '' : 'none';
    });
    labels.forEach((mark, i) => {
      const label = g.chart.labels[i], mode = view.labels[i];
      const a = mode & 1 ? x(label.x) : label.x, b = mode & 2 ? y(label.y) : label.y;
      mark.setAttribute('x', a / 10 + '%');
      mark.setAttribute('y', b / 10 + '%');
      mark.style.display = visible(a, b, mode) ? '' : 'none';
    });
  }
  function change(factor, anchor = mid, shiftX = 0, shiftY = 0) {
    const next = clamp(scale * factor, 1, limit);
    const ratio = next / scale;
    dx = clamp(anchor[0] + (dx - anchor[0]) * ratio + (pan ? shiftX : 0), right * (1 - next), left * (1 - next));
    dy = clamp(anchor[1] + (dy - anchor[1]) * ratio + (pan ? shiftY : 0), bottom * (1 - next), top * (1 - next));
    scale = next;
    el._duCamera = { key: camKey, scale, dx, dy };
    paint();
  }
  plot.onwheel = e => {
    if (e.deltaY > 0 && scale === 1 && !e.ctrlKey) return;
    e.preventDefault();
    change(Math.exp(clamp(-e.deltaY * (e.deltaMode ? 0.12 : 0.003), -1, 1)), local(e));
  };
  const pointers = new Map();
  function span() {
    const [a, b = a] = pointers.values();
    return [(a.clientX + b.clientX) / 2, (a.clientY + b.clientY) / 2,
      Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY)];
  }
  plot.onpointerdown = e => {
    if (e.button !== 0) return;
    if (!pointers.size) dragged = false;
    pointers.set(e.pointerId, e);
    if (pointers.size > 1) dragged = true;
    plot.setPointerCapture(e.pointerId);
    api.point(e);
  };
  plot.onpointermove = e => {
    if (!pointers.has(e.pointerId)) { api.point(e); return; }
    const [a, b, d] = span();
    if (!dragged && Math.hypot(e.clientX - a, e.clientY - b) < 4) return;
    dragged = true;
    pointers.set(e.pointerId, e);
    const [u, v, r] = span();
    const start = local({ clientX: a, clientY: b }), end = local({ clientX: u, clientY: v });
    change(d > 0 ? r / d : 1, start, end[0] - start[0], end[1] - start[1]);
  };
  plot.onpointerup = plot.onlostpointercapture = e => pointers.delete(e.pointerId);
  api.key = e => {
    if (e.key === '+' || e.key === '=') change(1.5);
    else if (e.key === '-') change(1 / 1.5);
    else if (e.key === '0') change(1 / scale);
    else if (pan && (e.shiftKey || !g.chart.tips.length) && (e.key === 'ArrowLeft' || e.key === 'ArrowRight')) {
      change(1, mid, e.key === 'ArrowLeft' ? 100 : -100);
    } else if (pan && vertical && (e.key === 'ArrowUp' || e.key === 'ArrowDown')) {
      change(1, mid, 0, e.key === 'ArrowUp' ? 100 : -100);
    } else return false;
    return true;
  };
  paint();
  return api;
}

function chartTips(el, plot, pad, g, ctx) {
  const { node, interactive, press } = ctx;
  const tips = g.chart?.tips ?? [];
  plot.onclick = null;
  el.removeAttribute('tabindex');
  plot.onpointermove = plot.onpointerdown = plot.onpointerleave = plot.onpointercancel = null;
  el.onkeydown = el.onblur = null;
  el.setAttribute('role', g.viewport || g.actions ? 'group' : 'img');
  let active = -1;
  const nav = chartNavigation(el, plot, pad, g, select, ctx);
  if (!tips?.length && !g.viewport) return;
  const summary = el.getAttribute('aria-label');
  const tip = node('output', 'du-chart-tip');
  const cursor = document.createElementNS(plot.namespaceURI, 'line');
  const hasBottomTicks = (g.chart?.labels ?? []).some(l => l.y > 850);
  const cursorTop = g.viewport ? g.viewport.top : 0;
  const cursorBottom = g.viewport ? g.viewport.bottom : (hasBottomTicks ? 820 : 1000);
  cursor.setAttribute('y1', cursorTop / 10 + '%');
  cursor.setAttribute('y2', cursorBottom / 10 + '%');
  cursor.setAttribute('stroke', 'currentColor');
  cursor.setAttribute('stroke-dasharray', '3 3');
  plot.append(cursor);
  tip.hidden = true;
  cursor.style.display = 'none';
  el.append(tip);
  el.tabIndex = 0;
  function select(index) {
    if (index === active) return;
    active = index;
    tip.hidden = index < 0;
    cursor.style.display = index < 0 ? 'none' : '';
    tip.textContent = tips[index]?.text ?? '';
    el.setAttribute('aria-label', index < 0 ? summary : summary + ', ' + tip.textContent);
    if (index >= 0) {
      cursor.setAttribute('x1', nav.x(tips[index].x) / 10 + '%');
      cursor.setAttribute('x2', nav.x(tips[index].x) / 10 + '%');
    }
  }
  function point(event) {
    const [x] = nav.local(event);
    let best = -1, distance = Infinity;
    for (let i = 0; i < tips.length; i++) {
      const delta = Math.abs(x - nav.x(tips[i].x));
      if (nav.inside(tips[i].x) && delta < distance) { best = i; distance = delta; }
    }
    select(best);
  }
  nav.point = point;
  if (!g.viewport) plot.onpointermove = plot.onpointerdown = point;
  function activate() {
    if (g.actions && active >= 0 && interactive(el)) {
      press('activate', { id: g.id, option: String(active) });
    }
  }
  if (g.actions) plot.onclick = event => { if (nav.click()) { point(event); activate(); } };
  plot.onpointerleave = event => { if (event.pointerType !== 'touch') select(-1); };
  plot.onpointercancel = el.onblur = () => select(-1);
  el.onkeydown = event => {
    if (event.target !== el) return;
    if (nav.key(event)) { event.preventDefault(); return; }
    if (event.key === 'ArrowRight' || event.key === 'ArrowLeft') {
      const direction = event.key === 'ArrowRight' ? 1 : -1;
      for (let i = active < 0 ? 0 : active + direction; i >= 0 && i < tips.length; i += active < 0 ? 1 : direction) {
        if (nav.inside(tips[i].x)) { select(i); break; }
      }
    }
    else if (event.key === 'Escape') select(-1);
    else if (event.key === 'Enter' && g.actions) activate();
    else return;
    event.preventDefault();
  };
}

// MoonBit computes all geometry. A nested viewBox scales paths, while
// non-scaling strokes and markers in the outer SVG keep their thickness.
export function renderGraphic(g, previous, motion, now, ctx) {
  const { node, text, revealChange } = ctx;
  const svg = tag => document.createElementNS('http://www.w3.org/2000/svg', tag);
  const el = previous ?? node('div', 'du-graphic');
  if (!previous) {
    const plot = svg('svg');
    plot.setAttribute('aria-hidden', 'true');
    el.setAttribute('role', 'img');
    el.append(node('strong'), node('span'), plot);
  }
  const [title, summary, plot] = el.children;
  title.textContent = text(g.title);
  summary.textContent = text(g.summary);
  el.setAttribute('aria-label', title.textContent + ', ' + summary.textContent);
  let paths, pad = 0;
  const layers = document.createDocumentFragment();
  const hex = rgb => '#' + rgb.toString(16).padStart(6, '0');
  const swatch = paint => 'light-dark(' + hex(paint.light) + ',' + hex(paint.dark) + ')';
  const dashed = new Set(g.chart?.dashed);
  for (const [index, { points, kind, size, paint, square }] of g.shapes.entries()) {
    const color = swatch(paint);
    const mark = svg(kind === 'stroke' ? 'polyline' : kind === 'fill' ? 'polygon' : square ? 'rect' : 'circle');
    mark.setAttribute('opacity', paint.opacity / 100);
    if (kind === 'dot') {
      paths = null;
      const [[x, y]] = points;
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
        paths.setAttribute('viewBox', '0 0 1000 1000');
        paths.setAttribute('preserveAspectRatio', 'none');
        paths.style.overflow = 'visible';
        layers.append(paths);
      }
      mark.setAttribute('points', points.join(' '));
      if (kind === 'stroke') {
        mark.style.fill = 'none';
        mark.style.stroke = color;
        mark.setAttribute('stroke-width', size);
        if (dashed.has(index)) mark.setAttribute('stroke-dasharray', '6 6');
        mark.setAttribute('vector-effect', 'non-scaling-stroke');
        mark.setAttribute('stroke-linejoin', 'round');
        mark.setAttribute('stroke-linecap', 'round');
        pad = Math.max(pad, size / 2);
      } else mark.style.fill = color;
      paths.append(mark);
    }
  }
  // Retain the plot node for motion and remove decorations from the previous revision.
  while (el.children.length > 3) el.lastElementChild.remove();
  for (const label of g.chart?.labels ?? []) {
    const mark = svg('text');
    mark.setAttribute('x', label.x / 10 + '%');
    mark.setAttribute('y', label.y / 10 + '%');
    mark.setAttribute('text-anchor', label.end_align ? 'end' : 'middle');
    mark.setAttribute('dominant-baseline', 'central');
    mark.textContent = label.text;
    layers.append(mark);
  }
  if (g.chart && g.chart.legend !== 'hidden') {
    const legend = node('div', 'du-chart-legend');
    if (g.chart.legend === 'top') legend.style.order = '-1';
    for (const field of g.chart.series) {
      const entry = node('span', null, field.name || title.textContent);
      const chip = node('i');
      chip.style.background = swatch(field.color);
      chip.style.opacity = field.color.opacity / 100;
      entry.prepend(chip);
      legend.append(entry);
    }
    el.append(legend);
  }
  plot.style.height = g.height + 'px';
  plot.style.padding = Math.min(pad, g.height / 2) + 'px';
  plot.replaceChildren(layers);
  chartTips(el, plot, pad, g, ctx);
  if (previous) revealChange(plot, motion, now);
  return el;
}
