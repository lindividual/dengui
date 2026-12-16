import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import {
  DEFAULT_MOTION_THEME,
  connectNavigation,
  createRouteScrollMemory,
  isValidRoute,
  normalizeMotionTheme,
  routeMovement,
  routeTransitionSpec,
} from "./deng-navigation.mjs";

test("back and forward propose known visits only, even after a denial", () => {
  const states = [{ app: 42 }];
  let index = 0;
  const host = new EventTarget();
  host.history = {
    get state() { return states[index]; },
    pushState(state) { states.splice(++index, Infinity, state); },
    replaceState(state) { states[index] = state; },
  };
  function go(to) {
    index = to;
    host.dispatchEvent(Object.assign(new Event("popstate"), { state: states[to] }));
  }
  const page = version => ({ path: [version], version, tab: 0, presented: false, secret: "private" });
  const calls = [];
  const bridge = connectNavigation(host, page(1), (target, expected) => {
    calls.push([target.visit, expected]);
    return target.visit === 1 ? { ...page(1), version: 3 } : null;
  });
  bridge.write(page(2));
  bridge.write(page(2));
  assert.equal(states.length, 2);
  assert.notEqual(states[0].dengVisit, states[1].dengVisit);
  for (const state of states) {
    assert.equal(state.app, 42);
    assert.deepEqual(Object.keys(state), ["app", "dengVisit"]);
  }
  go(0);
  go(1);
  assert.deepEqual(calls, [[1, 2], [2, 3]]);
  states.push({ dengVisit: 999 });
  go(2);
  bridge.dispose();
  go(1);
  assert.equal(calls.length, 2);
});

test("normalizeMotionTheme enforces portable bounds and defaults", () => {
  assert.deepEqual(normalizeMotionTheme(null), DEFAULT_MOTION_THEME);
  const clamped = normalizeMotionTheme({
    route_ms: 10,
    tab_ms: 9999,
    card_ms: 460.4,
    fade_ms: Number.NaN,
    press_ms: 5,
    release_ms: 1200,
    press_percent: 50,
    parallax_percent: 99,
    corner: -3,
    unknown: 123,
  });
  assert.deepEqual(clamped, {
    route_ms: 80,
    tab_ms: 800,
    card_ms: 460,
    fade_ms: 220,
    press_ms: 30,
    release_ms: 800,
    press_percent: 90,
    parallax_percent: 50,
    corner: 0,
  });
});

test("isValidRoute, routeMovement, and routeTransitionSpec track path & tab changes", () => {
  const root = { tab: 0, path: [1], version: 1, presented: false };
  const detail = { tab: 0, path: [1, 3], version: 2, presented: false };
  const detailUpdate = { tab: 0, path: [1, 3], version: 3, presented: true };
  const tab1 = { tab: 1, path: [2], version: 4, presented: false };

  assert.equal(isValidRoute(root), true);
  assert.equal(isValidRoute({ tab: -1, path: [1], version: 1 }), false);
  assert.equal(isValidRoute({ tab: 0, path: [], version: 1 }), false);
  assert.equal(isValidRoute({ tab: 0, path: [0], version: 1 }), false);
  assert.equal(isValidRoute({ tab: 0, path: [1], version: 0 }), false);

  assert.deepEqual(routeMovement(root, detail), { kind: "push", direction: 1 });
  assert.deepEqual(routeMovement(detail, root), { kind: "pop", direction: -1 });
  assert.equal(routeMovement(detail, detailUpdate), null);
  assert.deepEqual(routeMovement(detail, tab1), { kind: "tab", direction: 1 });
  assert.deepEqual(routeMovement(tab1, root), { kind: "tab", direction: -1 });
  assert.equal(routeMovement(null, root), null);

  const theme = { route_ms: 300, tab_ms: 200, parallax_percent: 25 };
  assert.deepEqual(routeTransitionSpec({ kind: "push", direction: 1 }, theme, false, true), {
    kind: "push",
    duration: 300,
    easing: "cubic-bezier(0.22, 0.78, 0.2, 1)",
    fromX: "18%",
    fromOpacity: 0.92,
    exitX: "-25%",
    exitOpacity: 0,
    allowsExit: true,
  });
  assert.deepEqual(routeTransitionSpec({ kind: "pop", direction: -1 }, theme, false, false), {
    kind: "pop",
    duration: 300,
    easing: "cubic-bezier(0.22, 0.78, 0.2, 1)",
    fromX: "-25%",
    fromOpacity: 0.94,
    exitX: "22%",
    exitOpacity: 0,
    allowsExit: false,
  });
  assert.deepEqual(routeTransitionSpec({ kind: "tab", direction: -1 }, theme, false, false), {
    kind: "tab",
    duration: 200,
    easing: "cubic-bezier(0.22, 0.78, 0.2, 1)",
    fromX: "-6%",
    fromOpacity: 0,
    exitX: "6%",
    exitOpacity: 0,
    allowsExit: false,
  });
  assert.equal(routeTransitionSpec({ kind: "push", direction: 1 }, theme, true, true), null);
});

test("MoonBit route_page snapshot decodes cleanly on Web host helpers", () => {
  const page = JSON.parse(
    fs.readFileSync(new URL("../../ui/__snapshot__/route_page.json", import.meta.url), "utf8"),
  );
  assert.equal(isValidRoute(page.route), true);
  assert.equal(page.allows_exit, true);
  const theme = normalizeMotionTheme(page.motion_theme);
  assert.equal(theme.card_ms, 460);
  assert.equal(theme.corner, 18);
  const spec = routeTransitionSpec(
    routeMovement({ tab: 0, path: [1], version: 1 }, page.route),
    theme,
    false,
    page.allows_exit,
  );
  assert.equal(spec.kind, "push");
  assert.equal(spec.duration, 340);
  assert.equal(spec.allowsExit, true);
});

test("createRouteScrollMemory preserves per-entry scroll across push, pop, and tab switch", () => {
  const memory = createRouteScrollMemory();
  const root = { tab: 0, path: [1], retained: [1, 2], version: 1 };
  const detail = { tab: 0, path: [1, 3], retained: [1, 2, 3], version: 2 };
  const tab1 = { tab: 1, path: [2], retained: [1, 2, 3], version: 3 };
  const popped = { tab: 0, path: [1], retained: [1, 2], version: 4 };

  assert.equal(memory.transition(null, root, 0), 0);
  assert.equal(memory.transition(root, { ...root, version: 2 }, 320), null);
  assert.equal(memory.transition(root, detail, 480), 0);
  assert.equal(memory.transition(detail, tab1, 160), 0);
  assert.equal(memory.transition(tab1, detail, 240), 160);
  assert.equal(memory.transition(detail, popped, 190), 480);
  assert.equal(memory.offsets.has(3), false);
  assert.equal(memory.transition(popped, tab1, 100), 240);
  memory.clear();
  assert.equal(memory.offsets.size, 0);
});
