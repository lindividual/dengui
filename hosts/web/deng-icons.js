// Offline semantic vector icons on a 24-unit stroke grid plus a shared
// SVG icon primitive. No icon font or remote assets are needed.
const CIRCLE = 'M12 2.5a9.5 9.5 0 1 1 0 19 9.5 9.5 0 1 1 0-19Z';

export const SYMBOLS = Object.freeze({
  sparkles: 'M10 5q.6 7 8 8-7 1-8 8-1-7-8-8 7-1 8-8Z M18 2v6m-3-3h6',
  person: 'M12 3a4.2 4.2 0 1 1 0 8.4A4.2 4.2 0 0 1 12 3Z M4 21c0-8.4 16-8.4 16 0',
  globe: CIRCLE + ' M2.5 12h19 M12 2.5c-6 4.8-6 14.2 0 19 6-4.8 6-14.2 0-19Z',
  buildings: 'M3 21V3h11v18m0-13h7v13H3 M7 7h3m-3 4h3m-3 4h3m7-3h.4m-.4 4h.4',
  chat: 'M6 4h12a3.5 3.5 0 0 1 3.5 3.5v7A3.5 3.5 0 0 1 18 18H10l-6 3v-4a4 4 0 0 1-1.5-3V7.5A3.5 3.5 0 0 1 6 4Z M7 9h10m-10 4h6',
  wrench: 'M20.8 6.4l-4.2 4.2-3.2-3.2 4.2-4.2a6 6 0 0 0-7.7 7.5l-6.4 6.4a2.4 2.4 0 0 0 3.4 3.4l6.4-6.4a6 6 0 0 0 7.5-7.7Z',
  sign_out: 'M10 3H4v18h6m-1-9h12m-5-5 5 5-5 5',
  search: 'M10.5 3a7.5 7.5 0 1 1 0 15 7.5 7.5 0 1 1 0-15Z M16 16l5 5',
  check: 'M4 12.5 9.4 18 20 6',
  refresh: 'M20 9a8.6 8.6 0 1 0-.1 6M20 4v5h-5',
  info: CIRCLE + ' M11 11h1v5m-1.5 0h3M12 7.5v.2',
  warning: 'M10.5 4a1.7 1.7 0 0 1 3 0l8 14a1.6 1.6 0 0 1-1.5 2.5H4A1.6 1.6 0 0 1 2.5 18Z M12 9v4.5m0 3v.1',
  shield: 'M12 2 4 5v6q0 7.3 8 11 8-3.7 8-11V5Z M8.5 11.6l2.5 2.5 4.8-5',
  clock: CIRCLE + ' M12 6.5V12l4 2.5',
  home: 'M2 11 12 2.7 22 11m-17.5-2v12H10v-7h4v7h5.5V9',
  bookmark: 'M5 5q0-2 2-2h10q2 0 2 2v16l-7-4.7L5 21Z',
  settings: 'M10 2.5h4l.5 2.2 2.3 1.4 2.3-.6 2 3.5-1.8 1.7v2.6l1.8 1.7-2 3.5-2.3-.6-2.3 1.4-.5 2.2h-4l-.5-2.2-2.3-1.4-2.3.6-2-3.5 1.8-1.7v-2.6L2.9 9l2-3.5 2.3.6 2.3-1.4Z M12 8.5a3.5 3.5 0 1 1 0 7 3.5 3.5 0 1 1 0-7Z',
  heart: 'M12 21Q2.5 14 2.5 9A5.3 5.3 0 0 1 12 5.8 5.3 5.3 0 0 1 21.5 9Q21.5 14 12 21Z',
  plus: 'M12 4v16M4 12h16',
  trash: 'M3 6h18m-12 0V3h6v3M6 6l1 15h10l1-15m-8 4 .4 7m3.6-7-.4 7',
  calendar: 'M3.5 5.5h17v15h-17Zm0 5h17M8 3v5m8-5v5',
  mail: 'M2.5 5h19v14h-19Zm0 .5L12 13l9.5-7.5',
});

const symbolTemplates = new Map();
const MAX_ICON_CACHE = 256;

export function isSafeSvgPath(d) {
  return typeof d === 'string' &&
    d.length > 0 &&
    d.length <= 2048 &&
    /[Mm]/.test(d) &&
    /^[a-zA-Z0-9 .,\-+\t\n\r]+$/.test(d);
}

export function isLocalAsset(src) {
  return typeof src === 'string' &&
    src.length > 0 &&
    src.length <= 512 &&
    !src.startsWith('/') &&
    !src.includes('..') &&
    !src.includes('//') &&
    /^[a-zA-Z0-9./\-_]+$/.test(src);
}

export function createSvgIcon(pathData, cls = 'du-icon') {
  const el = document.createElement('span');
  el.className = cls;
  el.setAttribute('aria-hidden', 'true');
  if (!pathData) return el;
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('viewBox', '0 0 24 24');
  svg.setAttribute('focusable', 'false');
  const path = document.createElementNS(svg.namespaceURI, 'path');
  path.setAttribute('d', pathData);
  svg.append(path);
  el.append(svg);
  return el;
}

export function createImageIcon(src, cls = 'du-icon') {
  const el = document.createElement('span');
  el.className = cls;
  el.setAttribute('aria-hidden', 'true');
  if (!isLocalAsset(src)) return el;
  const img = document.createElement('img');
  img.src = src;
  img.alt = '';
  img.decoding = 'async';
  el.append(img);
  return el;
}

export function symbol(name) {
  const template = symbolTemplates.get(name);
  if (template) return template.cloneNode(true);
  let el;
  if (typeof name === 'string' && name.startsWith('svg:')) {
    const d = name.slice(4);
    el = createSvgIcon(isSafeSvgPath(d) ? d : null, 'du-icon');
  } else if (typeof name === 'string' && name.startsWith('asset:')) {
    el = createImageIcon(name.slice(6), 'du-icon');
  } else {
    const pathData = Object.hasOwn(SYMBOLS, name) ? SYMBOLS[name] : null;
    el = createSvgIcon(pathData, 'du-icon');
  }
  if (symbolTemplates.size >= MAX_ICON_CACHE) {
    symbolTemplates.delete(symbolTemplates.keys().next().value);
  }
  symbolTemplates.set(name, el.cloneNode(true));
  return el;
}

export function checkmark() {
  const icon = symbol('check');
  icon.classList.add('du-checkmark');
  return icon;
}
