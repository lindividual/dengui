import { test } from "node:test";
import assert from "node:assert/strict";
import { inline } from "./deng-inline.ts";

const button = (disabled = false) => ({
  kind: "button",
  button: {
    id: "go",
    label: { kind: "literal", text: "Go" },
    disabled,
    action: { event_json: { op: "go", v: 2 } },
  },
});
test("inline preserves action revisions and disabled state", () => {
  const calls = [];
  for (const disabled of [true, false]) {
    let click;
    inline(
      { items: [button(disabled)] },
      (e) => calls.push(e),
      (leaf) => {
        click = leaf.activate;
        return { setAttribute() {}, disabled: false };
      },
    );
    click();
  }
  assert.deepEqual(calls, [{ op: "go", v: 2 }]);
});
test("inline validates all controls before rendering", () => {
  let rendered = false;
  const confirm = button();
  confirm.button.id = "delete";
  confirm.button.action.confirm = { title: "Confirm" };
  for (const items of [
    [button(), confirm],
    [button(), button()],
  ]) {
    assert.throws(() =>
      inline(
        { items },
        () => {},
        () => {
          rendered = true;
        },
      ),
    );
    assert.equal(rendered, false);
  }
});

import { inlineScreen } from "./deng-inline.ts";
test("screen checks cross-section identity before painting and passes layout hints", () => {
  const screen = {
    title: { kind: "literal", text: "Title" },
    sheets: [],
    sections: [
      { id: "a", items: [button()] },
      { id: "b", items: [button()] },
    ],
    inline: { items: { go: "pill" }, sections: { a: "panel" }, wrap: ["a"] },
  };
  const rendered = [];
  const draw = () =>
    inlineScreen(
      screen,
      () => {},
      (leaf, variant) => {
        rendered.push(variant);
        return {};
      },
      (id, nodes, style, wrap) => {
        rendered.push([id, style, wrap]);
        return nodes;
      },
    );
  assert.throws(draw, /Duplicate control/);
  assert.deepEqual(rendered, []);
  screen.sections.pop();
  assert.equal(draw().title, "Title");
  assert.deepEqual(rendered, ["pill", ["a", "panel", true]]);
});

import { draftFields } from "./deng-inline.ts";
test("draft form preserves decimal text and rejects unsupported semantics atomically", () => {
  const field = {
    kind: "text_field",
    id: "amount",
    keyboard: "decimal",
    value: "0.00",
    disabled: false,
    title: { kind: "literal", text: "Amount" },
  };
  const [draft] = draftFields({ items: [field] }, (x) => x);
  assert.equal(draft.mode, "decimal");
  assert.equal(draft.value, "0.00");
  for (const patch of [
    { secure: true },
    { on_submit: {} },
    { id: "amount" },
    { keyboard: "phone" },
  ]) {
    let count = 0;
    assert.throws(() =>
      draftFields(
        { items: [field, { ...field, id: "other", ...patch }] },
        () => count++,
      ),
    );
    assert.equal(count, 0);
  }
});

import { draftSlider } from "./deng-inline.ts";
test("draft sliders validate before touching the host and clear stale value labels", () => {
  const attrs = new Map();
  const input = {
    setAttribute: (k, v) => attrs.set(k, v),
    removeAttribute: (k) => attrs.delete(k),
  };
  const s = {
    kind: "slider", id: "time", min: 15, max: 180, step: 15, value: 60,
    disabled: false, title: { kind: "literal", text: "Duration" },
    label: { kind: "literal", text: "One hour" },
  };
  for (const patch of [{ step: 0 }, { max: 5 }, { value: NaN }, { title: { kind: "key" } }])
    assert.throws(() => draftSlider(input, { ...s, ...patch }));
  assert.equal(input.type, undefined);
  assert.equal(draftSlider(input, s), input);
  assert.equal(input.step, "15");
  assert.equal(attrs.get("aria-valuetext"), "One hour");
  draftSlider(input, { ...s, min: 60, max: 60, label: null });
  assert.equal(input.disabled, true);
  assert.equal(attrs.has("aria-valuetext"), false);
});

test("mixed SVG and HTML leaves keep identity and disabled semantics", () => {
  const first = button(true);
  first.button.id = "trace";
  const attrs = new Map();
  const svg = { setAttribute: (key, value) => attrs.set(key, value) };
  const html = { disabled: false, setAttribute() {} };
  const view = inlineScreen(
    {
      title: { kind: "literal", text: "Trace" },
      sheets: [],
      sections: [{ id: "row", items: [first, button(true)] }],
      inline: { items: {}, sections: {}, wrap: [] },
    },
    () => {},
    ({ id }) => id === "trace" ? svg : html,
  );
  assert.equal(view.children[0], svg);
  assert.equal(view.children[1], html);
  assert.equal(attrs.get("aria-disabled"), "true");
  assert.equal("disabled" in svg, false);
  assert.equal(html.disabled, true);
});
