// dengui web DOM shell — the dumb mirror.
//
// The DOM backend is the web's semantic backend, counterpart to the
// SwiftUI mirror on Apple platforms and the Compose mirror on Android:
// the MoonBit bundle reconciles the app's pure view tree into the shared
// op protocol; this file applies those ops to real DOM nodes and forwards
// events. It never decides anything semantic — no hit testing of its own,
// no layout engine, no state.
//
// What the DOM backend buys over canvas: selectable text, the browser's
// accessibility tree, real <input> with IME for free, copy/paste,
// find-in-page, keyboard navigation. Layout truth is the browser's flex/
// grid engine, the same way SwiftUI is layout truth on Apple — the
// mapping from dengui's SwiftUI-inspired subset is documented in
// docs/layout-contract-v0.md.

const FONT_STACK = '-apple-system, system-ui, "Segoe UI", Roboto, "PingFang SC", "Hiragino Sans GB", "Microsoft YaHei", sans-serif';

// ---------------------------------------------------------------------------
// mirror store: id -> { kind, key, text, props, on, parent, index, el }
// One mirror node maps to exactly one DOM element, so op indices translate
// directly into child insertion positions.

const nodes = new Map();
const rootEl = document.getElementById('app');

// ---------------------------------------------------------------------------
// platform facts. The browser cannot report most hardware/OS facts directly,
// so this collector only emits facts with a concrete web meaning:
// - viewport: window.innerWidth/innerHeight, the CSS layout viewport in which
//   the fixed app root is sized (CSS pixels, before safe-area subtraction)
// - scale: window.devicePixelRatio, including browser zoom because that is
//   the web's backing-scale observation
// - safe area: CSS env(safe-area-inset-*) measured through a hidden probe;
//   physical left/right are mapped to leading/trailing using document direction
// - lifecycle: the exact document.visibilityState value, not a mobile scene
//   phase approximation
// - reduce motion: the exact prefers-reduced-motion media query result
// Keyboard occlusion, font scale, and size classes have no sufficiently direct
// web facts and are deliberately omitted rather than synthesized.

function cssPixelValue(value) {
  const n = Number.parseFloat(value);
  return Number.isFinite(n) ? n : 0;
}

let safeAreaProbe = null;

function measureSafeAreaFacts() {
  if (
    typeof document.createElement !== 'function' ||
    typeof window.getComputedStyle !== 'function'
  ) {
    return null;
  }
  const parent = document.body || document.documentElement;
  if (!parent || typeof parent.appendChild !== 'function') return null;
  if (!safeAreaProbe || !safeAreaProbe.isConnected) {
    safeAreaProbe = document.createElement('div');
    safeAreaProbe.setAttribute('aria-hidden', 'true');
    const style = safeAreaProbe.style;
    style.position = 'fixed';
    style.left = '0';
    style.top = '0';
    style.width = '0';
    style.height = '0';
    style.visibility = 'hidden';
    style.pointerEvents = 'none';
    style.paddingTop = 'env(safe-area-inset-top, 0px)';
    style.paddingBottom = 'env(safe-area-inset-bottom, 0px)';
    style.paddingLeft = 'env(safe-area-inset-left, 0px)';
    style.paddingRight = 'env(safe-area-inset-right, 0px)';
    // Invalid assignments remain empty in browsers without env() support; in
    // that case there is no honest measurement rather than a measured zero.
    if (style.paddingTop === '') {
      safeAreaProbe = null;
      return null;
    }
    parent.appendChild(safeAreaProbe);
  }
  const probeStyle = window.getComputedStyle(safeAreaProbe);
  const top = cssPixelValue(probeStyle.paddingTop);
  const bottom = cssPixelValue(probeStyle.paddingBottom);
  const left = cssPixelValue(probeStyle.paddingLeft);
  const right = cssPixelValue(probeStyle.paddingRight);
  const rootDirection = document.documentElement ?
    window.getComputedStyle(document.documentElement).direction : 'ltr';
  const rtl = rootDirection === 'rtl';
  return {
    top,
    bottom,
    leading: rtl ? right : left,
    trailing: rtl ? left : right,
  };
}

function webLayoutViewportSize() {
  const width = Number(window.innerWidth);
  const height = Number(window.innerHeight);
  if (Number.isFinite(width) && width > 0 && Number.isFinite(height) && height > 0) {
    return [width, height];
  }
  const visual = window.visualViewport;
  if (visual) {
    const visualWidth = Number(visual.width);
    const visualHeight = Number(visual.height);
    if (
      Number.isFinite(visualWidth) && visualWidth > 0 &&
      Number.isFinite(visualHeight) && visualHeight > 0
    ) {
      return [visualWidth, visualHeight];
    }
  }
  return [0, 0];
}

