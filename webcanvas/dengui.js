// dengui web canvas shell — the dumb painter.
//
// Architecture: everything semantic lives in the MoonBit bundle
// (layout, hit testing, state). This file only:
//   - measures text when asked (dengui_measure, installed before load)
//   - paints display lists pulled from the bundle as JSON
//   - forwards pointer, wheel and keyboard events
//   - positions the native input overlay (IME, selection, keybindings
//     come free from the platform — that is why it is a real <input>)
//
// The shell never hit-tests, never measures layout, never decides.

import { createAudioService } from './audio.js';

// ---------------------------------------------------------------------------
// measure: canvas 2D measureText + explicit line wrapping.
// Widths come from the canvas; heights are line-count × line-height.
// Measure and paint share wrapLines so they can never disagree.

const measureCanvas = document.createElement('canvas');
const mctx = measureCanvas.getContext('2d');

const FONT_STACK = '-apple-system, system-ui, "Segoe UI", Roboto, "PingFang SC", "Hiragino Sans GB", "Microsoft YaHei", sans-serif';

function fontFor(size, bold) {
  return (bold ? '600 ' : '400 ') + size + 'px ' + FONT_STACK;
}

function lineHeight(size) {
  return size * 1.25;
}

// Break text into wrappable atoms: whitespace runs, single CJK chars,
// or maximal non-space non-CJK runs (words).
function atoms(text) {
  const out = [];
  const re = /(\s+|[\u2e80-\u9fff\uf900-\ufaff\uff00-\uffef]|[^\s\u2e80-\u9fff\uf900-\uff00-\uffef]+)/g;
  let m;
  while ((m = re.exec(text)) !== null) out.push(m[0]);
  return out;
}

