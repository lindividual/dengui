// Web CustomSlot renderer for demos/hybrid_wave (`dengui.json`: "web_slots": "web/slots.js").
import {
  EMPTY_WAVE_SLOT,
  WAVE_SLOT_SLOT_ID,
  applyWaveSlotSlice,
  createWaveSlotTriggers,
} from './wave_slot.generated.js';

export function renderCustomSlot(slot) {
  if (slot.id !== WAVE_SLOT_SLOT_ID) return null;

  const wrap = document.createElement('div');
  wrap.className = 'hw-scope';
  wrap.style.cssText = [
    'position:relative',
    'width:100%',
    `aspect-ratio:${slot.ratio || 2.1}`,
    'border-radius:14px',
    'overflow:hidden',
    'background:linear-gradient(145deg,#09111f,#172554)',
    'box-shadow:inset 0 0 0 1px rgba(148,163,184,0.22)',
    'touch-action:none',
    'cursor:ew-resize',
  ].join(';');

  const canvas = document.createElement('canvas');
  canvas.style.cssText = 'display:block;width:100%;height:100%;';

  const hud = document.createElement('span');
  hud.style.cssText = [
    'position:absolute',
    'left:10px',
    'top:8px',
    'padding:3px 8px',
    'border-radius:999px',
    'font:600 11px/1.3 ui-monospace,SFMono-Regular,Menlo,monospace',
    'background:rgba(15,23,42,0.72)',
    'color:#a5f3fc',
    'pointer-events:none',
  ].join(';');
  wrap.append(canvas, hud);

  let current = { ...EMPTY_WAVE_SLOT };
  const triggers = createWaveSlotTriggers(slot.core);

  function draw() {
    const dpr = Math.max(1, window.devicePixelRatio || 1);
    const w = Math.max(1, Math.round(wrap.clientWidth * dpr));
    const h = Math.max(1, Math.round(wrap.clientHeight * dpr));
    if (canvas.width !== w || canvas.height !== h) {
      canvas.width = w;
      canvas.height = h;
    }
    const ctx = canvas.getContext('2d');
    if (!ctx) return;
    ctx.clearRect(0, 0, w, h);

    // Subtle oscilloscope grid
    ctx.strokeStyle = 'rgba(148, 163, 184, 0.16)';
    ctx.lineWidth = Math.max(1, dpr);
    for (let g = 1; g < 4; g += 1) {
      const y = (h * g) / 4;
      ctx.beginPath();
      ctx.moveTo(0, y);
      ctx.lineTo(w, y);
      ctx.stroke();
    }

    const samples = Array.isArray(current.samples) ? current.samples : [];
    if (samples.length >= 2) {
      const grad = ctx.createLinearGradient(0, 0, w, 0);
      grad.addColorStop(0, '#22d3ee');
      grad.addColorStop(0.5, '#34d399');
      grad.addColorStop(1, '#60a5fa');
      ctx.strokeStyle = grad;
      ctx.lineWidth = 2.5 * dpr;
      ctx.lineJoin = 'round';
      ctx.lineCap = 'round';
      ctx.beginPath();
      for (let i = 0; i < samples.length; i += 1) {
        const x = (i / (samples.length - 1)) * w;
        const y = h * 0.5 - samples[i] * (h * 0.38);
        if (i === 0) ctx.moveTo(x, y);
        else ctx.lineTo(x, y);
      }
      ctx.stroke();
    }

    // Phase scrubber line (0 .. 2*PI mapped to width)
    const phaseX = ((current.phase % (Math.PI * 2)) / (Math.PI * 2)) * w;
    ctx.strokeStyle = 'rgba(250, 204, 21, 0.72)';
    ctx.lineWidth = 1.5 * dpr;
    ctx.beginPath();
    ctx.moveTo(phaseX, 0);
    ctx.lineTo(phaseX, h);
    ctx.stroke();

    hud.textContent = `${current.kind} · ${Number(current.freq).toFixed(1)} Hz · φ ${Number(current.phase).toFixed(2)}`;
  }

  let dragging = false;
  function scrub(clientX) {
    const rect = wrap.getBoundingClientRect();
    if (rect.width <= 0) return;
    const norm = Math.max(0, Math.min(1, (clientX - rect.left) / rect.width));
    triggers.emitSetPhase(norm * Math.PI * 2);
  }
  wrap.addEventListener('pointerdown', (e) => {
    dragging = true;
    wrap.setPointerCapture?.(e.pointerId);
    scrub(e.clientX);
  });
  wrap.addEventListener('pointermove', (e) => {
    if (dragging) scrub(e.clientX);
  });
  const endDrag = () => { dragging = false; };
  wrap.addEventListener('pointerup', endDrag);
  wrap.addEventListener('pointercancel', endDrag);

  const ro = new ResizeObserver(draw);
  ro.observe(wrap);

  const unsubscribe = slot.core.subscribeSlice(slot.slice, (next) => {
    const merged = applyWaveSlotSlice(current, next);
    if (merged !== current) {
      current = merged;
      draw();
    }
  });
  draw();

  return {
    element: wrap,
    destroy() {
      unsubscribe();
      ro.disconnect();
    },
  };
}