function collectPlatformFacts() {
  const [viewportWidth, viewportHeight] = webLayoutViewportSize();
  const reduceMotionQuery = typeof window.matchMedia === 'function' ?
    window.matchMedia('(prefers-reduced-motion: reduce)') : null;
  const facts = {
    version: 1,
    os: 'web',
    backend: 'semantic',
    host: 'webdom',
    viewport_width: viewportWidth,
    viewport_height: viewportHeight,
    scale: Number(window.devicePixelRatio) || 1,
  };
  if (typeof document.visibilityState === 'string') {
    facts.lifecycle = document.visibilityState;
  }
  if (reduceMotionQuery) {
    facts.reduce_motion = reduceMotionQuery.matches === true;
  }
  const safeArea = measureSafeAreaFacts();
  if (safeArea) {
    facts.safe_area_top = safeArea.top;
    facts.safe_area_bottom = safeArea.bottom;
    facts.safe_area_leading = safeArea.leading;
    facts.safe_area_trailing = safeArea.trailing;
  }
  return facts;
}

function addMediaChangeListener(query, listener) {
  if (!query) return;
  if (typeof query.addEventListener === 'function') {
    query.addEventListener('change', listener);
  } else if (typeof query.addListener === 'function') {
    query.addListener(listener);
  }
}

let platformFactsTick = null;

function installPlatformFacts(api) {
  if (!api || typeof api.deng_platform_info !== 'function') return;
  let lastJson = '';
  let lastDevicePixelRatio = Number(window.devicePixelRatio) || 1;
  const postFacts = () => {
    const json = JSON.stringify(collectPlatformFacts());
    if (json === lastJson) return;
    lastJson = json;
    api.deng_platform_info(json);
  };
  // There is no dedicated devicePixelRatio event, and resolution media-query
  // listeners do not fire reliably for CDP device-scale emulation. The host
  // already owns a permanent rAF pump, so compare this one number there and
  // only collect/post the full snapshot when it changes. Real browser zoom
  // also resize-events in ordinary cases; this tick covers the remainder.
  platformFactsTick = () => {
    const dpr = Number(window.devicePixelRatio) || 1;
    if (dpr !== lastDevicePixelRatio) {
      lastDevicePixelRatio = dpr;
      postFacts();
    }
  };
  postFacts();
  if (typeof window.addEventListener === 'function') {
    window.addEventListener('resize', postFacts);
  }
  if (window.visualViewport && typeof window.visualViewport.addEventListener === 'function') {
    window.visualViewport.addEventListener('resize', postFacts);
  }
  if (document && typeof document.addEventListener === 'function') {
    document.addEventListener('visibilitychange', postFacts);
  }
  if (typeof window.matchMedia === 'function') {
    addMediaChangeListener(window.matchMedia('(prefers-reduced-motion: reduce)'), postFacts);
  }
}

function cssColor(v) {
  // props carry ARGB as a signed int32 reinterpreting the u32
  const u = v >>> 0;
  const a = (u >>> 24) & 0xff;
  const r = (u >>> 16) & 0xff;
  const g = (u >>> 8) & 0xff;
  const b = u & 0xff;
  if (a === 255) return `rgb(${r},${g},${b})`;
  return `rgba(${r},${g},${b},${(a / 255).toFixed(3)})`;
}

function fontFor(size, bold) {
  return (bold ? '600 ' : '400 ') + size + 'px ' + FONT_STACK;
}

function lineHeight(size) {
  return size * 1.25;
}

function atoms(text) {
  const out = [];
  const re = /(\s+|[\u2e80-\u9fff\uf900-\ufaff\uff00-\uffef]|[^\s\u2e80-\u9fff\uf900-\uff00-\uffef]+)/g;
  let m;
  while ((m = re.exec(text)) !== null) out.push(m[0]);
  return out;
}

function wrapLines(ctx, text, maxW) {
  const lines = [];
  for (const para of String(text || '').split('\n')) {
    if (para === '') { lines.push(''); continue; }
    if (maxW <= 0 || ctx.measureText(para).width <= maxW) {
      lines.push(para);
      continue;
    }
    let cur = '';
    for (const atom of atoms(para)) {
      const trial = cur + atom;
      if (cur !== '' && ctx.measureText(trial.trimEnd()).width > maxW) {
        lines.push(cur.trimEnd());
        cur = atom.trimStart();
      } else {
        cur = trial;
      }
    }
    if (cur !== '') lines.push(cur.trimEnd());
  }
  return lines;
}

function roundRectPath(ctx, x, y, w, h, r) {
  r = Math.min(Math.max(0, r || 0), w / 2, h / 2);
  ctx.beginPath();
  if (r <= 0) {
    ctx.rect(x, y, w, h);
    return;
  }
  ctx.moveTo(x + r, y);
  ctx.arcTo(x + w, y, x + w, y + h, r);
  ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r);
  ctx.arcTo(x, y, x + w, y, r);
  ctx.closePath();
}

