import test from "node:test";
import assert from "node:assert/strict";
import { auditGeometry } from "./deng-geometry-audit.js";

function mockEl({
  tag = "div",
  rect = { left: 0, top: 0, width: 320, height: 48 },
  style = {},
  attrs = {},
  text = "",
  disabled = false,
  scrollWidth = 0,
  clientWidth = 0,
  scrollHeight = 0,
  clientHeight = 0,
  children = [],
  win = null,
} = {}) {
  const fullRect = {
    left: rect.left,
    top: rect.top,
    width: rect.width,
    height: rect.height,
    right: rect.left + rect.width,
    bottom: rect.top + rect.height,
  };
  return {
    tagName: tag.toUpperCase(),
    style,
    disabled,
    textContent: text,
    scrollWidth,
    clientWidth,
    scrollHeight,
    clientHeight,
    children,
    ownerDocument: { defaultView: win },
    getBoundingClientRect: () => fullRect,
    getClientRects: () => (style.display === "none" ? [] : [fullRect]),
    getAttribute: (name) => attrs[name] ?? null,
    hasAttribute: (name) => Object.prototype.hasOwnProperty.call(attrs, name),
  };
}

function makeWin(width = 375, height = 812) {
  return {
    innerWidth: width,
    innerHeight: height,
    getComputedStyle: (el) => el.style || {},
  };
}

test("clean flex layout passes geometry audit with zero findings", () => {
  const win = makeWin();
  const root = mockEl({
    win,
    rect: { left: 0, top: 0, width: 375, height: 400 },
    children: [
      mockEl({
        style: { display: "flex", flexDirection: "row" },
        rect: { left: 0, top: 0, width: 375, height: 44 },
        children: [
          mockEl({
            tag: "span",
            text: "Title",
            rect: { left: 12, top: 10, width: 100, height: 24 },
            scrollWidth: 100,
            clientWidth: 100,
          }),
          mockEl({
            tag: "button",
            text: "Play",
            rect: { left: 280, top: 6, width: 72, height: 32 },
          }),
        ],
      }),
    ],
  });
  const report = auditGeometry(root);
  assert.equal(report.ok, true);
  assert.equal(report.errorCount, 0);
  assert.equal(report.warningCount, 0);
  assert.equal(report.findings.length, 0);
});

test("horizontal overflow is flagged unless inside horizontal scroll container", () => {
  const win = makeWin();
  const badRoot = mockEl({
    win,
    rect: { left: 0, top: 0, width: 375, height: 200 },
    children: [
      mockEl({
        tag: "button",
        attrs: { "data-testid": "wide-btn" },
        rect: { left: 300, top: 0, width: 120, height: 36 },
      }),
    ],
  });
  const badReport = auditGeometry(badRoot);
  assert.equal(badReport.ok, false);
  assert.equal(badReport.findings[0].code, "geo.horizontal_overflow");

  const scrollRoot = mockEl({
    win,
    rect: { left: 0, top: 0, width: 375, height: 200 },
    children: [
      mockEl({
        style: { display: "flex", overflowX: "auto" },
        rect: { left: 0, top: 0, width: 375, height: 48 },
        children: [
          mockEl({
            tag: "button",
            rect: { left: 300, top: 4, width: 120, height: 36 },
          }),
        ],
      }),
    ],
  });
  const okReport = auditGeometry(scrollRoot);
  assert.equal(okReport.ok, true);
  assert.equal(okReport.errorCount, 0);
});

test("zero-size interactive button is flagged as error", () => {
  const win = makeWin();
  const root = mockEl({
    win,
    rect: { left: 0, top: 0, width: 375, height: 200 },
    children: [
      mockEl({
        tag: "button",
        text: "Broken",
        rect: { left: 0, top: 0, width: 0, height: 32 },
      }),
    ],
  });
  const report = auditGeometry(root);
  assert.equal(report.ok, false);
  assert.equal(report.findings[0].code, "geo.zero_size_interactive");
});

test("overlapping flex siblings fail while non-flex overlay children are allowed", () => {
  const win = makeWin();
  const flexOverlap = mockEl({
    win,
    rect: { left: 0, top: 0, width: 375, height: 200 },
    children: [
      mockEl({
        style: { display: "flex" },
        rect: { left: 0, top: 0, width: 375, height: 60 },
        children: [
          mockEl({ rect: { left: 0, top: 0, width: 120, height: 40 } }),
          mockEl({ rect: { left: 100, top: 0, width: 120, height: 40 } }),
        ],
      }),
    ],
  });
  const bad = auditGeometry(flexOverlap);
  assert.equal(bad.ok, false);
  assert.equal(bad.findings[0].code, "geo.sibling_overlap");

  const overlay = mockEl({
    win,
    rect: { left: 0, top: 0, width: 375, height: 200 },
    children: [
      mockEl({
        style: { position: "relative" },
        rect: { left: 0, top: 0, width: 375, height: 60 },
        children: [
          mockEl({ rect: { left: 0, top: 0, width: 120, height: 40 } }),
          mockEl({ rect: { left: 0, top: 0, width: 120, height: 40 } }),
        ],
      }),
    ],
  });
  const ok = auditGeometry(overlay);
  assert.equal(ok.ok, true);
  assert.equal(ok.findings.length, 0);
});

test("unintentional text truncation warns while ellipsis suppresses warning", () => {
  const win = makeWin();
  const root = mockEl({
    win,
    rect: { left: 0, top: 0, width: 375, height: 200 },
    children: [
      mockEl({
        tag: "span",
        text: "Too long text without clamping",
        rect: { left: 0, top: 0, width: 100, height: 20 },
        scrollWidth: 180,
        clientWidth: 100,
        scrollHeight: 20,
        clientHeight: 20,
      }),
      mockEl({
        tag: "span",
        text: "Intentional ellipsis text",
        style: { textOverflow: "ellipsis" },
        rect: { left: 0, top: 30, width: 100, height: 20 },
        scrollWidth: 180,
        clientWidth: 100,
        scrollHeight: 20,
        clientHeight: 20,
      }),
    ],
  });
  const report = auditGeometry(root);
  assert.equal(report.ok, true);
  assert.equal(report.warningCount, 1);
  assert.equal(report.findings[0].code, "geo.text_truncation");
});

test("small touch target warns by default and respects off policy", () => {
  const win = makeWin();
  const root = mockEl({
    win,
    rect: { left: 0, top: 0, width: 375, height: 200 },
    children: [
      mockEl({
        tag: "button",
        text: "x",
        rect: { left: 0, top: 0, width: 18, height: 18 },
      }),
    ],
  });
  const warned = auditGeometry(root);
  assert.equal(warned.ok, true);
  assert.equal(warned.warningCount, 1);
  assert.equal(warned.findings[0].code, "geo.small_touch_target");

  const suppressed = auditGeometry(root, { touchTargetLevel: "off" });
  assert.equal(suppressed.warningCount, 0);
  assert.equal(suppressed.findings.length, 0);
});
