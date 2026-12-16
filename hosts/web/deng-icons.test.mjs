import test from "node:test";
import assert from "node:assert/strict";
import {
  SYMBOLS,
  isSafeSvgPath,
  isLocalAsset,
  createSvgIcon,
  createImageIcon,
  symbol,
  checkmark,
} from "./deng-icons.js";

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

test("isSafeSvgPath accepts valid 24x24 path data and all built-in SYMBOLS", () => {
  assert.equal(isSafeSvgPath("M3 13h4l3-7 4 14 3-7h4"), true);
  assert.equal(isSafeSvgPath("m0 0l10 10"), true);
  assert.equal(isSafeSvgPath("M1.5 -2.25e1\nL12 +4.5Z"), true);
  assert.equal(isSafeSvgPath("M0\t0\r\nH24"), true);
  for (const [name, d] of Object.entries(SYMBOLS)) {
    assert.equal(isSafeSvgPath(d), true, `built-in symbol ${name} must pass`);
  }
});

test("isSafeSvgPath rejects empty, oversized, move-less, or unsafe path data", () => {
  assert.equal(isSafeSvgPath(""), false);
  assert.equal(isSafeSvgPath(null), false);
  assert.equal(isSafeSvgPath(undefined), false);
  assert.equal(isSafeSvgPath(123), false);
  assert.equal(isSafeSvgPath("L10 10"), false);
  assert.equal(isSafeSvgPath(`M0 0${"L1 1".repeat(600)}`), false);
  assert.equal(isSafeSvgPath("M0 0<script>"), false);
  assert.equal(isSafeSvgPath("M0 0;alert(1)"), false);
  assert.equal(isSafeSvgPath('M0 0"onload=x'), false);
  assert.equal(isSafeSvgPath("M0 0(1)"), false);
});

test("isLocalAsset accepts clean relative asset paths and rejects traversal/URLs", () => {
  assert.equal(isLocalAsset("icons/pulse.svg"), true);
  assert.equal(isLocalAsset("logo-2x.png"), true);
  assert.equal(isLocalAsset("assets/v1/icon_dark.webp"), true);
  assert.equal(isLocalAsset("badge.png"), true);

  assert.equal(isLocalAsset(""), false);
  assert.equal(isLocalAsset(null), false);
  assert.equal(isLocalAsset(undefined), false);
  assert.equal(isLocalAsset(42), false);
  assert.equal(isLocalAsset("a".repeat(513)), false);
  assert.equal(isLocalAsset("/icons/a.svg"), false);
  assert.equal(isLocalAsset("../secret.svg"), false);
  assert.equal(isLocalAsset("icons/../a.svg"), false);
  assert.equal(isLocalAsset("//cdn.example/a.svg"), false);
  assert.equal(isLocalAsset("https://example.com/a.svg"), false);
  assert.equal(isLocalAsset("data:image/svg+xml,foo"), false);
  assert.equal(isLocalAsset("icons/my icon.svg"), false);
  assert.equal(isLocalAsset("icons/a.svg?v=1"), false);
  assert.equal(isLocalAsset("icons/a.svg#frag"), false);
});

test("createSvgIcon, createImageIcon, symbol, and checkmark render, validate, and cache cleanly", () => {
  const restore = installFakeDocument();
  try {
    const home = symbol("home");
    assert.equal(home.className, "du-icon");
    assert.equal(home.getAttribute("aria-hidden"), "true");
    assert.equal(home.children.length, 1);
    assert.equal(home.children[0].tagName, "svg");
    assert.equal(home.children[0].getAttribute("viewBox"), "0 0 24 24");
    assert.equal(home.children[0].getAttribute("focusable"), "false");
    assert.equal(home.children[0].children[0].tagName, "path");
    assert.equal(home.children[0].children[0].getAttribute("d"), SYMBOLS.home);

    const customSvg = symbol("svg:M3 13h4l3-7 4 14 3-7h4");
    assert.equal(customSvg.children.length, 1);
    assert.equal(customSvg.children[0].children[0].getAttribute("d"), "M3 13h4l3-7 4 14 3-7h4");

    assert.equal(symbol("svg:L0 0").children.length, 0);
    assert.equal(symbol("svg:M0 0<script>").children.length, 0);

    const assetIcon = symbol("asset:icons/pulse.svg");
    assert.equal(assetIcon.children.length, 1);
    assert.equal(assetIcon.children[0].tagName, "img");
    assert.equal(assetIcon.children[0].src, "icons/pulse.svg");
    assert.equal(assetIcon.children[0].alt, "");
    assert.equal(assetIcon.children[0].decoding, "async");

    assert.equal(symbol("asset:../evil.svg").children.length, 0);
    assert.equal(symbol("asset:https://evil.test/a.png").children.length, 0);
    assert.equal(symbol("nonexistent_icon").children.length, 0);

    assert.equal(createSvgIcon(null, "custom-cls").className, "custom-cls");
    assert.equal(createImageIcon("../bad.png", "custom-img").children.length, 0);

    const mark = checkmark();
    assert.equal(mark.classList.contains("du-icon"), true);
    assert.equal(mark.classList.contains("du-checkmark"), true);
    assert.equal(mark.children.length, 1);
    assert.equal(mark.children[0].children[0].getAttribute("d"), SYMBOLS.check);

    const cachedA = symbol("sparkles");
    const cachedB = symbol("sparkles");
    assert.notEqual(cachedA, cachedB);
    assert.equal(cachedB.children[0].children[0].getAttribute("d"), SYMBOLS.sparkles);

    for (let i = 0; i < 270; i++) {
      const evicted = symbol(`svg:M0 ${i}h10`);
      assert.equal(evicted.children.length, 1);
    }
  } finally {
    restore();
  }
});