function drawRasterCommand(ctx, cmd) {
  switch (cmd.cmd) {
    case 'rect':
      ctx.fillStyle = cssColor(cmd.color);
      roundRectPath(ctx, cmd.x, cmd.y, cmd.w, cmd.h, cmd.radius || 0);
      ctx.fill();
      break;
    case 'text': {
      ctx.font = fontFor(cmd.size || 15, !!cmd.bold);
      ctx.fillStyle = cssColor(cmd.color);
      ctx.textBaseline = 'top';
      const lines = wrapLines(ctx, cmd.text, cmd.maxW || 0);
      const lh = lineHeight(cmd.size || 15);
      for (let i = 0; i < lines.length; i++) {
        ctx.fillText(lines[i], cmd.x, cmd.y + i * lh);
      }
      break;
    }
    case 'shape': {
      const legacyViewport = Number(cmd.viewport) || 24;
      const rawViewportW = Number(cmd.viewport_width);
      const rawViewportH = Number(cmd.viewport_height);
      const viewportW = Number.isFinite(rawViewportW) && rawViewportW > 0 ? rawViewportW : legacyViewport;
      const viewportH = Number.isFinite(rawViewportH) && rawViewportH > 0 ? rawViewportH : legacyViewport;
      const factor = Math.min(cmd.w / viewportW, cmd.h / viewportH);
      const width = viewportW * factor;
      const height = viewportH * factor;
      ctx.save();
      ctx.beginPath();
      ctx.rect(cmd.x, cmd.y, cmd.w, cmd.h);
      ctx.clip();
      ctx.translate(cmd.x + (cmd.w - width) / 2, cmd.y + (cmd.h - height) / 2);
      ctx.scale(factor, factor);
      ctx.fillStyle = cssColor(cmd.color);
      ctx.fill(new Path2D(cmd.path));
      ctx.restore();
      break;
    }
    case 'clipPush':
      ctx.save();
      ctx.beginPath();
      ctx.rect(cmd.x, cmd.y, cmd.w, cmd.h);
      ctx.clip();
      break;
    case 'clipPop':
      ctx.restore();
      break;
  }
}

function paintRaster(el, rec) {
  if (!(el instanceof HTMLCanvasElement)) return;
  const spec = rec.raster;
  const w = el.clientWidth;
  const h = el.clientHeight;
  if (!spec || w < 1 || h < 1) return;
  const dpr = window.devicePixelRatio || 1;
  const pixelW = Math.max(1, Math.round(w * dpr));
  const pixelH = Math.max(1, Math.round(h * dpr));
  if (el.width !== pixelW) el.width = pixelW;
  if (el.height !== pixelH) el.height = pixelH;
  const ctx = el.getContext('2d');
  const vw = Number(spec.viewport_width) || 0;
  const vh = Number(spec.viewport_height) || 0;
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.clearRect(0, 0, w, h);
  if (vw <= 0 || vh <= 0 || !Array.isArray(spec.commands)) return;
  const factor = Math.min(w / vw, h / vh);
  const paintedW = vw * factor;
  const paintedH = vh * factor;
  ctx.save();
  ctx.beginPath();
  ctx.rect(0, 0, w, h);
  ctx.clip();
  ctx.translate((w - paintedW) / 2, (h - paintedH) / 2);
  ctx.scale(factor, factor);
  // Raster payloads are hand-authorable protocol data, so malformed clip
  // balancing must not corrupt the canvas state for later paints. Extra pops
  // are ignored; missing pops are closed before the leaf's own state restore.
  let clipDepth = 0;
  for (const cmd of spec.commands) {
    if (cmd.cmd === 'clipPop' && clipDepth === 0) continue;
    drawRasterCommand(ctx, cmd);
    if (cmd.cmd === 'clipPush') clipDepth += 1;
    if (cmd.cmd === 'clipPop') clipDepth -= 1;
  }
  while (clipDepth > 0) {
    ctx.restore();
    clipDepth -= 1;
  }
  ctx.restore();
}

const rasterElements = new Map();
const rasterObserver = typeof ResizeObserver === 'undefined' ? null : new ResizeObserver(entries => {
  for (const entry of entries) {
    const rec = rasterElements.get(entry.target);
    if (rec) paintRaster(entry.target, rec);
  }
});

function syncRasterElement(rec) {
  if (rec.kind !== 'raster') return;
  rasterElements.set(rec.el, rec);
  if (rasterObserver) rasterObserver.observe(rec.el);
  paintRaster(rec.el, rec);
  requestAnimationFrame(() => {
    if (rasterElements.get(rec.el) === rec) paintRaster(rec.el, rec);
  });
}

function dropRasterElement(rec) {
  const dropTree = el => {
    const childRec = rasterElements.get(el);
    if (childRec) {
      if (rasterObserver) rasterObserver.unobserve(el);
      rasterElements.delete(el);
    }
    for (const child of Array.from(el.children || [])) dropTree(child);
  };
  dropTree(rec.el);
}