function wrapLines(ctx, text, maxW) {
  const lines = [];
  for (const para of text.split('\n')) {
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

function measureText(text, size, bold, maxW) {
  mctx.font = fontFor(size, bold);
  const lines = wrapLines(mctx, text, maxW);
  let w = 0;
  for (const line of lines) {
    w = Math.max(w, mctx.measureText(line).width);
  }
  return { w, h: lines.length * lineHeight(size), lines };
}

// The bundle calls this synchronously through FFI. Protocol shared with
// the native shells: fixed-point ×64 integers, packed as "w64,h64".
globalThis.dengui_measure = function (text, size, bold, maxW) {
  const m = measureText(text, size, bold !== 0, maxW);
  // round UP: a measure that errs small causes wrapping and clipping
  // downstream, a measure that errs big is invisible slack
  return Math.ceil(m.w * 64) + ',' + Math.ceil(m.h * 64);
};

// ---------------------------------------------------------------------------

function cssColor(c) {
  const a = (c >>> 24) & 0xff;
  const r = (c >>> 16) & 0xff;
  const g = (c >>> 8) & 0xff;
  const b = c & 0xff;
  if (a === 255) return 'rgb(' + r + ',' + g + ',' + b + ')';
  return 'rgba(' + r + ',' + g + ',' + b + ',' + (a / 255).toFixed(3) + ')';
}

function roundRectPath(ctx, x, y, w, h, r) {
  r = Math.min(r, w / 2, h / 2);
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

async function main() {
  const root = document.getElementById('app');
  const canvas = document.createElement('canvas');
  const input = document.createElement('input');
  input.type = 'text';
  input.style.position = 'absolute';
  input.style.display = 'none';
  input.style.boxSizing = 'border-box';
  canvas.style.position = 'absolute';
  canvas.style.inset = '0';
  // anchor absolutely-positioned children without clobbering the
  // page's own positioning of the mount point (fixed, flex item, …)
  if (getComputedStyle(root).position === 'static') {
    root.style.position = 'relative';
  }
  root.appendChild(canvas);
  root.appendChild(input);

  // install measure before the bundle evaluates: extern "js" bindings
  // resolve their host references at module load time
  const api = await import('./bundle.js');
  const audio = createAudioService(api, () => pull());

  const ctx = canvas.getContext('2d');
  let dpr = 1;

  function resize() {
    dpr = window.devicePixelRatio || 1;
    const w = root.clientWidth;
    const h = root.clientHeight;
    canvas.width = Math.round(w * dpr);
    canvas.height = Math.round(h * dpr);
    canvas.style.width = w + 'px';
    canvas.style.height = h + 'px';
    pull();
  }

  function paint(commands) {
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, canvas.width / dpr, canvas.height / dpr);
    for (const cmd of commands) {
      switch (cmd.cmd) {
        case 'rect':
          ctx.fillStyle = cssColor(cmd.color);
          roundRectPath(ctx, cmd.x, cmd.y, cmd.w, cmd.h, cmd.radius || 0);
          ctx.fill();
          break;
        case 'text': {
          ctx.font = fontFor(cmd.size, !!cmd.bold);
          ctx.fillStyle = cssColor(cmd.color);
          ctx.textBaseline = 'top';
          const lines = wrapLines(ctx, cmd.text, cmd.maxW);
          const lh = lineHeight(cmd.size);
          for (let i = 0; i < lines.length; i++) {
            ctx.fillText(lines[i], cmd.x, cmd.y + i * lh);
          }
          break;
        }
        case 'shape': {
          // Vector shape: SVG path data in a square or explicitly rectangular
          // authoring viewport, aspect-fit and centered inside the target
          // rect. Path2D parses the same `d` format the framework emits, so
          // the web needs no parser of its own.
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
  }

  function syncInput(spec) {
    if (!spec) {
      input.style.display = 'none';
      return;
    }
    input.style.display = '';
    input.style.left = spec.x + 'px';
    input.style.top = spec.y + 'px';
    input.style.width = spec.w + 'px';
    input.style.height = spec.h + 'px';
    input.placeholder = spec.placeholder || '';
    if (input.value !== spec.value) input.value = spec.value;
    if (spec.focused && document.activeElement !== input) input.focus();
  }

  function pull() {
    const w = root.clientWidth;
    const h = root.clientHeight;
    if (w < 2 || h < 2) return;
    const frame = JSON.parse(api.deng_frame(w, h));
    paint(frame.commands);
    syncInput(frame.input);
    // Geometry facts discovered during that pull (notably viewport height)
    // are applied only after the frame is produced. If they invalidated the
    // model, schedule the corrected frame instead of leaving the just-painted
    // stale viewport on screen until the next user input.
    if (api.deng_dirty && api.deng_dirty() !== 0) {
      requestAnimationFrame(pull);
    }
  }

  function point(e) {
    const r = canvas.getBoundingClientRect();
    return [e.clientX - r.left, e.clientY - r.top];
  }

  canvas.addEventListener('mousedown', e => {
    const [x, y] = point(e);
    if (document.activeElement === input) input.blur();
    api.deng_tap(x, y);
    if (audio) audio.sync();
    pull();
  });

  function forwardPointerMove(e) {
    if (!api.deng_pointer_move) return;
    const [x, y] = point(e);
    if (api.deng_pointer_move(x, y) !== 0) pull();
  }

  canvas.addEventListener('mousemove', forwardPointerMove);
  input.addEventListener('mousemove', forwardPointerMove);

  root.addEventListener('mouseleave', () => {
    if (!api.deng_pointer_move) return;
    if (api.deng_pointer_move(-1, -1) !== 0) pull();
  });

  canvas.addEventListener('wheel', e => {
    e.preventDefault();
    const [x, y] = point(e);
    if (api.deng_wheel_xy) {
      api.deng_wheel_xy(x, y, e.deltaX, e.deltaY);
    } else {
      api.deng_wheel(x, y, e.deltaY);
    }
    if (audio) audio.sync();
    pull();
  }, { passive: false });

  input.addEventListener('input', () => {
    api.deng_input(input.value);
    if (audio) audio.sync();
    pull();
  });

  input.addEventListener('keydown', e => {
    if (e.key === 'Enter' && api.deng_submit) {
      api.deng_submit();
      if (audio) audio.sync();
      pull();
      e.preventDefault();
    }
    e.stopPropagation();
  });

  input.addEventListener('focus', () => {
    if (api.deng_input_focused) api.deng_input_focused();
  });

  const KEY_NAMES = {
    ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right',
    Enter: 'enter', Escape: 'escape', ' ': 'space', Tab: 'tab',
    Backspace: 'backspace', Delete: 'delete',
  };

  window.addEventListener('keydown', e => {
    if (!api.deng_key) return;
    if (document.activeElement === input) return;
    let name = KEY_NAMES[e.key];
    if (!name && e.key.length === 1) name = e.key.toLowerCase();
    if (!name) return;
    if (e.key.startsWith('Arrow') || e.key === ' ') e.preventDefault();
    api.deng_key(name);
    if (audio) audio.sync();
    pull();
  });

  window.addEventListener('resize', resize);

  // tick is app policy: the entry exports its interval, the shell
  // provides the mechanism. No export, no timer.
  if (api.deng_tick_interval_ms && api.deng_tick) {
    const ms = api.deng_tick_interval_ms();
    if (ms > 0) {
      setInterval(() => {
        api.deng_tick();
        if (audio) audio.sync();
        pull();
      }, ms);
    }
  }

  resize();
  pull();
}

main();
