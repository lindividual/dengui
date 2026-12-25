// Thin Web host for the Dengui v3 unified orthogonal primitive tree.
// Consumes Wire v3 `{ version: 3, rev, ops }` batches emitted by MoonBit's
// `RetainedTree` (Mount / UpdateProps / Move / Remove / Reset) with preflight
// structural validation, first-class ARIA semantics, IME composition safety,
// and render-thread analytic spring tracks.

import {
  WIRE_V3_VERSION,
  VALID_PRIMITIVES,
  VALID_MODIFIERS,
} from "./deng-wire-v3-protocol.generated.js";

export { WIRE_V3_VERSION };

const NATIVE_ICON_SVGS = Object.freeze({
  "music.note": { d: "M12 3v10.55A4 4 0 1 0 14 17V7h4V3h-6z", filled: true },
  "play": { d: "M8 5.14v13.72a1 1 0 0 0 1.53.85l10.86-6.86a1 1 0 0 0 0-1.7L9.53 4.29A1 1 0 0 0 8 5.14z", filled: true },
  "play.fill": { d: "M8 5.14v13.72a1 1 0 0 0 1.53.85l10.86-6.86a1 1 0 0 0 0-1.7L9.53 4.29A1 1 0 0 0 8 5.14z", filled: true },
  "pause": { d: "M6 5h4v14H6V5zm8 0h4v14h-4V5z", filled: true },
  "pause.fill": { d: "M6 5h4v14H6V5zm8 0h4v14h-4V5z", filled: true },
  "heart": { d: "M12 20.5l-1.35-1.23C5.8 14.88 2.5 11.9 2.5 8.25 2.5 5.26 4.86 3 7.85 3c1.69 0 3.31.79 4.15 2.04C12.84 3.79 14.46 3 16.15 3 19.14 3 21.5 5.26 21.5 8.25c0 3.65-3.3 6.63-8.15 11.02L12 20.5z", filled: false },
  "heart.fill": { d: "M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z", filled: true },
  "queue": { d: "M3 6h14v2H3V6zm0 5h14v2H3v-2zm0 5h10v2H3v-2zm15-2h2v3h3v2h-3v3h-2v-3h-3v-2h3v-3z", filled: true },
  "list.plus": { d: "M3 6h14v2H3V6zm0 5h14v2H3v-2zm0 5h10v2H3v-2zm15-2h2v3h3v2h-3v3h-2v-3h-3v-2h3v-3z", filled: true },
  "prev": { d: "M6 6h2v12H6V6zm3.5 6l8.5 6V6l-8.5 6z", filled: true },
  "backward.fill": { d: "M6 6h2v12H6V6zm3.5 6l8.5 6V6l-8.5 6z", filled: true },
  "next": { d: "M16 6h2v12h-2V6zM6 18l8.5-6L6 6v12z", filled: true },
  "forward.fill": { d: "M16 6h2v12h-2V6zM6 18l8.5-6L6 6v12z", filled: true },
  "search": { d: "M10.5 3.5a7 7 0 1 0 0 14 7 7 0 0 0 0-14zM16 16l4.5 4.5", filled: false },
  "shuffle": { d: "M16 3h5v5M4 20L21 3M21 16v5h-5M15 15l6 6M4 4l5 5", filled: false },
  "repeat": { d: "M17 2l4 4-4 4M3 11V9a4 4 0 0 1 4-4h14M7 22l-4-4 4-4M21 13v2a4 4 0 0 1-4 4H3", filled: false },
  "repeat.1": { d: "M17 2l4 4-4 4M3 11V9a4 4 0 0 1 4-4h14M7 22l-4-4 4-4M21 13v2a4 4 0 0 1-4 4H3M11 10h1v5", filled: false },
  "plus": { d: "M12 5v14M5 12h14", filled: false },
  "close": { d: "M6 6l12 12M18 6L6 18", filled: false },
  "xmark": { d: "M6 6l12 12M18 6L6 18", filled: false },
  "check": { d: "M5 12.5l4.5 4.5L19 7.5", filled: false },
  "star": { d: "M12 2.5l2.9 5.88 6.5.95-4.7 4.58 1.11 6.47L12 17.32l-5.81 3.06 1.11-6.47-4.7-4.58 6.5-.95L12 2.5z", filled: true },
  "star.fill": { d: "M12 2.5l2.9 5.88 6.5.95-4.7 4.58 1.11 6.47L12 17.32l-5.81 3.06 1.11-6.47-4.7-4.58 6.5-.95L12 2.5z", filled: true },
  "settings": { d: "M12 8.5a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7zM19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09a1.65 1.65 0 0 0-1-1.51 1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09a1.65 1.65 0 0 0 1.51-1 1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33h.01a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51h.01a1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82v.01a1.65 1.65 0 0 0 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z", filled: false },
  "home": { d: "M3 10.5L12 3l9 7.5V20a1 1 0 0 1-1 1h-5.5v-6.5h-5V21H4a1 1 0 0 1-1-1v-9.5z", filled: true },
});

function isObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function requireInteger(value, label) {
  if (!Number.isSafeInteger(value)) {
    throw new TypeError(`${label} must be a safe integer`);
  }
  return value;
}

function requireNodeId(id) {
  requireInteger(id, "Node id");
  if (id < 0) throw new RangeError("Node id must be non-negative");
  return id;
}

function requireIndex(index) {
  requireInteger(index, "Child index");
  if (index < 0) throw new RangeError("Child index must be non-negative");
  return index;
}

/**
 * Closed-form damped harmonic oscillator matching MoonBit `SpringConfig::evaluate`,
 * Swift `DengV3SpringConfig.evaluate`, and Kotlin `DengV3SpringConfig.evaluate`.
 */
export function evaluateAnalyticSpring(from, to, elapsedSec, config = {}) {
  if (elapsedSec <= 0) return from;
  const x0 = from - to;
  if (x0 === 0) return to;
  const stiffness = config.stiffness > 0 ? config.stiffness : 320;
  const damping = config.damping >= 0 ? config.damping : 28;
  const mass = config.mass > 0 ? config.mass : 1;
  const omega0 = Math.sqrt(stiffness / mass);
  const zeta = damping / (2 * Math.sqrt(stiffness * mass));
  let displacement;
  if (zeta < 1) {
    const omegaD = omega0 * Math.sqrt(1 - zeta * zeta);
    const decay = Math.exp(-zeta * omega0 * elapsedSec);
    displacement =
      x0 *
      decay *
      (Math.cos(omegaD * elapsedSec) +
        ((zeta * omega0) / omegaD) * Math.sin(omegaD * elapsedSec));
  } else if (zeta === 1) {
    const decay = Math.exp(-omega0 * elapsedSec);
    displacement = x0 * decay * (1 + omega0 * elapsedSec);
  } else {
    const root = Math.sqrt(zeta * zeta - 1);
    const r1 = -omega0 * (zeta - root);
    const r2 = -omega0 * (zeta + root);
    const c2 = (r1 * x0) / (r1 - r2);
    const c1 = x0 - c2;
    displacement = c1 * Math.exp(r1 * elapsedSec) + c2 * Math.exp(r2 * elapsedSec);
  }
  return to + displacement;
}

function prefersReducedMotion() {
  return Boolean(
    typeof globalThis.matchMedia === "function" &&
      globalThis.matchMedia("(prefers-reduced-motion: reduce)")?.matches,
  );
}

function validateSpec(spec) {
  if (!isObject(spec) || typeof spec.kind !== "string") {
    throw new TypeError("Node spec requires a string kind");
  }
  if (!VALID_PRIMITIVES.has(spec.kind)) {
    throw new RangeError(`Unknown primitive kind: ${spec.kind}`);
  }
}

function validateModifiers(modifiers) {
  if (modifiers === undefined) return;
  if (!Array.isArray(modifiers)) {
    throw new TypeError("Node modifiers must be an array");
  }
  for (const mod of modifiers) {
    if (!isObject(mod) || typeof mod.kind !== "string") {
      throw new TypeError("Each modifier must be an object with a string kind");
    }
    if (!VALID_MODIFIERS.has(mod.kind)) {
      throw new RangeError(`Unknown modifier kind: ${mod.kind}`);
    }
  }
}

function validateSnapshotNode(node) {
  if (!isObject(node)) throw new TypeError("Snapshot node must be an object");
  validateSpec(node.spec);
  validateModifiers(node.modifiers);
  if (node.children !== undefined) {
    if (!Array.isArray(node.children)) {
      throw new TypeError("Snapshot node children must be an array");
    }
    for (const child of node.children) validateSnapshotNode(child);
  }
}