function propList(rec) {
  return Array.isArray(rec.props) ? rec.props : [];
}

function findProp(rec, type) {
  for (const p of propList(rec)) {
    if (p && p.type === type) return p;
  }
  return null;
}

function sizeOf(rec, type) {
  const p = findProp(rec, type);
  return p && p.size ? p.size : null;
}

function numProp(rec, type) {
  const p = findProp(rec, type);
  return p && typeof p.value === 'number' ? p.value : null;
}

function strProp(rec, type) {
  const p = findProp(rec, type);
  return p && typeof p.value === 'string' ? p.value : null;
}

function boolProp(rec, type) {
  const p = findProp(rec, type);
  return p ? p.value === true : false;
}

function shapeViewport(rec) {
  const square = numProp(rec, 'shape-viewport') || 24;
  const rect = findProp(rec, 'shape-viewport-size');
  const width = rect ? Number(rect.width) : NaN;
  const height = rect ? Number(rect.height) : NaN;
  if (Number.isFinite(width) && width > 0 && Number.isFinite(height) && height > 0) {
    return [width, height];
  }
  return [square, square];
}

// ---------------------------------------------------------------------------
// element construction: kind -> element with base styles. Props are applied
// separately and reapplied wholesale on every update.

function createElement(kind) {
  switch (kind) {
    case 'button': {
      const el = document.createElement('button');
      el.type = 'button';
      return el;
    }
    case 'text-input':
      return document.createElement('input');
    case 'text':
      return document.createElement('span');
    case 'raster':
      return document.createElement('canvas');
    case 'shape':
      return document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    default:
      return document.createElement('div');
  }
}

function baseStyles(el, rec) {
  const s = el.style;
  s.boxSizing = 'border-box';
  s.margin = '0';
  s.fontFamily = FONT_STACK;
  switch (rec.kind) {
    case 'column':
      s.display = 'flex';
      s.flexDirection = 'column';
      break;
    case 'row':
      s.display = 'flex';
      s.flexDirection = 'row';
      break;
    case 'overlay':
      // CSS zstack: grid stacking sizes the container to the largest
      // child and overlaps children in one cell.
      s.display = 'grid';
      break;
    case 'scroll': {
      const horizontal = strProp(rec, 'scroll-axis') === 'horizontal';
      s.display = 'flex';
      s.flexDirection = horizontal ? 'row' : 'column';
      if (horizontal) {
        s.overflowX = 'auto';
        s.overflowY = 'hidden';
        s.minWidth = '0';
      } else {
        s.overflowY = 'auto';
        s.minHeight = '0';
      }
      break;
    }
    case 'spacer':
      s.flexGrow = '1';
      s.flexShrink = '1';
      s.minWidth = '0';
      s.minHeight = '0';
      break;
    case 'button':
      s.border = 'none';
      s.padding = '0';
      s.cursor = 'pointer';
      s.font = 'inherit';
      break;
    case 'raster':
      s.display = 'block';
      break;
    case 'shape':
      s.display = 'block';
      s.width = '24px';
      s.height = '24px';
      s.flexShrink = '0';
      break;
    case 'text-input':
      // chrome belongs to props, same contract as the Apple .plain style
      // and the Android BasicTextField: strip the browser default border,
      // background and padding. The focus outline stays — focus indication
      // is behavior, not chrome, and removing it would hurt keyboard users.
      s.border = 'none';
      s.background = 'transparent';
      s.padding = '0';
      s.margin = '0';
      s.minWidth = '0';
      s.boxSizing = 'border-box';
      s.font = '15px ' + FONT_STACK;
      s.fontFamily = 'inherit';
      break;
    case 'text':
      // spans are flex/grid items when their parent is flex/grid; nothing
      // to do. white-space preserves intentional whitespace in source.
      s.whiteSpace = 'pre-wrap';
      break;
  }
  // overlay children share one grid cell
  const parent = nodes.get(rec.parent);
  if (parent && parent.kind === 'overlay') {
    s.gridArea = '1 / 1';
  }
}

// alignment mapping: dengui's SwiftUI-inspired alignment props -> flex/grid
const V_ALIGN = { top: 'flex-start', center: 'center', bottom: 'flex-end' };
const H_ALIGN = { leading: 'flex-start', center: 'center', trailing: 'flex-end' };
const Z_ALIGN = {
  topLeading: ['start', 'start'], top: ['start', 'center'], topTrailing: ['start', 'end'],
  leading: ['center', 'start'], center: ['center', 'center'], trailing: ['center', 'end'],
  bottomLeading: ['end', 'start'], bottom: ['end', 'center'], bottomTrailing: ['end', 'end'],
};

