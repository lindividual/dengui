// Optional bridge for a single web surface. The app maps opaque visits to
// allowlisted paths in memory. Browser state never carries route arguments.
// restore must synchronously return an accepted projection, or null.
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
