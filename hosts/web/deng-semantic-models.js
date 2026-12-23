// Shared semantic DOM helpers, throttle primitives, and pure field/shortcut
// utilities extracted from deng-semantic.js to mirror Apple/Android host layout.
import { paint } from './deng-composition.js';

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
export const defaultText = (key) => fallback[key] ?? key;

export function node(tag, cls, text) {
  const el = document.createElement(tag);
  if (cls) el.className = cls;
  if (text != null) el.textContent = text;
  return el;
}

export function button(label, click, cls = 'du-button') {
  const el = node('button', cls, label);
  el.type = 'button';
  el.addEventListener('click', () => { if (el.isConnected) click(); });
  return el;
}

export const columnMin = n => 'max(' + n + 'px, ' + n / 16 + 'rem)';

export const CURVES = { Linear: 'linear', EaseOut: 'ease-out', EaseInOut: 'ease-in-out' };

export function cloneInertNode(source) {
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

// The core has resolved the scope chain. Web uses the solid preset even
// when another host can provide an interactive glass surface.
export function applyButtonStyle(el, b, fallback) {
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

export function fieldInputType(item) {
  if (item.secure) return 'password';
  if (item.keyboard === 'email') return 'email';
  if (item.keyboard === 'url') return 'url';
  if (item.keyboard === 'phone') return 'tel';
  return 'text';
}

export function fieldInputMode(item) {
  if (item.keyboard === 'email') return 'email';
  if (item.keyboard === 'number') return 'numeric';
  if (item.keyboard === 'decimal') return 'decimal';
  if (item.keyboard === 'phone') return 'tel';
  if (item.keyboard === 'url') return 'url';
  return null;
}

export function normalizeShortcutKey(k) {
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

export function isTextInputElement(el) {
  if (!el || typeof el !== 'object') return false;
  const tag = String(el.tagName || el.localName || '').toUpperCase();
  if (tag === 'TEXTAREA') return true;
  if (tag === 'INPUT') {
    const t = String(el.type || 'text').toLowerCase();
    return !['button', 'checkbox', 'radio', 'range', 'submit', 'reset'].includes(t);
  }
  return Boolean(el.isContentEditable);
}