function applySizeProps(el, rec) {
  const s = el.style;
  const parent = nodes.get(rec.parent);
  const parentKind = parent ? parent.kind : 'column';
  const w = sizeOf(rec, 'width');
  const h = sizeOf(rec, 'height');
  // fill along a flex parent's main axis becomes flex-grow; on the cross
  // axis it becomes self-stretch. Outside flex parents it is a percentage.
  if (w) {
    if (w.type === 'px') {
      s.width = w.value + 'px';
      s.flexShrink = '0';
    } else if (w.type === 'fill') {
      if (parentKind === 'row') {
        s.flexGrow = '1';
        s.minWidth = '0';
      } else if (parentKind === 'column' || parentKind === 'scroll') {
        s.alignSelf = 'stretch';
      } else {
        s.width = '100%';
      }
    } else if (w.type === 'fraction') {
      s.width = (Math.max(0, Math.min(1, w.value)) * 100) + '%';
    }
  }
  if (h) {
    if (h.type === 'px') {
      s.height = h.value + 'px';
      s.flexShrink = '0';
    } else if (h.type === 'fill') {
      if (parentKind === 'column' || parentKind === 'scroll') {
        s.flexGrow = '1';
        s.minHeight = '0';
      } else if (parentKind === 'row') {
        s.alignSelf = 'stretch';
      } else {
        s.height = '100%';
      }
    } else if (h.type === 'fraction') {
      s.height = (Math.max(0, Math.min(1, h.value)) * 100) + '%';
    }
  }
}

function applyProps(el, rec) {
  // updates carry the complete prop set, so reset everything we own and
  // reapply — the mirror never has to compute style diffs.
  el.removeAttribute('style');
  el.removeAttribute('data-testid');
  el.removeAttribute('role');
  el.removeAttribute('aria-label');
  baseStyles(el, rec);
  const s = el.style;
  applySizeProps(el, rec);

  const maxWidth = numProp(rec, 'max-width');
  const normalizedMaxWidth = maxWidth === null ? null : Math.max(0, maxWidth);
  const rawMinWidth = numProp(rec, 'min-width');
  const normalizedMinWidth = rawMinWidth === null ? null : Math.max(0, rawMinWidth);
  if (normalizedMinWidth !== null) {
    s.minWidth = (normalizedMaxWidth === null ? normalizedMinWidth : Math.min(normalizedMinWidth, normalizedMaxWidth)) + 'px';
  }
  if (normalizedMaxWidth !== null) s.maxWidth = normalizedMaxWidth + 'px';
  const maxHeight = numProp(rec, 'max-height');
  const normalizedMaxHeight = maxHeight === null ? null : Math.max(0, maxHeight);
  const rawMinHeight = numProp(rec, 'min-height');
  const normalizedMinHeight = rawMinHeight === null ? null : Math.max(0, rawMinHeight);
  if (normalizedMinHeight !== null) {
    s.minHeight = (normalizedMaxHeight === null ? normalizedMinHeight : Math.min(normalizedMinHeight, normalizedMaxHeight)) + 'px';
  }
  if (normalizedMaxHeight !== null) s.maxHeight = normalizedMaxHeight + 'px';
  const gap = numProp(rec, 'gap');
  if (gap !== null) s.gap = gap + 'px';
  const padding = numProp(rec, 'padding');
  if (padding !== null) s.padding = padding + 'px';
  const padTop = numProp(rec, 'padding-top');
  if (padTop !== null) s.paddingTop = padTop + 'px';
  const padLeading = numProp(rec, 'padding-leading');
  if (padLeading !== null) s.paddingInlineStart = padLeading + 'px';
  const padBottom = numProp(rec, 'padding-bottom');
  if (padBottom !== null) s.paddingBottom = padBottom + 'px';
  const padTrailing = numProp(rec, 'padding-trailing');
  if (padTrailing !== null) s.paddingInlineEnd = padTrailing + 'px';
  const layoutWeight = numProp(rec, 'layout-weight');
  if (layoutWeight !== null) {
    // Weight overrides the implicit flexible behavior of spacer/Fill. CSS
    // flex-grow is exactly proportional, so no host approximation is needed.
    s.flexGrow = String(Math.max(0, layoutWeight));
    const parent = nodes.get(rec.parent);
    if (parent && parent.kind === 'row' && normalizedMinWidth === null) s.minWidth = '0';
    if (parent && (parent.kind === 'column' || parent.kind === 'scroll') && normalizedMinHeight === null) s.minHeight = '0';
  }
  const offset = findProp(rec, 'offset');
  if (offset) {
    const x = typeof offset.x === 'number' ? offset.x : 0;
    const y = typeof offset.y === 'number' ? offset.y : 0;
    if (x !== 0 || y !== 0) s.transform = `translate(${x}px, ${y}px)`;
  }
  const fontSize = numProp(rec, 'font-size');
  if (fontSize !== null) s.fontSize = fontSize + 'px';
  if (boolProp(rec, 'bold')) s.fontWeight = '600';
  if (boolProp(rec, 'strikethrough')) s.textDecoration = 'line-through';
  const fg = findProp(rec, 'color');
  if (fg) s.color = cssColor(fg.value);
  const bg = findProp(rec, 'background');
  if (bg) s.background = cssColor(bg.value);
  const radius = numProp(rec, 'corner-radius');
  if (radius !== null) {
    s.borderRadius = radius + 'px';
    if (bg) s.overflow = 'hidden';
  }
  const blur = numProp(rec, 'backdrop-blur');
  if (blur !== null) s.backdropFilter = `blur(${blur}px)`;
  if (boolProp(rec, 'fade-transition')) s.transition = 'opacity 180ms ease-in-out';

  // alignment props
  const ha = findProp(rec, 'hstack-alignment');
  if (ha && V_ALIGN[ha.value]) s.alignItems = V_ALIGN[ha.value];
  const va = findProp(rec, 'vstack-alignment');
  if (va && H_ALIGN[va.value]) s.alignItems = H_ALIGN[va.value];
  const za = findProp(rec, 'zstack-alignment');
  if (za && Z_ALIGN[za.value]) {
    const [block, inline] = Z_ALIGN[za.value];
    s.placeItems = `${block} ${inline}`;
  }

  // agent/affordance metadata
  const testId = strProp(rec, 'test-id');
  if (testId) el.setAttribute('data-testid', testId);
  const role = strProp(rec, 'semantic-role');
  if (role) el.setAttribute('role', role);
  const aria = strProp(rec, 'accessibility-label');
  if (aria) el.setAttribute('aria-label', aria);
  const hint = strProp(rec, 'accessibility-hint');
  if (hint) el.setAttribute('aria-description', hint);

  // text content for leaf kinds
  if (rec.kind === 'text' || rec.kind === 'button') {
    if (el.textContent !== rec.text) el.textContent = rec.text;
  }

  // SVG vector shape. `preserveAspectRatio="xMidYMid meet"` is exactly the
  // portable contract: uniform aspect-fit plus centering, never stretch.
  if (rec.kind === 'shape') {
    const [viewportW, viewportH] = shapeViewport(rec);
    el.setAttribute('viewBox', `0 0 ${viewportW} ${viewportH}`);
    el.setAttribute('preserveAspectRatio', 'xMidYMid meet');
    let path = el.firstElementChild;
    if (!path) {
      path = document.createElementNS('http://www.w3.org/2000/svg', 'path');
      path.setAttribute('fill', 'currentColor');
      el.appendChild(path);
    }
    if (path.getAttribute('d') !== rec.text) path.setAttribute('d', rec.text);
  }

  // input specifics
  if (rec.kind === 'text-input') {
    const placeholder = strProp(rec, 'placeholder');
    if (placeholder !== null) el.placeholder = placeholder;
    s.caretColor = boolProp(rec, 'caret-hidden') ? 'transparent' : 'auto';
    // Only creation initializes the native value. Later writes must go
    // through echo/reset reconciliation at the end of an op batch; writing
    // here would destroy input typed after that batch was produced.
    if (!el.__dengControlledInputInitialized) {
      el.value = rec.text;
      el.__dengControlledInputInitialized = true;
      el.__dengAuthoritativeText = rec.text;
      el.__dengPendingEchoes = [];
      el.__dengInputGeneration = 0;
    }
  }

  // focus management: the model owns focus as a prop
  if (boolProp(rec, 'focused') && document.activeElement !== el) {
    el.focus();
  }
}