function validateTreeOps(nodes, ops) {
  let shadow = new Map();
  for (const [id, record] of nodes) {
    shadow.set(id, { id, parent: record.parent, children: record.children.slice() });
  }
  for (const op of ops) {
    if (!isObject(op) || typeof op.op !== "string") {
      throw new TypeError("Each tree op must be an object with an op name");
    }
    if (op.op === "reset") {
      if (!isObject(op.root)) throw new TypeError("Reset op requires a root node");
      validateSnapshotNode(op.root);
      shadow = new Map([[0, { id: 0, parent: null, children: [] }]]);
      continue;
    }
    if (op.op === "mount") {
      requireNodeId(op.id);
      if (op.id === 0) throw new RangeError("Node id 0 is reserved for the root");
      if (shadow.has(op.id)) throw new RangeError(`Duplicate node: ${op.id}`);
      requireNodeId(op.parent);
      requireIndex(op.index);
      const parent = shadow.get(op.parent);
      if (!parent) throw new RangeError(`Unknown parent node: ${op.parent}`);
      if (op.index > parent.children.length) {
        throw new RangeError(`Child index ${op.index} is out of range`);
      }
      validateSpec(op.spec);
      validateModifiers(op.modifiers);
      shadow.set(op.id, { id: op.id, parent: op.parent, children: [] });
      parent.children.splice(op.index, 0, op.id);
      continue;
    }
    if (op.op === "update_props") {
      requireNodeId(op.id);
      if (op.id === 0) throw new RangeError("The root node cannot be updated");
      if (!shadow.has(op.id)) throw new RangeError(`Unknown node: ${op.id}`);
      validateSpec(op.spec);
      validateModifiers(op.modifiers);
      continue;
    }
    if (op.op === "move") {
      if (op.id === 0) throw new RangeError("The root node cannot be moved");
      requireNodeId(op.id);
      requireNodeId(op.parent);
      requireIndex(op.index);
      const record = shadow.get(op.id);
      const parent = shadow.get(op.parent);
      if (!record) throw new RangeError(`Unknown node: ${op.id}`);
      if (!parent) throw new RangeError(`Unknown parent node: ${op.parent}`);
      let cursor = op.parent;
      while (cursor !== 0) {
        if (cursor === op.id) {
          throw new RangeError("A node cannot be moved into its own subtree");
        }
        cursor = shadow.get(cursor).parent;
      }
      const oldParent = shadow.get(record.parent);
      const max = parent.children.length - (oldParent.id === op.parent ? 1 : 0);
      if (op.index > max) {
        throw new RangeError(`Child index ${op.index} is out of range`);
      }
      oldParent.children.splice(oldParent.children.indexOf(op.id), 1);
      parent.children.splice(op.index, 0, op.id);
      record.parent = op.parent;
      continue;
    }
    if (op.op === "remove") {
      if (op.id === 0) throw new RangeError("The root node cannot be removed");
      requireNodeId(op.id);
      const record = shadow.get(op.id);
      if (!record) throw new RangeError(`Unknown node: ${op.id}`);
      const parent = shadow.get(record.parent);
      const index = parent.children.indexOf(op.id);
      if (index < 0) throw new Error(`Node ${op.id} is not attached`);
      parent.children.splice(index, 1);
      const pending = [record];
      while (pending.length > 0) {
        const current = pending.pop();
        for (const child of current.children) pending.push(shadow.get(child));
        shadow.delete(current.id);
      }
      continue;
    }
    throw new RangeError(`Unknown tree op: ${op.op}`);
  }
}

export function actionEvent(action, nodeId) {
  if (typeof action !== "string") throw new TypeError("Action must be a string");
  requireNodeId(nodeId);
  return { type: "dengui.action", node: nodeId, action };
}

export function inputEvent(action, nodeId, value) {
  if (typeof action !== "string") throw new TypeError("Action must be a string");
  requireNodeId(nodeId);
  if (typeof value !== "string") throw new TypeError("Input value must be a string");
  return { type: "dengui.input", node: nodeId, action, value };
}

function mapAlign(value) {
  switch (value) {
    case "start": return "flex-start";
    case "center": return "center";
    case "end": return "flex-end";
    case "stretch": return "stretch";
    default: return "";
  }
}

function mapJustify(value) {
  switch (value) {
    case "start": return "flex-start";
    case "center": return "center";
    case "end": return "flex-end";
    case "space_between": return "space-between";
    case "space_around": return "space-around";
    default: return "";
  }
}

function mapFontWeight(value) {
  switch (value) {
    case "regular": return "400";
    case "medium": return "500";
    case "semibold": return "600";
    case "bold": return "700";
    default: return "";
  }
}

function ensureHostStyles(doc) {
  if (!doc || !doc.head || typeof doc.createElement !== "function") return;
  if (doc.querySelector?.("style[data-deng-v3-host]")) return;
  const styleEl = doc.createElement("style");
  styleEl.setAttribute("data-deng-v3-host", "1");
  styleEl.textContent = `
@keyframes dengV3SheetUp {
  from { transform: translateY(100%); }
  to { transform: translateY(0); }
}
@keyframes dengV3DrawerIn {
  from { transform: translateX(48px); opacity: 0; }
  to { transform: translateX(0); opacity: 1; }
}
@keyframes dengV3PopIn {
  from { transform: translateY(-6px) scale(0.96); opacity: 0; }
  to { transform: translateY(0) scale(1); opacity: 1; }
}
[data-deng-modal][data-presentation="sheet"][aria-modal="true"] > * {
  width: 100%;
  max-width: 680px;
  border-radius: 20px 20px 0 0;
  border-bottom: 0;
  padding-top: 28px;
  position: relative;
  animation: dengV3SheetUp 220ms cubic-bezier(0.22, 1, 0.36, 1);
}
[data-deng-modal][data-presentation="sheet"][aria-modal="true"] > *::before {
  content: "";
  position: absolute;
  top: 10px;
  left: 50%;
  transform: translateX(-50%);
  width: 38px;
  height: 4px;
  border-radius: 999px;
  background: rgba(148, 163, 184, 0.55);
}
[data-deng-modal][data-presentation="fullscreen"][aria-modal="true"] > * {
  width: 100vw;
  height: 100vh;
  max-width: none;
  border-radius: 0;
  border: 0;
  box-shadow: none;
  justify-content: center;
  align-items: center;
  animation: dengV3SheetUp 220ms cubic-bezier(0.22, 1, 0.36, 1);
}
[data-deng-modal][data-presentation="popover"][aria-modal="true"] > * {
  position: fixed;
  max-width: calc(100vw - 24px);
  transform-origin: top center;
  animation: dengV3PopIn 140ms ease-out;
}
[data-deng-modal][data-presentation="drawer"][aria-modal="true"] > * {
  width: min(460px, 100vw);
  max-width: none;
  height: 100vh;
  border-radius: 0;
  border-top: 0;
  border-right: 0;
  border-bottom: 0;
  animation: dengV3DrawerIn 200ms cubic-bezier(0.22, 1, 0.36, 1);
}
@media (prefers-reduced-motion: reduce) {
  [data-deng-modal][aria-modal="true"] > * {
    animation: none !important;
  }
}
`;
  doc.head.appendChild(styleEl);
}

function ensureChannels(state) {
  if (!state.transformChannels) {
    state.transformChannels = {
      baseRotate: 0,
      springTx: null,
      springTy: null,
      springScale: null,
      hoverScale: null,
      hoverRotate: 0,
      pressScale: null,
      pressRotate: 0,
    };
  }
  if (!state.opacityChannels) {
    state.opacityChannels = {
      base: null,
      spring: null,
      hover: null,
      press: null,
    };
  }
}

function syncTransform(record) {
  const style = record.element.style;
  if (!style) return;
  const ch = record.state.transformChannels;
  if (!ch) return;
  const parts = [];
  if (ch.springTx !== null) parts.push(`translateX(${ch.springTx}px)`);
  if (ch.springTy !== null) parts.push(`translateY(${ch.springTy}px)`);
  let scale = 1;
  let hasScale = false;
  for (const s of [ch.springScale, ch.hoverScale, ch.pressScale]) {
    if (s !== null && Number.isFinite(s)) {
      scale *= s;
      hasScale = true;
    }
  }
  if (hasScale) parts.push(`scale(${scale})`);
  const totalRotate = (ch.baseRotate || 0) + (ch.hoverRotate || 0) + (ch.pressRotate || 0);
  if (totalRotate !== 0) parts.push(`rotate(${totalRotate}deg)`);
  style.transform = parts.join(" ");
}

function syncOpacity(record) {
  const style = record.element.style;
  if (!style) return;
  const ch = record.state.opacityChannels;
  if (!ch) return;
  const active =
    ch.press !== null
      ? ch.press
      : ch.hover !== null
        ? ch.hover
        : ch.spring !== null
          ? ch.spring
          : ch.base;
  style.opacity = active !== null ? String(active) : "";
}

function applySpringValuesToStyle(record, values) {
  ensureChannels(record.state);
  const tc = record.state.transformChannels;
  const oc = record.state.opacityChannels;
  oc.spring = values.opacity !== undefined ? values.opacity : null;
  tc.springTx = values.translate_x !== undefined ? values.translate_x : null;
  tc.springTy = values.translate_y !== undefined ? values.translate_y : null;
  tc.springScale = values.scale !== undefined ? values.scale : null;
  syncOpacity(record);
  syncTransform(record);
}

