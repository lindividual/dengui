import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import { SYMBOLS, isSafeSvgPath, isLocalAsset, symbol } from "./deng-icons.js";
import { applyValuesPatchToScreen, isValidDateValue } from "./deng-core.js";
import { BUILTIN_ICON_NAMES } from "./deng-semantic-protocol.generated.js";

const fixture = JSON.parse(
  fs.readFileSync(
    new URL("../../testing/conformance/semantic_ui_v1.json", import.meta.url),
    "utf8",
  ),
);

function installFakeDocument() {
  const prev = globalThis.document;
  function makeElement(tag, ns = null) {
    const attrs = new Map();
    const classes = new Set();
    const el = {
      tagName: tag,
      namespaceURI: ns,
      children: [],
      attrs,
      classList: {
        add(...names) {
          for (const name of names) {
            if (name) classes.add(name);
          }
        },
        contains(name) {
          return classes.has(name);
        },
      },
      get className() {
        return Array.from(classes).join(" ");
      },
      set className(value) {
        classes.clear();
        for (const name of String(value || "").split(/\s+/)) {
          if (name) classes.add(name);
        }
      },
      setAttribute(name, value) {
        if (name === "class") {
          this.className = value;
          return;
        }
        attrs.set(name, String(value));
      },
      getAttribute(name) {
        if (name === "class") return this.className;
        return attrs.has(name) ? attrs.get(name) : null;
      },
      append(...nodes) {
        this.children.push(...nodes);
      },
      cloneNode(deep = false) {
        const copy = makeElement(tag, ns);
        copy.className = this.className;
        for (const [k, v] of attrs.entries()) copy.attrs.set(k, v);
        if ("src" in this) copy.src = this.src;
        if ("alt" in this) copy.alt = this.alt;
        if ("decoding" in this) copy.decoding = this.decoding;
        if (deep) {
          for (const child of this.children) {
            copy.children.push(child.cloneNode(true));
          }
        }
        return copy;
      },
    };
    return el;
  }
  globalThis.document = {
    createElement(tag) {
      return makeElement(tag, null);
    },
    createElementNS(ns, tag) {
      return makeElement(tag, ns);
    },
  };
  return () => {
    if (prev === undefined) {
      delete globalThis.document;
    } else {
      globalThis.document = prev;
    }
  };
}

function isValidIconWire(raw) {
  if (typeof raw !== "string") return false;
  if (raw.startsWith("svg:")) return isSafeSvgPath(raw.slice(4));
  if (raw.startsWith("asset:")) return isLocalAsset(raw.slice(6));
  return Object.hasOwn(SYMBOLS, raw);
}

test("semantic_ui_v1 icon_validation conformance", () => {
  assert.deepEqual(Object.keys(SYMBOLS).sort(), [...BUILTIN_ICON_NAMES].sort());
  const restore = installFakeDocument();
  try {
    for (const raw of fixture.icon_validation.valid) {
      assert.equal(isValidIconWire(raw), true, `expected valid icon: ${raw}`);
      assert.equal(symbol(raw).children.length, 1, `expected rendered icon node: ${raw}`);
    }
    for (const entry of fixture.icon_validation.invalid) {
      assert.equal(
        isValidIconWire(entry.value),
        false,
        `expected invalid icon (${entry.reason}): ${entry.value}`,
      );
      assert.equal(
        symbol(entry.value).children.length,
        0,
        `expected empty node for invalid icon (${entry.reason}): ${entry.value}`,
      );
    }
  } finally {
    restore();
  }
});

test("semantic_ui_v1 date_validation conformance", () => {
  for (const c of fixture.date_validation.valid) {
    assert.equal(isValidDateValue(c.value, c.mode), true, `expected valid ${c.mode}: ${c.value}`);
  }
  for (const c of fixture.date_validation.invalid) {
    assert.equal(
      isValidDateValue(c.value, c.mode),
      false,
      `expected invalid ${c.mode} (${c.reason}): ${c.value}`,
    );
  }
});

test("semantic_ui_v1 values_patch conformance", () => {
  const baseScreen = structuredClone(fixture.values_patch.base_screen);
  const { patch, expected } = fixture.values_patch;
  const patched = applyValuesPatchToScreen(baseScreen, patch.$values);

  assert.deepEqual(patched.title, { kind: "literal", text: expected.title_text });
  const profileItems = patched.sections[0].items;
  const email = profileItems.find((i) => i.id === "email");
  const volume = profileItems.find((i) => i.id === "volume");
  const region = profileItems.find((i) => i.id === "region");

  assert.equal(email.value, expected.email_value);
  assert.equal(email.error, expected.email_error);
  assert.equal(volume.value, expected.volume_value);
  assert.deepEqual(volume.label, { kind: "literal", text: expected.volume_label_text });
  assert.equal(region.selected, expected.region_selected);

  assert.equal(expected.untouched_section_preserved, true);
  assert.strictEqual(patched.sections[1], baseScreen.sections[1]);

  // Original baseScreen must remain unmutated.
  assert.deepEqual(baseScreen.title, { kind: "literal", text: "Settings" });
  assert.equal(baseScreen.sections[0].items.find((i) => i.id === "email").value, "old@example.com");
});

test("semantic_ui_v1 lists_patch conformance", () => {
  const baseScreen = structuredClone(fixture.lists_patch.base_screen);
  const { patch, expected } = fixture.lists_patch;
  const patched = applyValuesPatchToScreen(baseScreen, patch.$values);

  assert.deepEqual(patched.sections[0].items.map((i) => i.id), expected.main_ids);
  const t1 = patched.sections[0].items.find((i) => i.id === "t-1");
  assert.deepEqual(t1.title, { kind: "literal", text: expected.t1_title });

  assert.deepEqual(patched.sheets[0].sections[0].items.map((i) => i.id), expected.sheet_ids);
  const s2 = patched.sheets[0].sections[0].items.find((i) => i.id === "s-2");
  assert.deepEqual(s2.title, { kind: "literal", text: expected.s2_title });

  assert.equal(expected.untouched_section_preserved, true);
  assert.strictEqual(patched.sections[1], baseScreen.sections[1]);
  assert.deepEqual(baseScreen.sections[0].items.map((i) => i.id), ["t-1", "t-2", "t-3"]);
});