// The viewport fact is the scroll element's visible height (clientHeight) on
// every scroll axis; a horizontal scroller reports its cross-axis height,
// never its width. Update ops rewire events on every patch; when the handler
// id is unchanged the existing observer and last reported height are kept,
// because a fresh observer would re-post the same height to the model.
function wireViewportEvent(el, handler, api) {
  if (el.__dengViewportCleanup && el.__dengViewportHandler === handler) {
    el.__dengViewportApi = api;
    return;
  }
  cleanupViewportEvent(el);
  const token = {};
  el.__dengViewportToken = token;
  el.__dengViewportHandler = handler;
  el.__dengViewportApi = api;
  let lastHeight = null;
  const post = () => {
    // a deferred post from a cleaned-up wiring must not fire
    if (el.__dengViewportToken !== token) return;
    const height = el.clientHeight;
    if (height > 0 && height !== lastHeight) {
      lastHeight = height;
      el.__dengViewportApi.deng_ui_event(handler, String(height));
    }
  };
  if (typeof ResizeObserver !== 'undefined') {
    const observer = new ResizeObserver(post);
    observer.observe(el);
    el.__dengViewportCleanup = () => observer.disconnect();
  } else {
    window.addEventListener('resize', post);
    el.__dengViewportCleanup = () => window.removeEventListener('resize', post);
  }
  setTimeout(post, 0);
}