function cancelSpringTracks(record) {
  if (record.state.springRafId != null && typeof globalThis.cancelAnimationFrame === "function") {
    globalThis.cancelAnimationFrame(record.state.springRafId);
  }
  record.state.springRafId = null;
  record.state.springTracks = new Map();
}

function updateSpringTracks(record, springMods) {
  const style = record.element.style;
  if (!style) return;
  if (!record.state.springValues) record.state.springValues = {};
  if (!record.state.springTracks) record.state.springTracks = new Map();

  if (springMods.length === 0) {
    cancelSpringTracks(record);
    record.state.springValues = {};
    applySpringValuesToStyle(record, record.state.springValues);
    return;
  }

  const now = typeof globalThis.performance?.now === "function" ? globalThis.performance.now() : Date.now();
  const instant = prefersReducedMotion() || typeof globalThis.requestAnimationFrame !== "function";

  for (const mod of springMods) {
    const prop = mod.prop;
    const target = Number(mod.target);
    const current =
      record.state.springValues[prop] !== undefined
        ? record.state.springValues[prop]
        : target;
    if (instant || Math.abs(current - target) < 1e-4) {
      record.state.springValues[prop] = target;
      record.state.springTracks.delete(prop);
    } else {
      record.state.springTracks.set(prop, {
        from: current,
        to: target,
        startMs: now,
        config: mod.config ?? {},
      });
    }
  }

  applySpringValuesToStyle(record, record.state.springValues);

  if (record.state.springTracks.size === 0 || record.state.springRafId != null) return;

  const step = (ts) => {
    record.state.springRafId = null;
    if (record.state.springTracks.size === 0) return;
    for (const [prop, track] of [...record.state.springTracks.entries()]) {
      const elapsedSec = Math.max(0, (ts - track.startMs) / 1000);
      const val = evaluateAnalyticSpring(track.from, track.to, elapsedSec, track.config);
      if (Math.abs(val - track.to) < 1e-3 && elapsedSec > 0.05) {
        record.state.springValues[prop] = track.to;
        record.state.springTracks.delete(prop);
      } else {
        record.state.springValues[prop] = val;
      }
    }
    applySpringValuesToStyle(record, record.state.springValues);
    if (record.state.springTracks.size > 0) {
      record.state.springRafId = globalThis.requestAnimationFrame(step);
    }
  };
  record.state.springRafId = globalThis.requestAnimationFrame(step);
}

function mapShadow(elevation) {
  const level = Math.max(0, Math.min(3, Math.round(Number(elevation) || 0)));
  switch (level) {
    case 1: return "0 2px 8px rgba(0, 0, 0, 0.14), 0 1px 2px rgba(0, 0, 0, 0.08)";
    case 2: return "0 8px 24px rgba(0, 0, 0, 0.22), 0 2px 6px rgba(0, 0, 0, 0.12)";
    case 3: return "0 16px 40px rgba(0, 0, 0, 0.34), 0 4px 12px rgba(0, 0, 0, 0.18)";
    default: return "none";
  }
}

function mapMaterial(value) {
  switch (value) {
    case "thin": return { blur: "blur(10px) saturate(160%)", bg: "rgba(28, 28, 30, 0.48)" };
    case "thick": return { blur: "blur(28px) saturate(180%)", bg: "rgba(28, 28, 30, 0.84)" };
    default: return { blur: "blur(18px) saturate(175%)", bg: "rgba(28, 28, 30, 0.68)" };
  }
}

function clearModifierCleanups(record) {
  if (!record.state.modCleanups) return;
  for (const fn of record.state.modCleanups) fn();
  record.state.modCleanups.length = 0;
}

