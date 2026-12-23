import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import { evaluateHostExpr } from "./deng-composition.js";

const fixture = JSON.parse(
  fs.readFileSync(
    new URL("../../testing/conformance/expressiveness_v1.json", import.meta.url),
    "utf8",
  ),
);

test("expressiveness_v1 host_var_expr conformance", () => {
  assert.equal(fixture.version, 1);
  for (const c of fixture.host_var_expr) {
    const actual = evaluateHostExpr(c.expr, c.input);
    assert.ok(
      Math.abs(actual - c.expected) < 0.001,
      `expr ${c.name}: expected ${c.expected}, got ${actual}`,
    );
  }
});

test("expressiveness_v1 screen_overlays structural conformance", () => {
  const screen = fixture.screen_overlays;
  assert.equal(screen.nav_stack.entries.length, 2);
  assert.equal(screen.nav_stack.entries[1].id, "detail");
  assert.equal(screen.popover.anchor_id, "anchor_btn");
  assert.equal(screen.popover.edge, "bottom");
  assert.equal(screen.presentation.placement, "fullscreen");

  const table = screen.sections[0].items[1];
  const cellSlot = table.rows[0].cell_contents["1"];
  assert.equal(cellSlot.kind, "text");
  assert.equal(cellSlot.modifiers[0].kind, "on_tap");
  assert.equal(cellSlot.modifiers[0].id, "cell_retry");
});