function cleanupViewportEvent(el) {
  if (el.__dengViewportCleanup) {
    el.__dengViewportCleanup();
    el.__dengViewportCleanup = null;
  }
  el.__dengViewportToken = null;
  el.__dengViewportHandler = null;
  el.__dengViewportApi = null;
}

function cleanupViewportEventTree(el) {
  cleanupViewportEvent(el);
  if (el.querySelectorAll) {
    for (const child of el.querySelectorAll('*')) {
      cleanupViewportEvent(child);
    }
  }
}

// ---------------------------------------------------------------------------
// controlled text input reconciliation. Browser input elements own their
// transient editing state; MoonBit owns the authoritative text. Every local
// committed candidate is an echo until an applied op batch acknowledges it.
// A batch with no ops is still a sync point: typing can cancel itself out
// before the core pulls, in which case reconciliation emits no text diff.

var inputSequence = 0;

function inputEchoes(el) {
  if (!Array.isArray(el.__dengPendingEchoes)) el.__dengPendingEchoes = [];
  return el.__dengPendingEchoes;
}

function postInputCandidate(el, handler, api) {
  const value = el.value;
  const generation = el.__dengInputGeneration || 0;
  // compositionend is followed by an input event for the same committed text
  // in several browsers. Suppress only exact consecutive duplicates within
  // one authoritative generation; after any op batch the same string may be
  // a meaningful new candidate and must cross the bridge again.
  if (
    el.__dengLastPostedInput === value &&
    el.__dengLastPostedInputGeneration === generation
  ) {
    return;
  }
  el.__dengLastPostedInput = value;
  el.__dengLastPostedInputGeneration = generation;
  inputSequence += 1;
  inputEchoes(el).push({ seq: inputSequence, value });
  api.deng_ui_event(handler, value);
}

function reconcileControlledInput(rec, coreInputSeq) {
  const el = rec.el;
  if (!el) return;
  const echoes = inputEchoes(el);
  el.__dengInputGeneration = (el.__dengInputGeneration || 0) + 1;
  const authoritative = rec.text;
  const authoritativeChanged = el.__dengAuthoritativeText !== authoritative;
  el.__dengAuthoritativeText = authoritative;
  let latestProcessed = -1;
  for (let i = echoes.length - 1; i >= 0; i--) {
    if (echoes[i].seq <= coreInputSeq) {
      latestProcessed = i;
      break;
    }
  }
  if (latestProcessed >= 0) {
    if (echoes[latestProcessed].value === authoritative) {
      // Acknowledged echo: retire it and every older in-flight echo, but never
      // rewrite the control — later local input may already extend that value.
      echoes.splice(0, latestProcessed + 1);
      return;
    }
    // The newest processed echo did not survive as the authoritative value,
    // so this is a rejection/reset/transform rather than an acknowledgement.
    echoes.length = 0;
    if (el.__dengComposing) return;
    if (el.value !== authoritative) el.value = authoritative;
    return;
  }
  // A batch produced before this input's first echo reached the core is not
  // evidence of rejection. Only an independently changed authoritative value
  // is a reset in that case.
  if (!authoritativeChanged) return;
  echoes.length = 0;
  if (el.__dengComposing) return;
  if (el.value !== authoritative) el.value = authoritative;
}

function reconcileControlledInputs(touched, coreInputSeq) {
  const touchedSet = new Set(touched);
  for (const rec of nodes.values()) {
    if (rec.kind !== 'text-input') continue;
    const echoes = inputEchoes(rec.el);
    if (touchedSet.has(rec) || echoes.length > 0) {
      reconcileControlledInput(rec, coreInputSeq);
    }
  }
}

function wireEvents(el, rec, api) {
  let viewportHandler = null;
  let inputHandler = null;
  let submitHandler = null;
  el.onclick = null;
  el.oninput = null;
  el.onkeydown = null;
  el.oncompositionstart = null;
  el.oncompositionend = null;
  el.onmouseenter = null;
  el.onmouseleave = null;
  el.onscroll = null;
  for (const pair of Array.isArray(rec.on) ? rec.on : []) {
    if (!Array.isArray(pair)) continue;
    const [name, handler] = pair;
    if (name === 'click') {
      el.onclick = (e) => {
        e.stopPropagation();
        api.deng_ui_event(handler, '');
      };
    } else if (name === 'hover') {
      el.onmouseenter = () => api.deng_ui_event(handler, 'true');
      el.onmouseleave = () => api.deng_ui_event(handler, 'false');
    } else if (name === 'scroll') {
      el.onscroll = () => api.deng_ui_event(
        handler,
        String(strProp(rec, 'scroll-axis') === 'horizontal' ? el.scrollLeft : el.scrollTop),
      );
    } else if (name === 'viewport') {
      viewportHandler = handler;
    } else if (name === 'input') {
      inputHandler = handler;
    } else if (name === 'submit') {
      submitHandler = handler;
    }
  }
  if (rec.kind === 'text-input') {
    // Composition state lives on the element because update ops rewire these
    // closures while an IME session may already be active.
    el.oncompositionstart = () => {
      el.__dengComposing = true;
    };
    el.oncompositionend = () => {
      el.__dengComposing = false;
      if (inputHandler !== null) postInputCandidate(el, inputHandler, api);
    };
    if (inputHandler !== null) {
      el.oninput = (e) => {
        if (el.__dengComposing || (e && e.isComposing)) return;
        postInputCandidate(el, inputHandler, api);
      };
    }
    if (submitHandler !== null) {
      el.onkeydown = (e) => {
        if (e.key === 'Enter' && !e.isComposing && !el.__dengComposing) {
          api.deng_ui_event(submitHandler, '');
        }
      };
    }
  }
  if (viewportHandler === null) {
    cleanupViewportEvent(el);
  } else {
    wireViewportEvent(el, viewportHandler, api);
  }
}