function applyModifiers(record, modifiers = [], onAction = null) {
  const element = record.element;
  const style = element.style;
  clearModifierCleanups(record);
  if (!record.state.modCleanups) record.state.modCleanups = [];
  ensureChannels(record.state);
  record.state.transformChannels.baseRotate = 0;
  record.state.transformChannels.hoverScale = null;
  record.state.transformChannels.hoverRotate = 0;
  record.state.transformChannels.pressScale = null;
  record.state.transformChannels.pressRotate = 0;
  record.state.opacityChannels.base = null;
  record.state.opacityChannels.hover = null;
  record.state.opacityChannels.press = null;
  record.state.matchedId = null;
  record.state.presentation = null;
  if (style) {
    style.padding = "";
    style.gap = "";
    style.alignItems = "";
    style.justifyContent = "";
    style.width = "";
    style.height = "";
    style.minWidth = "";
    style.maxWidth = "";
    style.flex = "";
    style.background = "";
    style.color = "";
    style.borderRadius = "";
    style.border = "";
    style.fontSize = "";
    style.fontWeight = "";
    style.textAlign = "";
    style.lineHeight = "";
    style.whiteSpace = "";
    style.textOverflow = "";
    style.webkitLineClamp = "";
    style.webkitBoxOrient = "";
    style.opacity = "";
    style.transform = "";
    style.boxShadow = "";
    style.backdropFilter = "";
    style.webkitBackdropFilter = "";
    style.overflow = "";
    style.aspectRatio = "";
    style.objectFit = "";
    style.cursor = "";
    style.transition = "";
    style.outline = "";
  }
  if ("draggable" in element) element.draggable = false;
  if (typeof element.removeAttribute === "function") {
    element.removeAttribute("role");
    element.removeAttribute("aria-label");
    element.removeAttribute("aria-description");
    element.removeAttribute("aria-valuetext");
    element.removeAttribute("aria-live");
    element.removeAttribute("aria-disabled");
    element.removeAttribute("data-testid");
    element.removeAttribute("data-matched-id");
    element.removeAttribute("data-presentation");
    element.removeAttribute("data-anchor-id");
  }

  const springMods = [];

  for (const mod of modifiers) {
    if (!isObject(mod)) continue;
    switch (mod.kind) {
      case "padding":
        if (style) {
          style.padding = `${mod.top}px ${mod.right}px ${mod.bottom}px ${mod.left}px`;
        }
        break;
      case "gap":
        if (style) style.gap = `${mod.value}px`;
        break;
      case "align_items":
        if (style) style.alignItems = mapAlign(mod.value);
        break;
      case "justify_content":
        if (style) style.justifyContent = mapJustify(mod.value);
        break;
      case "width":
        if (style) style.width = `${mod.value}px`;
        break;
      case "height":
        if (style) style.height = `${mod.value}px`;
        break;
      case "min_width":
        if (style) style.minWidth = `${mod.value}px`;
        break;
      case "max_width":
        if (style) style.maxWidth = `${mod.value}px`;
        break;
      case "flex":
        if (style) {
          style.flex = String(mod.value);
          if (!style.minWidth) style.minWidth = "0px";
        }
        break;
      case "background":
        if (style) style.background = mod.color;
        break;
      case "foreground":
        if (style) style.color = mod.color;
        break;
      case "corner_radius":
        if (style) style.borderRadius = `${mod.value}px`;
        break;
      case "opacity":
        record.state.opacityChannels.base = Number(mod.value);
        break;
      case "font_size":
        if (style) style.fontSize = `${mod.value}px`;
        break;
      case "font_weight":
        if (style) style.fontWeight = mapFontWeight(mod.value);
        break;
      case "max_lines":
        if (style && Number(mod.value) > 0) {
          const lines = Math.round(Number(mod.value));
          style.overflow = "hidden";
          style.textOverflow = "ellipsis";
          if (lines === 1) {
            style.whiteSpace = "nowrap";
            style.display = "block";
          } else {
            style.display = "-webkit-box";
            style.webkitLineClamp = String(lines);
            style.webkitBoxOrient = "vertical";
          }
        }
        break;
      case "text_align":
        if (style) {
          style.textAlign = mod.value === "center" ? "center" : mod.value === "end" ? "right" : "left";
        }
        break;
      case "line_height":
        if (style && Number(mod.value) > 0) style.lineHeight = `${mod.value}px`;
        break;
      case "border":
        if (style) style.border = `${mod.width}px solid ${mod.color}`;
        break;
      case "spring":
        springMods.push(mod);
        break;
      case "a11y": {
        const sem = mod.semantics;
        if (!isObject(sem) || typeof element.setAttribute !== "function") break;
        if (sem.role && sem.role !== "none") element.setAttribute("role", sem.role);
        if (sem.label !== undefined) element.setAttribute("aria-label", sem.label);
        if (sem.hint !== undefined) element.setAttribute("aria-description", sem.hint);
        if (sem.value !== undefined) element.setAttribute("aria-valuetext", sem.value);
        if (sem.live_region && sem.live_region !== "off") {
          element.setAttribute("aria-live", sem.live_region);
        }
        if (sem.disabled) element.setAttribute("aria-disabled", "true");
        break;
      }
      case "test_id":
        if (typeof element.setAttribute === "function") {
          element.setAttribute("data-testid", mod.id);
        }
        break;
      case "gradient":
        if (style && Array.isArray(mod.colors) && mod.colors.length > 0) {
          const angle = Number.isFinite(mod.angle) ? mod.angle : 135;
          style.background = `linear-gradient(${angle}deg, ${mod.colors.join(", ")})`;
        }
        break;
      case "material":
        if (style) {
          const mat = mapMaterial(mod.value);
          style.backdropFilter = mat.blur;
          style.webkitBackdropFilter = mat.blur;
          if (!style.background) style.background = mat.bg;
        }
        break;
      case "shadow":
        if (style) style.boxShadow = mapShadow(mod.elevation);
        break;
      case "clip_circle":
        if (style) {
          style.borderRadius = "9999px";
          style.overflow = "hidden";
        }
        break;
      case "clip_bounds":
        if (style) style.overflow = "hidden";
        break;
      case "aspect_ratio":
        if (style && Number(mod.value) > 0) {
          style.aspectRatio = String(mod.value);
        }
        break;
      case "image_fit":
        if (style) {
          style.objectFit = mod.value === "cover" ? "cover" : "contain";
        }
        break;
      case "safe_area_inset":
        if (style) {
          if (mod.top) style.paddingTop = "env(safe-area-inset-top, 0px)";
          if (mod.right) style.paddingRight = "env(safe-area-inset-right, 0px)";
          if (mod.bottom) style.paddingBottom = "env(safe-area-inset-bottom, 0px)";
          if (mod.left) style.paddingLeft = "env(safe-area-inset-left, 0px)";
        }
        break;
      case "on_tap":
        if (style) style.cursor = "pointer";
        if (onAction && typeof element.addEventListener === "function" && mod.action) {
          const tapAction = mod.action;
          const onTap = (ev) => {
            if (ev?.target && ev.target !== element && ev.target.closest?.("button, input, textarea, select, a, [role='button']")) {
              return;
            }
            ev?.stopPropagation?.();
            onAction(actionEvent(tapAction, record.id));
          };
          element.addEventListener("click", onTap);
          record.state.modCleanups.push(() => element.removeEventListener("click", onTap));
        }
        break;
      case "hover_style":
        if (style && typeof element.addEventListener === "function") {
          style.transition = style.transition || "background 140ms ease, transform 160ms ease-out, opacity 140ms ease";
          const hoverBg = mod.background;
          const hoverScale = mod.scale;
          const hoverOpacity = mod.opacity;
          const hoverRotate = mod.rotate;
          let savedBg = "";
          let hovered = false;
          const onEnter = () => {
            if (hovered) return;
            hovered = true;
            savedBg = style.background;
            if (hoverBg !== undefined) style.background = hoverBg;
            if (hoverScale !== undefined && Number.isFinite(Number(hoverScale))) {
              record.state.transformChannels.hoverScale = Number(hoverScale);
            }
            if (hoverRotate !== undefined && Number.isFinite(Number(hoverRotate))) {
              record.state.transformChannels.hoverRotate = Number(hoverRotate);
            }
            if (hoverOpacity !== undefined && Number.isFinite(Number(hoverOpacity))) {
              record.state.opacityChannels.hover = Number(hoverOpacity);
            }
            syncTransform(record);
            syncOpacity(record);
          };
          const onLeave = () => {
            if (!hovered) return;
            hovered = false;
            if (hoverBg !== undefined) style.background = savedBg;
            record.state.transformChannels.hoverScale = null;
            record.state.transformChannels.hoverRotate = 0;
            record.state.opacityChannels.hover = null;
            syncTransform(record);
            syncOpacity(record);
          };
          element.addEventListener("mouseenter", onEnter);
          element.addEventListener("mouseleave", onLeave);
          record.state.modCleanups.push(() => {
            if (hovered) onLeave();
            element.removeEventListener("mouseenter", onEnter);
            element.removeEventListener("mouseleave", onLeave);
          });
        }
        break;
      case "press_style":
        if (style && typeof element.addEventListener === "function") {
          style.transition = style.transition || "transform 130ms ease-out, opacity 130ms ease-out";
          const pScale = mod.scale;
          const pOpacity = mod.opacity;
          const pRotate = mod.rotate;
          let active = false;
          const onDown = () => {
            if (active) return;
            active = true;
            if (pScale !== undefined && Number.isFinite(Number(pScale))) {
              record.state.transformChannels.pressScale = Number(pScale);
            }
            if (pRotate !== undefined && Number.isFinite(Number(pRotate))) {
              record.state.transformChannels.pressRotate = Number(pRotate);
            }
            if (pOpacity !== undefined && Number.isFinite(Number(pOpacity))) {
              record.state.opacityChannels.press = Number(pOpacity);
            }
            syncTransform(record);
            syncOpacity(record);
          };
          const onUp = () => {
            if (!active) return;
            active = false;
            record.state.transformChannels.pressScale = null;
            record.state.transformChannels.pressRotate = 0;
            record.state.opacityChannels.press = null;
            syncTransform(record);
            syncOpacity(record);
          };
          element.addEventListener("pointerdown", onDown);
          element.addEventListener("pointerup", onUp);
          element.addEventListener("pointerleave", onUp);
          element.addEventListener("pointercancel", onUp);
          record.state.modCleanups.push(() => {
            if (active) onUp();
            element.removeEventListener("pointerdown", onDown);
            element.removeEventListener("pointerup", onUp);
            element.removeEventListener("pointerleave", onUp);
            element.removeEventListener("pointercancel", onUp);
          });
        }
        break;
      case "rotate":
        if (Number.isFinite(Number(mod.degrees))) {
          record.state.transformChannels.baseRotate = Number(mod.degrees);
        }
        break;
      case "presentation":
        record.state.presentation = {
          style: mod.style || "center",
          anchorId: mod.anchor_id || null,
        };
        if (typeof element.setAttribute === "function") {
          element.setAttribute("data-presentation", record.state.presentation.style);
          if (record.state.presentation.anchorId) {
            element.setAttribute("data-anchor-id", record.state.presentation.anchorId);
          }
        }
        break;
      case "matched_id":
        if (mod.id) {
          const mid = String(mod.id);
          record.state.matchedId = mid;
          if (typeof element.setAttribute === "function") {
            element.setAttribute("data-matched-id", mid);
          }
        }
        break;
      case "context_menu":
        if (onAction && typeof element.addEventListener === "function" && Array.isArray(mod.items) && mod.items.length > 0) {
          const items = mod.items;
          const doc = element.ownerDocument;
          let menuEl = null;
          let closeMenu = null;
          const onContextMenu = (ev) => {
            ev.preventDefault();
            ev.stopPropagation();
            if (closeMenu) closeMenu();
            menuEl = doc.createElement("div");
            menuEl.setAttribute("role", "menu");
            menuEl.style.cssText =
              "position:fixed;z-index:2000;min-width:148px;padding:4px;border-radius:10px;" +
              "background:var(--studio-panel,#ffffff);color:var(--studio-fg,#0f172a);" +
              "border:1px solid var(--studio-border,rgba(15,23,42,0.12));" +
              "box-shadow:0 12px 32px rgba(0,0,0,0.22);display:flex;flex-direction:column;gap:2px;";
            for (const item of items) {
              if (!isObject(item) || !item.action) continue;
              const btn = doc.createElement("button");
              btn.type = "button";
              btn.setAttribute("role", "menuitem");
              btn.textContent = item.label ?? "";
              btn.style.cssText =
                "appearance:none;border:0;background:transparent;text-align:left;" +
                "padding:7px 10px;border-radius:6px;font-size:13px;cursor:pointer;" +
                `color:${item.destructive ? "#dc2626" : "inherit"};`;
              btn.addEventListener("click", (cev) => {
                cev.stopPropagation();
                closeMenu?.();
                onAction(actionEvent(String(item.action), record.id));
              });
              menuEl.appendChild(btn);
            }
            doc.body.appendChild(menuEl);
            const vw = globalThis.innerWidth || 1024;
            const vh = globalThis.innerHeight || 768;
            const left = Math.max(8, Math.min(ev.clientX, vw - 168));
            const top = Math.max(8, Math.min(ev.clientY, vh - (items.length * 36 + 16)));
            menuEl.style.left = `${left}px`;
            menuEl.style.top = `${top}px`;
            const onOutside = () => closeMenu?.();
            closeMenu = () => {
              if (menuEl) {
                menuEl.remove();
                menuEl = null;
              }
              doc.removeEventListener("click", onOutside);
              doc.removeEventListener("contextmenu", onOutside);
            };
            globalThis.setTimeout(() => {
              doc.addEventListener("click", onOutside);
              doc.addEventListener("contextmenu", onOutside);
            }, 0);
          };
          element.addEventListener("contextmenu", onContextMenu);
          record.state.modCleanups.push(() => {
            closeMenu?.();
            element.removeEventListener("contextmenu", onContextMenu);
          });
        }
        break;
      case "draggable":
        if (typeof element.addEventListener === "function" && mod.payload) {
          element.draggable = true;
          if (style) style.cursor = "grab";
          const payload = String(mod.payload);
          const onDragStart = (ev) => {
            if (ev.dataTransfer) {
              ev.dataTransfer.setData("text/plain", payload);
              ev.dataTransfer.effectAllowed = "move";
            }
            if (style) style.opacity = "0.55";
          };
          const onDragEnd = () => {
            if (style) style.opacity = "";
          };
          element.addEventListener("dragstart", onDragStart);
          element.addEventListener("dragend", onDragEnd);
          record.state.modCleanups.push(() => {
            element.draggable = false;
            element.removeEventListener("dragstart", onDragStart);
            element.removeEventListener("dragend", onDragEnd);
          });
        }
        break;
      case "drop_target":
        if (onAction && typeof element.addEventListener === "function" && mod.action) {
          const dropAction = String(mod.action);
          const onDragOver = (ev) => {
            ev.preventDefault();
            if (ev.dataTransfer) ev.dataTransfer.dropEffect = "move";
            if (style) style.outline = "2px dashed #3B82F6";
          };
          const onDragLeave = () => {
            if (style) style.outline = "";
          };
          const onDrop = (ev) => {
            ev.preventDefault();
            if (style) style.outline = "";
            const payload = ev.dataTransfer?.getData("text/plain") ?? "";
            if (payload) {
              onAction(inputEvent(dropAction, record.id, payload));
            }
          };
          element.addEventListener("dragover", onDragOver);
          element.addEventListener("dragleave", onDragLeave);
          element.addEventListener("drop", onDrop);
          record.state.modCleanups.push(() => {
            element.removeEventListener("dragover", onDragOver);
            element.removeEventListener("dragleave", onDragLeave);
            element.removeEventListener("drop", onDrop);
          });
        }
        break;
      default:
        break;
    }
  }

  updateSpringTracks(record, springMods);
}

