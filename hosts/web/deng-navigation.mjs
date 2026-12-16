// Optional bridge for a single web surface. The app maps opaque visits to
// allowlisted paths in memory. Browser state never carries route arguments.
// restore must synchronously return an accepted projection, or null.
const MOTION_BOUNDS = Object.freeze({
  route_ms: [340, 80, 800],
  tab_ms: [240, 80, 800],
  card_ms: [420, 80, 800],
  fade_ms: [220, 80, 800],
  press_ms: [75, 30, 200],
  release_ms: [320, 80, 800],
  press_percent: [96, 90, 100],
  parallax_percent: [26, 0, 50],
  corner: [22, 0, 64],
});

export const DEFAULT_MOTION_THEME = Object.freeze(
  Object.fromEntries(Object.entries(MOTION_BOUNDS).map(([k, [fallback]]) => [k, fallback])),
);

export function normalizeMotionTheme(raw) {
  const out = {};
  for (const [key, [fallback, min, max]] of Object.entries(MOTION_BOUNDS)) {
    const v = raw && typeof raw === "object" ? raw[key] : undefined;
    const n = typeof v === "number" && Number.isFinite(v)
      ? Math.min(max, Math.max(min, Math.round(v)))
      : fallback;
    out[key] = n;
  }
  return Object.freeze(out);
}

export function isValidRoute(route) {
  if (!route || typeof route !== "object") return false;
  if (!Array.isArray(route.path) || route.path.length === 0) return false;
  if (!route.path.every((v) => Number.isInteger(v) && v > 0)) return false;
  if (!Number.isInteger(route.tab) || route.tab < 0) return false;
  if (!Number.isInteger(route.version) || route.version < 1) return false;
  return true;
}

export function routeMovement(previous, next) {
  if (!isValidRoute(previous) || !isValidRoute(next)) return null;
  if (previous.tab !== next.tab) {
    return { kind: "tab", direction: next.tab > previous.tab ? 1 : -1 };
  }
  if (
    previous.path.length !== next.path.length ||
    previous.path.some((v, i) => v !== next.path[i])
  ) {
    if (
      next.path.length < previous.path.length &&
      next.path.every((v, i) => previous.path[i] === v)
    ) {
      return { kind: "pop", direction: -1 };
    }
    return { kind: "push", direction: 1 };
  }
  return null;
}

export function routeTransitionSpec(move, theme, reducedMotion = false, allowsExit = false) {
  if (!move || reducedMotion) return null;
  const t = normalizeMotionTheme(theme);
  const easing = "cubic-bezier(0.22, 0.78, 0.2, 1)";
  const exit = Boolean(allowsExit);
  if (move.kind === "push") {
    return {
      kind: "push",
      duration: t.route_ms,
      easing,
      fromX: "18%",
      fromOpacity: 0.92,
      exitX: "-" + t.parallax_percent + "%",
      exitOpacity: 0,
      allowsExit: exit,
    };
  }
  if (move.kind === "pop") {
    return {
      kind: "pop",
      duration: t.route_ms,
      easing,
      fromX: "-" + t.parallax_percent + "%",
      fromOpacity: 0.94,
      exitX: "22%",
      exitOpacity: 0,
      allowsExit: exit,
    };
  }
  return {
    kind: "tab",
    duration: t.tab_ms,
    easing,
    fromX: move.direction * 6 + "%",
    fromOpacity: 0,
    exitX: -move.direction * 6 + "%",
    exitOpacity: 0,
    allowsExit: exit,
  };
}

export function connectNavigation(host, initial, restore, capacity = 128) {
  if (!Number.isInteger(capacity) || capacity < 2 || capacity > 4096) {
    throw new RangeError("Invalid navigation history capacity");
  }
  const history = host.history;
  const entries = new Map();
  const session = crypto.randomUUID();
  let sequence = 0;
  let current;
  let live = true;

  function write(projection, replace = false) {
    if (!live) return;
    const { path, tab, version, presented } = projection;
    const entry = Object.freeze({ visit: path.at(-1), tab, version, presented });
    if (current && current.version === version) return;
    const key = session + "/" + ++sequence;
    const state = { ...history.state, dengVisit: key };
    if (replace) {
      entries.delete(history.state?.dengVisit);
      history.replaceState(state, "");
    } else {
      history.pushState(state, "");
    }
    current = entry;
    entries.set(key, entry);
    if (entries.size > capacity) entries.delete(entries.keys().next().value);
  }

  function pop(event) {
    const key = event.state?.dengVisit;
    if (key == null) return;
    const target = entries.get(key);
    const accepted = target && restore(target, current.version);
    // Relabel the selected browser slot even on denial. Never replay an
    // action or resurrect a route from an earlier page load.
    const same = current;
    current = null;
    write(accepted || { ...same, path: [same.visit] }, true);
  }

  write(initial, true);
  host.addEventListener("popstate", pop);
  return {
    write,
    dispose() {
      live = false;
      entries.clear();
      host.removeEventListener("popstate", pop);
    },
  };
}

export function createRouteScrollMemory() {
  const offsets = new Map();

  function normalizeOffset(value) {
    return Number.isFinite(value) && value > 0 ? value : 0;
  }

  function record(entryId, scrollTop) {
    if (!Number.isInteger(entryId) || entryId <= 0) return;
    offsets.set(entryId, normalizeOffset(scrollTop));
  }

  function prune(retained) {
    if (!Array.isArray(retained)) return;
    const keep = new Set(retained.filter((id) => Number.isInteger(id) && id > 0));
    for (const key of offsets.keys()) {
      if (!keep.has(key)) offsets.delete(key);
    }
  }

  function transition(prevRoute, nextRoute, currentScrollTop) {
    const prevEntry = isValidRoute(prevRoute) ? prevRoute.path.at(-1) : null;
    if (prevEntry != null) {
      record(prevEntry, currentScrollTop);
    }
    if (!isValidRoute(nextRoute)) return null;
    prune(nextRoute.retained);
    const nextEntry = nextRoute.path.at(-1);
    if (prevEntry === nextEntry) return null;
    return offsets.get(nextEntry) ?? 0;
  }

  function clear() {
    offsets.clear();
  }

  return { record, transition, clear, offsets };
}