// ---------------------------------------------------------------------------
// op application. Indices refer to the parent's ordered children; since the
// mapping is 1:1, insertion is exact.

function insertAt(parentEl, el, index) {
  // Op indices are post-removal. Choose the reference child only after
  // detaching an already-connected node; otherwise forward moves count the
  // node itself and land one position early.
  el.remove();
  const children = parentEl.children;
  if (index >= children.length) {
    parentEl.appendChild(el);
  } else {
    parentEl.insertBefore(el, children[index]);
  }
}

function parentElement(rec, parentId) {
  if (parentId === 0) return rootEl;
  const parent = nodes.get(parentId);
  return parent ? parent.el : rootEl;
}

function applyOps(doc, api) {
  if (!doc || !Array.isArray(doc.ops)) return;
  const anchored = [];
  const touchedInputs = [];
  const coreInputSeq = typeof doc.input_seq === 'number' ? doc.input_seq : inputSequence;
  for (const op of doc.ops) {
    if (!op) continue;
    switch (op.op) {
      case 'create': {
        const rec = {
          id: op.id,
          parent: op.parent,
          index: op.index,
          kind: op.kind,
          key: op.key || '',
          text: op.text || '',
          raster: op.raster || null,
          props: op.props || [],
          on: op.on || [],
          el: null,
        };
        rec.el = createElement(rec.kind);
        nodes.set(rec.id, rec);
        applyProps(rec.el, rec);
        wireEvents(rec.el, rec, api);
        syncRasterElement(rec);
        insertAt(parentElement(rec, rec.parent), rec.el, rec.index);
        if (rec.kind === 'scroll' && boolProp(rec, 'anchor-bottom')) anchored.push(rec);
        if (rec.kind === 'text-input') touchedInputs.push(rec);
        break;
      }
      case 'update': {
        const rec = nodes.get(op.id);
        if (!rec) break;
        rec.props = op.props || [];
        rec.text = op.text || '';
        rec.raster = op.raster || null;
        rec.on = op.on || [];
        applyProps(rec.el, rec);
        wireEvents(rec.el, rec, api);
        syncRasterElement(rec);
        if (rec.kind === 'scroll' && boolProp(rec, 'anchor-bottom')) anchored.push(rec);
        if (rec.kind === 'text-input') touchedInputs.push(rec);
        break;
      }
      case 'move': {
        const rec = nodes.get(op.id);
        if (!rec) break;
        rec.parent = op.parent;
        rec.index = op.index;
        insertAt(parentElement(rec, rec.parent), rec.el, rec.index);
        break;
      }
      case 'remove': {
        const rec = nodes.get(op.id);
        if (!rec) break;
        cleanupViewportEventTree(rec.el);
        dropRasterElement(rec);
        rec.el.remove();
        // drop every record whose element is no longer connected
        for (const [id, r] of nodes) {
          if (!r.el.isConnected) nodes.delete(id);
        }
        break;
      }
    }
  }
  reconcileControlledInputs(touchedInputs, coreInputSeq);
  for (const rec of anchored) {
    if (strProp(rec, 'scroll-axis') === 'horizontal') continue;
    // bottom-anchored scroll: when content is short it hugs the bottom
    // (margin-top:auto on the first child — flex-end would clip overflow);
    // when it overflows we pin the viewport to the newest content.
    const first = rec.el.firstElementChild;
    if (first) first.style.marginTop = 'auto';
    rec.el.scrollTop = rec.el.scrollHeight;
  }
}

// ---------------------------------------------------------------------------
// main: load the bundle, pump ops while dirty. rAF is the right cadence —
// the shell only repaints when visible, and events wake the pump naturally
// because they dirty the tree synchronously.

async function main() {
  const api = await import('./bundle.js');
  installPlatformFacts(api);

  function pump() {
    if (platformFactsTick) platformFactsTick();
    if (api.deng_dirty()) {
      const doc = JSON.parse(api.deng_ops());
      applyOps(doc, api);
    }
    requestAnimationFrame(pump);
  }
  pump();
}

main();