export class PrimitiveTree {
  #document;
  #nodes = new Map();
  #root;
  #rev = 0;
  #disposed = false;
  #onAction;
  #onCustomSlot;
  #slices = new Map();
  #resetNextId = 1;
  #matchedIndex = new Map();
  #leavingHeroRects = new Map();
  #dirtyVirtualLists = new Set();

  constructor(
    rootElement,
    {
      document = globalThis.document,
      onAction = null,
      onCustomSlot = null,
    } = {},
  ) {
    if (
      rootElement === null ||
      typeof rootElement !== "object" ||
      typeof rootElement.insertBefore !== "function"
    ) {
      throw new TypeError("PrimitiveTree expects a root DOM element");
    }
    if (
      document === null ||
      typeof document !== "object" ||
      typeof document.createElement !== "function"
    ) {
      throw new TypeError("PrimitiveTree expects a document");
    }
    if (onAction !== null && typeof onAction !== "function") {
      throw new TypeError("PrimitiveTree onAction must be a function or null");
    }
    if (onCustomSlot !== null && typeof onCustomSlot !== "function") {
      throw new TypeError("PrimitiveTree onCustomSlot must be a function or null");
    }
    this.#document = document;
    ensureHostStyles(document);
    this.#onAction = onAction;
    this.#onCustomSlot = onCustomSlot;
    this.#root = {
      id: 0,
      parent: null,
      children: [],
      element: rootElement,
      spec: { kind: "root" },
      cleanups: [],
      state: {},
    };
    this.#nodes.set(0, this.#root);
  }

  get rev() {
    return this.#rev;
  }

  get nodeCount() {
    return this.#nodes.size - 1;
  }

  inspect() {
    const slices = {};
    for (const [k, v] of this.#slices) {
      slices[k] = v;
    }
    const kindCounts = {};
    for (const [id, record] of this.#nodes) {
      if (id === 0) continue;
      const kind = record.spec?.kind ?? "unknown";
      kindCounts[kind] = (kindCounts[kind] ?? 0) + 1;
    }
    return {
      version: WIRE_V3_VERSION,
      rev: this.#rev,
      nodeCount: this.#nodes.size - 1,
      disposed: this.#disposed,
      kindCounts,
      slices,
    };
  }

  #assertActive() {
    if (this.#disposed) throw new Error("PrimitiveTree is disposed");
  }

  #record(id) {
    requireNodeId(id);
    const record = this.#nodes.get(id);
    if (!record) throw new RangeError(`Unknown node: ${id}`);
    return record;
  }

  children(id = 0) {
    return this.#record(id).children.slice();
  }

  element(id) {
    return this.#record(id).element;
  }

  slice(key) {
    return this.#slices.get(key);
  }

  #createNode(spec, modifiers, id) {
    let element;
    const cleanups = [];
    const state = { action: null, composing: false, springRafId: null, springTracks: new Map(), springValues: {} };

    switch (spec.kind) {
      case "column":
      case "row":
      case "wrap":
      case "overlay":
      case "scroll":
      case "custom_slot": {
        element = this.#document.createElement("div");
        break;
      }
      case "virtual_list": {
        element = this.#document.createElement("div");
        const contentEl = this.#document.createElement("div");
        if (element.style) {
          element.style.boxSizing = "border-box";
          element.style.minWidth = "0px";
          element.style.minHeight = "0px";
        }
        if (contentEl.style) {
          contentEl.style.display = "flex";
          contentEl.style.boxSizing = "border-box";
        }
        if (typeof element.setAttribute === "function") {
          element.setAttribute("data-virtual-list", "1");
        }
        element.appendChild(contentEl);
        state.virtual = {
          contentEl,
          horizontal: Boolean(spec.horizontal),
          itemExtent: Number(spec.item_extent) > 0 ? Number(spec.item_extent) : 48,
          overscan: Math.max(0, Math.round(Number(spec.overscan ?? 4))),
          gap: 0,
          start: 0,
          end: 0,
          rafId: null,
        };
        const scheduleSync = () => {
          const v = state.virtual;
          if (!v || this.#disposed || !this.#nodes.has(id)) return;
          this.#syncVirtualWindow(record, false);
        };
        if (typeof element.addEventListener === "function") {
          element.addEventListener("scroll", scheduleSync, { passive: true });
          cleanups.push(() => element.removeEventListener("scroll", scheduleSync));
        }
        if (typeof globalThis.ResizeObserver === "function") {
          const ro = new globalThis.ResizeObserver(scheduleSync);
          ro.observe(element);
          cleanups.push(() => ro.disconnect());
        }
        break;
      }
      case "modal": {
        element = this.#document.createElement("div");
        if (typeof element.setAttribute === "function") {
          element.setAttribute("data-deng-modal", "");
        }
        if (this.#onAction && typeof element.addEventListener === "function") {
          const onBackdropClick = (ev) => {
            if (ev?.target === element && state.action) {
              this.#onAction(actionEvent(state.action, id));
            }
          };
          element.addEventListener("click", onBackdropClick);
          cleanups.push(() => element.removeEventListener("click", onBackdropClick));
        }
        break;
      }
      case "text": {
        element = this.#document.createElement("span");
        break;
      }
      case "button": {
        element = this.#document.createElement("button");
        element.type = "button";
        if (element.style) {
          element.style.boxSizing = "border-box";
          element.style.border = "none";
          element.style.cursor = "pointer";
          element.style.flexShrink = "0";
        }
        if (this.#onAction && typeof element.addEventListener === "function") {
          const onClick = () => {
            if (!element.disabled && state.action) {
              this.#onAction(actionEvent(state.action, id));
            }
          };
          element.addEventListener("click", onClick);
          cleanups.push(() => element.removeEventListener("click", onClick));
        }
        break;
      }
      case "input": {
        element = this.#document.createElement(
          spec.input_kind === "multiline" ? "textarea" : "input",
        );
        if (element.style) {
          element.style.boxSizing = "border-box";
          element.style.outline = "none";
          element.style.background = "transparent";
          element.style.font = "inherit";
        }
        if (this.#onAction && typeof element.addEventListener === "function") {
          const onCompositionStart = () => {
            state.composing = true;
          };
          const onCompositionEnd = (event) => {
            state.composing = false;
            if (!state.action) return;
            const value = event?.target?.value ?? element.value;
            this.#onAction(inputEvent(state.action, id, String(value)));
          };
          const onInput = (event) => {
            if (state.composing || event?.isComposing || !state.action) return;
            const value = event?.target?.value ?? element.value;
            this.#onAction(inputEvent(state.action, id, String(value)));
          };
          const onKeyDown = (event) => {
            if (
              event?.key === "Enter" &&
              !state.composing &&
              !event?.isComposing &&
              spec.input_kind !== "multiline" &&
              !element.disabled &&
              state.onSubmit
            ) {
              this.#onAction(actionEvent(state.onSubmit, id));
            }
          };
          element.addEventListener("compositionstart", onCompositionStart);
          element.addEventListener("compositionend", onCompositionEnd);
          element.addEventListener("input", onInput);
          element.addEventListener("keydown", onKeyDown);
          cleanups.push(() => {
            element.removeEventListener("compositionstart", onCompositionStart);
            element.removeEventListener("compositionend", onCompositionEnd);
            element.removeEventListener("input", onInput);
            element.removeEventListener("keydown", onKeyDown);
          });
        }
        break;
      }
      case "image": {
        const src = spec.src ?? "";
        if (src.startsWith("icon://") && typeof this.#document.createElementNS === "function") {
          const svgNS = "http://www.w3.org/2000/svg";
          element = this.#document.createElementNS(svgNS, "svg");
          element.setAttribute("viewBox", "0 0 24 24");
          element.setAttribute("preserveAspectRatio", "xMidYMid meet");
          const pathEl = this.#document.createElementNS(svgNS, "path");
          element.appendChild(pathEl);
          state.iconPathEl = pathEl;
          if (element.style) {
            element.style.display = "block";
            element.style.flexShrink = "0";
          }
        } else {
          element = this.#document.createElement("img");
        }
        break;
      }
      case "path": {
        const svgNS = "http://www.w3.org/2000/svg";
        if (typeof this.#document.createElementNS === "function") {
          element = this.#document.createElementNS(svgNS, "svg");
          const pathEl = this.#document.createElementNS(svgNS, "path");
          element.appendChild(pathEl);
          state.pathEl = pathEl;
        } else {
          element = this.#document.createElement("svg");
        }
        if (element.style) {
          element.style.display = "block";
          element.style.flexShrink = "0";
        }
        break;
      }
      case "slider": {
        element = this.#document.createElement("input");
        element.type = "range";
        if (element.style) {
          element.style.accentColor = "#FA2D48";
          element.style.cursor = "pointer";
        }
        if (this.#onAction && typeof element.addEventListener === "function") {
          const onSlide = (event) => {
            if (!element.disabled && state.action) {
              const value = event?.target?.value ?? element.value;
              this.#onAction(inputEvent(state.action, id, String(value)));
            }
          };
          element.addEventListener("input", onSlide);
          cleanups.push(() => element.removeEventListener("input", onSlide));
        }
        break;
      }
      default:
        throw new RangeError(`Unknown primitive kind: ${spec.kind}`);
    }

    const record = { id, parent: null, children: [], element, spec, cleanups, state };
    cleanups.push(() => {
      state.heroAnim?.cancel?.();
      state.heroAnim = null;
      cancelSpringTracks(record);
      clearModifierCleanups(record);
    });
    this.#applyProps(record, spec, modifiers);
    return record;
  }

  #unregisterMatched(record) {
    const oldId = record.state.matchedId;
    if (!oldId) return;
    const set = this.#matchedIndex.get(oldId);
    if (!set) return;
    set.delete(record.id);
    if (set.size === 0) this.#matchedIndex.delete(oldId);
  }

  #registerMatched(record) {
    const mid = record.state.matchedId;
    if (!mid) return;
    let set = this.#matchedIndex.get(mid);
    if (!set) {
      set = new Set();
      this.#matchedIndex.set(mid, set);
    }
    set.add(record.id);
  }

  #snapshotHero(record) {
    const mid = record?.state?.matchedId;
    if (!mid || typeof record.element?.getBoundingClientRect !== "function") return;
    const rect = record.element.getBoundingClientRect();
    if (!rect || rect.width <= 0 || rect.height <= 0) return;
    const computed =
      typeof globalThis.getComputedStyle === "function"
        ? globalThis.getComputedStyle(record.element)
        : null;
    const borderRadius = computed?.borderRadius || record.element.style?.borderRadius || "0px";
    this.#leavingHeroRects.set(mid, { rect, borderRadius });
  }

  #applyProps(record, spec, modifiers = []) {
    const { element, state } = record;
    record.spec = spec;
    this.#unregisterMatched(record);
    applyModifiers(record, modifiers, this.#onAction);
    this.#registerMatched(record);

    switch (spec.kind) {
      case "column":
        if (element.style) {
          element.style.display = "flex";
          element.style.flexDirection = "column";
        }
        break;
      case "row":
        if (element.style) {
          element.style.display = "flex";
          element.style.flexDirection = "row";
        }
        break;
      case "wrap":
        if (element.style) {
          element.style.display = "flex";
          element.style.flexWrap = "wrap";
        }
        break;
      case "overlay":
        if (element.style) {
          element.style.position = "relative";
        }
        break;
      case "scroll":
        if (element.style) {
          element.style.overflowX = spec.horizontal ? "auto" : "hidden";
          element.style.overflowY = spec.horizontal ? "hidden" : "auto";
        }
        break;
      case "virtual_list": {
        const v = state.virtual;
        if (v) {
          v.horizontal = Boolean(spec.horizontal);
          v.itemExtent = Number(spec.item_extent) > 0 ? Number(spec.item_extent) : 48;
          v.overscan = Math.max(0, Math.round(Number(spec.overscan ?? 4)));
          let gapVal = 0;
          let alignVal = "";
          let justifyVal = "";
          for (const mod of modifiers) {
            if (!isObject(mod)) continue;
            if (mod.kind === "gap" && Number.isFinite(Number(mod.value))) gapVal = Math.max(0, Number(mod.value));
            if (mod.kind === "align_items") alignVal = mapAlign(mod.value);
            if (mod.kind === "justify_content") justifyVal = mapJustify(mod.value);
          }
          v.gap = gapVal;
          if (element.style) {
            element.style.overflowX = v.horizontal ? "auto" : "hidden";
            element.style.overflowY = v.horizontal ? "hidden" : "auto";
            element.style.gap = "";
            element.style.alignItems = "";
            element.style.justifyContent = "";
          }
          if (v.contentEl.style) {
            v.contentEl.style.flexDirection = v.horizontal ? "row" : "column";
            v.contentEl.style.gap = gapVal > 0 ? `${gapVal}px` : "";
            v.contentEl.style.alignItems = alignVal;
            v.contentEl.style.justifyContent = justifyVal;
          }
          if (typeof element.setAttribute === "function") {
            element.setAttribute("data-virtual-axis", v.horizontal ? "horizontal" : "vertical");
          }
          this.#dirtyVirtualLists.add(record.id);
        }
        break;
      }
      case "text":
        element.textContent = spec.text ?? "";
        break;
      case "button":
        element.textContent = spec.label ?? "";
        element.disabled = Boolean(spec.disabled);
        state.action = spec.action;
        break;
      case "input":
        state.action = spec.action;
        state.onSubmit = spec.on_submit ?? "";
        if (spec.input_kind !== "multiline") {
          element.type =
            spec.input_kind === "password"
              ? "password"
              : spec.input_kind === "email"
                ? "email"
                : spec.input_kind === "number"
                  ? "number"
                  : spec.input_kind === "search"
                    ? "search"
                    : "text";
        }
        element.placeholder = spec.placeholder ?? "";
        element.disabled = Boolean(spec.disabled);
        if (!state.composing) {
          const nextValue = spec.value ?? "";
          if (element.value !== nextValue) element.value = nextValue;
        }
        break;
      case "image": {
        const src = spec.src ?? "";
        const alt = spec.alt ?? "";
        if (src.startsWith("icon://") && state.iconPathEl) {
          const iconName = src.slice("icon://".length);
          const glyph = NATIVE_ICON_SVGS[iconName] ?? NATIVE_ICON_SVGS["music.note"];
          if (typeof element.setAttribute === "function") {
            element.setAttribute("role", "img");
            element.setAttribute("aria-label", alt || iconName);
            element.setAttribute("data-icon", iconName);
          }
          state.iconPathEl.setAttribute("d", glyph.d);
          if (glyph.filled) {
            state.iconPathEl.setAttribute("fill", "currentColor");
            state.iconPathEl.setAttribute("fill-rule", "evenodd");
            state.iconPathEl.setAttribute("stroke", "none");
          } else {
            state.iconPathEl.setAttribute("fill", "none");
            state.iconPathEl.setAttribute("stroke", "currentColor");
            state.iconPathEl.setAttribute("stroke-width", "2");
            state.iconPathEl.setAttribute("stroke-linecap", "round");
            state.iconPathEl.setAttribute("stroke-linejoin", "round");
          }
        } else {
          element.src = src;
          element.alt = alt;
        }
        break;
      }
      case "path": {
        const d = spec.d ?? "";
        const color = spec.color ?? "currentColor";
        const sw = Number(spec.stroke_width ?? 1.5);
        if (typeof element.setAttribute === "function") {
          element.setAttribute("data-path", d);
          element.setAttribute("data-color", color);
          element.setAttribute("data-stroke-width", String(sw));
        }
        if (state.pathEl && typeof state.pathEl.setAttribute === "function") {
          state.pathEl.setAttribute("d", d);
          state.pathEl.setAttribute("fill", "none");
          state.pathEl.setAttribute("stroke", color);
          state.pathEl.setAttribute("stroke-width", String(sw > 0 ? sw : 1.5));
          state.pathEl.setAttribute("stroke-linecap", "round");
          state.pathEl.setAttribute("stroke-linejoin", "round");
        }
        break;
      }
      case "modal":
        if (element.style) {
          if (spec.open) {
            const pres = record.state.presentation || { style: "center", anchorId: null };
            element.style.display = "flex";
            element.style.flexDirection = "column";
            element.style.position = "fixed";
            element.style.inset = "0";
            element.style.boxSizing = "border-box";
            element.style.overflow = "auto";
            if (pres.style === "sheet") {
              element.style.alignItems = "center";
              element.style.justifyContent = "flex-end";
              element.style.zIndex = "1200";
              element.style.padding = "0";
              element.style.background = "rgba(15, 23, 42, 0.48)";
              element.style.backdropFilter = "blur(4px)";
            } else if (pres.style === "fullscreen") {
              element.style.alignItems = "stretch";
              element.style.justifyContent = "stretch";
              element.style.zIndex = "1300";
              element.style.padding = "0";
              element.style.background = "var(--studio-panel, #ffffff)";
              element.style.backdropFilter = "none";
            } else if (pres.style === "popover") {
              element.style.display = "block";
              element.style.zIndex = "1100";
              element.style.padding = "0";
              element.style.background = "transparent";
              element.style.backdropFilter = "none";
              if (pres.anchorId) {
                const anchorId = pres.anchorId;
                const placePopover = () => {
                  const card = element.firstElementChild;
                  const anchor = this.#document.querySelector?.(`[data-testid="${anchorId}"]`);
                  if (!card || !anchor || typeof anchor.getBoundingClientRect !== "function") return;
                  const rect = anchor.getBoundingClientRect();
                  const vw = globalThis.innerWidth || 1024;
                  const vh = globalThis.innerHeight || 768;
                  const cardW = Math.min(320, vw - 24);
                  let left = rect.left;
                  if (left + cardW > vw - 12) left = vw - cardW - 12;
                  if (left < 12) left = 12;
                  let top = rect.bottom + 8;
                  if (top + 160 > vh - 12) top = Math.max(12, rect.top - 156);
                  card.style.position = "fixed";
                  card.style.left = `${Math.round(left)}px`;
                  card.style.top = `${Math.round(top)}px`;
                  card.style.width = `${Math.round(cardW)}px`;
                };
                if (typeof globalThis.requestAnimationFrame === "function") {
                  globalThis.requestAnimationFrame(placePopover);
                } else {
                  placePopover();
                }
                if (typeof globalThis.addEventListener === "function") {
                  globalThis.addEventListener("resize", placePopover);
                  record.state.modCleanups.push(() => {
                    globalThis.removeEventListener("resize", placePopover);
                  });
                }
                if (typeof this.#document.addEventListener === "function") {
                  this.#document.addEventListener("scroll", placePopover, true);
                  record.state.modCleanups.push(() => {
                    this.#document.removeEventListener("scroll", placePopover, true);
                  });
                }
              }
            } else if (pres.style === "drawer") {
              element.style.alignItems = "flex-end";
              element.style.justifyContent = "flex-start";
              element.style.zIndex = "1050";
              element.style.padding = "0";
              element.style.background = "rgba(15, 23, 42, 0.22)";
              element.style.backdropFilter = "none";
            } else {
              element.style.alignItems = "center";
              element.style.justifyContent = "center";
              element.style.zIndex = "1000";
              element.style.padding = element.style.padding || "20px";
              element.style.background = element.style.background || "rgba(15, 23, 42, 0.56)";
              element.style.backdropFilter = element.style.backdropFilter || "blur(6px)";
            }
          } else {
            element.style.display = "none";
          }
        }
        if (typeof element.setAttribute === "function") {
          if (!element.getAttribute("role")) element.setAttribute("role", "dialog");
          element.setAttribute("aria-modal", spec.open ? "true" : "false");
        }
        state.action = spec.on_dismiss;
        break;
      case "custom_slot":
        if (typeof element.setAttribute === "function") {
          element.setAttribute("data-slot-kind", spec.slot_kind ?? "");
          element.setAttribute("data-slice-key", spec.slice_key ?? "");
        }
        if (this.#onCustomSlot) {
          const sliceData = spec.slice_key ? this.#slices.get(spec.slice_key) : undefined;
          this.#onCustomSlot(element, spec.slot_kind, spec.slice_key, record.id, sliceData);
        }
        break;
      case "slider":
        state.action = spec.action;
        element.min = String(spec.min ?? 0);
        element.max = String(spec.max ?? 1);
        element.step = "any";
        element.disabled = Boolean(spec.disabled);
        if (String(element.value) !== String(spec.value ?? 0)) {
          element.value = String(spec.value ?? 0);
        }
        break;
      default:
        break;
    }
  }

  #syncVirtualWindow(record, force = true) {
    const v = record?.state?.virtual;
    const el = record?.element;
    if (!v || !el) return;
    const total = record.children.length;
    const stride = Math.max(1, v.itemExtent + v.gap);
    const viewport = v.horizontal ? (el.clientWidth || 0) : (el.clientHeight || 0);
    const scrollOffset = v.horizontal ? (el.scrollLeft || 0) : (el.scrollTop || 0);
    let start;
    let end;
    if (viewport > 0) {
      const firstVisible = Math.max(0, Math.floor(scrollOffset / stride));
      const visibleCount = Math.ceil(viewport / stride);
      start = Math.max(0, firstVisible - v.overscan);
      end = Math.min(total, firstVisible + visibleCount + v.overscan);
    } else {
      start = 0;
      end = Math.min(total, Math.max(12, v.overscan * 2 + 8));
    }
    if (!force && start === v.start && end === v.end) return;
    const startPad = start * stride;
    const endPad = Math.max(0, (total - end) * stride);
    if (v.contentEl.style) {
      if (v.horizontal) {
        v.contentEl.style.paddingLeft = `${startPad}px`;
        v.contentEl.style.paddingRight = `${endPad}px`;
        v.contentEl.style.paddingTop = "";
        v.contentEl.style.paddingBottom = "";
      } else {
        v.contentEl.style.paddingTop = `${startPad}px`;
        v.contentEl.style.paddingBottom = `${endPad}px`;
        v.contentEl.style.paddingLeft = "";
        v.contentEl.style.paddingRight = "";
      }
    }
    const windowIds = record.children.slice(start, end);
    const desiredEls = new Set();
    const orderedEls = [];
    for (const cid of windowIds) {
      const childRec = this.#nodes.get(cid);
      if (childRec?.element) {
        desiredEls.add(childRec.element);
        orderedEls.push(childRec.element);
      }
    }
    const contentEl = v.contentEl;
    if (contentEl.childNodes) {
      for (const existing of [...contentEl.childNodes]) {
        if (!desiredEls.has(existing)) {
          if (typeof existing.remove === "function") existing.remove();
          else if (typeof contentEl.removeChild === "function") contentEl.removeChild(existing);
        }
      }
    }
    let cursor = contentEl.firstChild ?? null;
    for (const childEl of orderedEls) {
      if (cursor === childEl) {
        cursor = cursor.nextSibling ?? null;
      } else {
        contentEl.insertBefore(childEl, cursor);
      }
    }
    v.start = start;
    v.end = end;
    if (typeof el.setAttribute === "function") {
      el.setAttribute("data-virtual-total", String(total));
      el.setAttribute("data-virtual-start", String(start));
      el.setAttribute("data-virtual-end", String(end));
      el.setAttribute("data-virtual-rendered", String(end - start));
    }
  }

  #flushVirtualLists() {
    if (this.#dirtyVirtualLists.size === 0) return;
    const ids = [...this.#dirtyVirtualLists];
    this.#dirtyVirtualLists.clear();
    for (const id of ids) {
      const rec = this.#nodes.get(id);
      if (rec?.spec?.kind === "virtual_list") {
        this.#syncVirtualWindow(rec);
      }
    }
  }

  #insert(record, parentId, index) {
    const parent = this.#nodes.get(parentId);
    if (parent.spec?.kind === "virtual_list") {
      parent.children.splice(index, 0, record.id);
      record.parent = parentId;
      this.#dirtyVirtualLists.add(parentId);
      return;
    }
    const nextId = parent.children[index];
    const reference = nextId === undefined ? null : this.#nodes.get(nextId).element;
    parent.element.insertBefore(record.element, reference);
    parent.children.splice(index, 0, record.id);
    record.parent = parentId;
  }

  #mount(id, parentId, index, spec, modifiers = []) {
    const record = this.#createNode(spec, modifiers, id);
    this.#nodes.set(id, record);
    this.#insert(record, parentId, index);
  }

  #detach(record) {
    const parent = this.#nodes.get(record.parent);
    const index = parent.children.indexOf(record.id);
    if (index < 0) throw new Error(`Node ${record.id} is not attached`);
    parent.children.splice(index, 1);
    if (parent.spec?.kind === "virtual_list") {
      if (record.element.parentNode) {
        if (typeof record.element.remove === "function") {
          record.element.remove();
        } else if (typeof record.element.parentNode.removeChild === "function") {
          record.element.parentNode.removeChild(record.element);
        }
      }
      this.#dirtyVirtualLists.add(parent.id);
      return;
    }
    if (typeof record.element.remove === "function") {
      record.element.remove();
    } else if (typeof parent.element.removeChild === "function") {
      parent.element.removeChild(record.element);
    }
  }

  #move(id, parentId, index) {
    const record = this.#nodes.get(id);
    this.#detach(record);
    this.#insert(record, parentId, index);
  }

  #remove(id) {
    const record = this.#nodes.get(id);
    const pending = [record];
    const collected = [];
    while (pending.length > 0) {
      const current = pending.pop();
      collected.push(current);
      for (const childId of current.children) {
        pending.push(this.#nodes.get(childId));
      }
    }
    this.#detach(record);
    for (const current of collected) {
      this.#unregisterMatched(current);
      for (const cleanup of current.cleanups) cleanup();
      current.cleanups.length = 0;
      this.#nodes.delete(current.id);
    }
  }

  #clearTree() {
    for (const [id, record] of this.#nodes) {
      if (id === 0) continue;
      for (const cleanup of record.cleanups) cleanup();
      record.cleanups.length = 0;
    }
    this.#matchedIndex.clear();
    this.#leavingHeroRects.clear();
    this.#dirtyVirtualLists.clear();
    for (const id of [...this.#root.children]) {
      const record = this.#nodes.get(id);
      if (!record) continue;
      if (typeof record.element.remove === "function") {
        record.element.remove();
      } else if (typeof this.#root.element.removeChild === "function") {
        this.#root.element.removeChild(record.element);
      }
    }
    this.#root.children = [];
    this.#nodes.clear();
    this.#nodes.set(0, this.#root);
  }

  #mountSnapshotNode(node, parentId, index) {
    const id = this.#resetNextId++;
    this.#mount(id, parentId, index, node.spec, node.modifiers ?? []);
    const children = node.children ?? [];
    for (let i = 0; i < children.length; i += 1) {
      this.#mountSnapshotNode(children[i], id, i);
    }
  }

  #reset(rootNode) {
    this.#clearTree();
    this.#resetNextId = 1;
    this.#mountSnapshotNode(rootNode, 0, 0);
    this.#flushVirtualLists();
  }

  applyMessage(message) {
    this.#assertActive();
    if (!isObject(message)) throw new TypeError("Wire v3 message must be an object");
    if (message.version !== WIRE_V3_VERSION) {
      throw new RangeError(`Unsupported Wire v3 version: ${message.version}`);
    }
    requireInteger(message.rev, "Message rev");
    if (message.rev <= this.#rev) {
      throw new RangeError(`Stale or duplicate rev: ${message.rev} <= ${this.#rev}`);
    }
    if (!Array.isArray(message.ops)) {
      throw new TypeError("Wire v3 message ops must be an array");
    }

    validateTreeOps(this.#nodes, message.ops);

    // Hero FLIP "First": capture rects of removed matched_id subtrees and
    // existing visible matched_id peers when a new overlay peer mounts.
    for (const op of message.ops) {
      if (op.op === "remove") {
        const rootRec = this.#nodes.get(op.id);
        if (!rootRec) continue;
        const pending = [rootRec];
        while (pending.length > 0) {
          const cur = pending.pop();
          if (cur.state.matchedId) this.#snapshotHero(cur);
          for (const cid of cur.children) {
            const childRec = this.#nodes.get(cid);
            if (childRec) pending.push(childRec);
          }
        }
      } else if (op.op === "mount" && Array.isArray(op.modifiers)) {
        for (const mod of op.modifiers) {
          if (mod && mod.kind === "matched_id" && mod.id) {
            const mid = String(mod.id);
            if (!this.#leavingHeroRects.has(mid)) {
              const existing = this.#matchedIndex.get(mid);
              if (existing && existing.size > 0) {
                for (const eid of existing) {
                  this.#snapshotHero(this.#nodes.get(eid));
                  if (this.#leavingHeroRects.has(mid)) break;
                }
              }
            }
          }
        }
      }
    }

    const mountedHeroIds = [];
    for (const op of message.ops) {
      switch (op.op) {
        case "mount":
          this.#mount(op.id, op.parent, op.index, op.spec, op.modifiers ?? []);
          if (this.#nodes.get(op.id)?.state?.matchedId) {
            mountedHeroIds.push(op.id);
          }
          break;
        case "update_props":
          this.#applyProps(this.#nodes.get(op.id), op.spec, op.modifiers ?? []);
          break;
        case "move":
          this.#move(op.id, op.parent, op.index);
          break;
        case "remove":
          this.#remove(op.id);
          break;
        case "reset":
          this.#reset(op.root);
          break;
        default:
          throw new RangeError(`Unknown tree op: ${op.op}`);
      }
    }
    this.#rev = message.rev;
    this.#flushVirtualLists();

    // Hero FLIP "Last / Invert / Play": animate newly mounted matched_id nodes
    // from the snapshotted source rect using WAAPI.
    if (mountedHeroIds.length > 0 && !prefersReducedMotion()) {
      for (const nid of mountedHeroIds) {
        const record = this.#nodes.get(nid);
        const mid = record?.state?.matchedId;
        if (!mid) continue;
        const src = this.#leavingHeroRects.get(mid);
        if (!src) continue;
        this.#leavingHeroRects.delete(mid);
        const el = record.element;
        if (typeof el.getBoundingClientRect !== "function" || typeof el.animate !== "function") {
          continue;
        }
        const targetRect = el.getBoundingClientRect();
        if (!targetRect || targetRect.width <= 0 || targetRect.height <= 0) continue;
        const dx = src.rect.left - targetRect.left;
        const dy = src.rect.top - targetRect.top;
        const sx = src.rect.width / targetRect.width;
        const sy = src.rect.height / targetRect.height;
        if (
          Math.abs(dx) <= 0.5 &&
          Math.abs(dy) <= 0.5 &&
          Math.abs(sx - 1) <= 0.01 &&
          Math.abs(sy - 1) <= 0.01
        ) {
          continue;
        }
        const computed =
          typeof globalThis.getComputedStyle === "function"
            ? globalThis.getComputedStyle(el)
            : null;
        const dstRadius = computed?.borderRadius || el.style?.borderRadius || "0px";
        record.state.heroAnim?.cancel?.();
        const anim = el.animate(
          [
            {
              transformOrigin: "top left",
              transform: `translate(${dx}px, ${dy}px) scale(${sx}, ${sy})`,
              borderRadius: src.borderRadius,
            },
            {
              transformOrigin: "top left",
              transform: "translate(0px, 0px) scale(1, 1)",
              borderRadius: dstRadius,
            },
          ],
          { duration: 320, easing: "cubic-bezier(0.22, 1, 0.36, 1)" },
        );
        record.state.heroAnim = anim;
        if (typeof el.setAttribute === "function") {
          el.setAttribute("data-hero-flight", "active");
        }
        const clearFlight = () => {
          if (record.state.heroAnim === anim) record.state.heroAnim = null;
          if (typeof el.removeAttribute === "function") {
            el.removeAttribute("data-hero-flight");
          }
        };
        anim.onfinish = clearFlight;
        anim.oncancel = clearFlight;
      }
    }
    this.#leavingHeroRects.clear();

    if (isObject(message.slices)) {
      const changedKeys = new Set();
      for (const [key, value] of Object.entries(message.slices)) {
        const prev = this.#slices.get(key);
        const nextSerialized = JSON.stringify(value);
        const prevSerialized = prev === undefined ? undefined : JSON.stringify(prev);
        if (prevSerialized !== nextSerialized) {
          this.#slices.set(key, value);
          changedKeys.add(key);
        }
      }
      if (changedKeys.size > 0 && this.#onCustomSlot) {
        for (const [id, record] of this.#nodes) {
          if (id === 0 || record.spec?.kind !== "custom_slot") continue;
          const sliceKey = record.spec.slice_key;
          if (sliceKey && changedKeys.has(sliceKey)) {
            this.#onCustomSlot(
              record.element,
              record.spec.slot_kind,
              sliceKey,
              record.id,
              this.#slices.get(sliceKey),
            );
          }
        }
      }
    }
  }

  dispose() {
    if (this.#disposed) return;
    this.#disposed = true;
    this.#clearTree();
  }
}
