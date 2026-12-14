import test from "node:test";
import assert from "node:assert/strict";
import { connectNavigation } from "./deng-navigation.mjs";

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
