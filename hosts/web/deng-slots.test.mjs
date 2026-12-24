import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import {
  applyValuesPatchToScreen,
  attachDengCoreWorker,
  capabilityError,
  capabilityOk,
  createDengCore,
  createFrameCoalescer,
  createWorkerDengCore,
  isValuesPatch,
} from "./deng-core.js";
import {
  createSliderThrottle,
  mountSemantic,
} from "../../dist/web/reading/deng-semantic.js";
import { renderComposition } from "./deng-composition.js";
import { reconcile } from "./deng-keyed.js";

function installFakeDom() {
  const prevDoc = globalThis.document;
  const prevMatchMedia = globalThis.matchMedia;
  const prevWindow = globalThis.window;

  function matchesSimple(el, selector) {
    if (selector.includes(",")) {
      return selector.split(",").some((part) => matchesSimple(el, part.trim()));
    }
    if (selector.startsWith(":scope > ")) selector = selector.slice(":scope > ".length);
    if (selector.startsWith(".")) return el.classList.contains(selector.slice(1));
    if (selector === "[data-du-id]") return el.dataset.duId !== undefined;
    if (selector === "[data-du-section]") return el.dataset.duSection !== undefined;
    const attrMatch = /^\[([a-zA-Z0-9_-]+)="([^"]*)"\]$/.exec(selector);
    if (attrMatch) {
      const [, name, val] = attrMatch;
      const attrVal = el.getAttribute(name);
      if (attrVal !== null) return attrVal === val;
      if (name.startsWith("data-")) {
        const camel = name.slice(5).replace(/-([a-z])/g, (_, ch) => ch.toUpperCase());
        return el.dataset[camel] === val;
      }
      return false;
    }
    return el.localName === selector;
  }

  function makeStyle() {
    const props = new Map();
    return {
      setProperty(k, v) { props.set(k, String(v)); },
      getPropertyValue(k) { return props.get(k) ?? ""; },
      removeProperty(k) { props.delete(k); },
    };
  }

  function makeNode(tag) {
    const attrs = new Map();
    const classes = new Set();
    const listeners = new Map();
    const dataset = {};
    const children = [];
    const el = {
      tagName: tag.toUpperCase(),
      localName: tag,
      ownerDocument: null,
      parentElement: null,
      get parentNode() { return this.parentElement; },
      children,
      attrs,
      dataset,
      style: makeStyle(),
      hidden: false,
      disabled: false,
      open: false,
      value: "",
      type: "",
      min: "",
      max: "",
      step: "",
      placeholder: "",
      rows: 1,
      scrollTop: 0,
      complete: false,
      naturalWidth: 0,
      get src() { return attrs.get("src") ?? ""; },
      set src(v) { attrs.set("src", String(v)); },
      classList: {
        add(...names) { for (const n of names) if (n) classes.add(n); },
        remove(...names) { for (const n of names) classes.delete(n); },
        toggle(name, force) {
          if (force === undefined) {
            if (classes.has(name)) { classes.delete(name); return false; }
            classes.add(name);
            return true;
          }
          if (force) classes.add(name);
          else classes.delete(name);
          return Boolean(force);
        },
        contains(name) { return classes.has(name); },
      },
      get className() { return Array.from(classes).join(" "); },
      set className(v) {
        classes.clear();
        for (const n of String(v || "").split(/\s+/)) if (n) classes.add(n);
      },
      get isConnected() {
        let cur = this;
        while (cur) {
          if (cur === doc.body) return true;
          cur = cur.parentElement;
        }
        return false;
      },
      get firstElementChild() { return children[0] ?? null; },
      get lastElementChild() { return children[children.length - 1] ?? null; },
      get childElementCount() { return children.length; },
      _text: "",
      get textContent() { return this._text; },
      set textContent(v) {
        this._text = String(v ?? "");
        children.length = 0;
      },
      append(...nodes) {
        for (const n of nodes) {
          if (!n) continue;
          if (n._isFragment) {
            const items = n.children.slice();
            n.children.length = 0;
            this.append(...items);
            continue;
          }
          if (n.parentElement) {
            const idx = n.parentElement.children.indexOf(n);
            if (idx >= 0) n.parentElement.children.splice(idx, 1);
          }
          n.parentElement = this;
          children.push(n);
        }
      },
      insertBefore(node, anchor) {
        if (!node) return node;
        if (node._isFragment) {
          const items = node.children.slice();
          node.children.length = 0;
          for (const item of items) this.insertBefore(item, anchor);
          return node;
        }
        if (node.parentElement) {
          const oldIdx = node.parentElement.children.indexOf(node);
          if (oldIdx >= 0) node.parentElement.children.splice(oldIdx, 1);
        }
        node.parentElement = this;
        const idx = anchor ? children.indexOf(anchor) : -1;
        if (idx >= 0) children.splice(idx, 0, node);
        else children.push(node);
        return node;
      },
      prepend(...nodes) {
        for (let i = nodes.length - 1; i >= 0; i -= 1) {
          const n = nodes[i];
          if (!n) continue;
          n.parentElement = this;
          children.unshift(n);
        }
      },
      after(...nodes) {
        if (!this.parentElement) return;
        const siblings = this.parentElement.children;
        const idx = siblings.indexOf(this);
        for (let i = 0; i < nodes.length; i += 1) {
          const n = nodes[i];
          n.parentElement = this.parentElement;
          siblings.splice(idx + 1 + i, 0, n);
        }
      },
      replaceChildren(...nodes) {
        for (const c of children) c.parentElement = null;
        children.length = 0;
        this.append(...nodes);
      },
      remove() {
        if (!this.parentElement) return;
        const siblings = this.parentElement.children;
        const idx = siblings.indexOf(this);
        if (idx >= 0) siblings.splice(idx, 1);
        this.parentElement = null;
      },
      setAttribute(name, val) {
        if (name === "class") { this.className = val; return; }
        attrs.set(name, String(val));
      },
      getAttribute(name) { return attrs.get(name) ?? null; },
      hasAttribute(name) { return attrs.has(name); },
      removeAttribute(name) {
        if (name === "style") this.style = makeStyle();
        else attrs.delete(name);
      },
      contains(target) {
        if (target === this) return true;
        return children.some((c) => c.contains(target));
      },
      querySelector(sel) {
        if (sel.startsWith(":scope > ")) {
          return children.find((c) => matchesSimple(c, sel)) ?? null;
        }
        for (const c of children) {
          if (matchesSimple(c, sel)) return c;
          const nested = c.querySelector(sel);
          if (nested) return nested;
        }
        return null;
      },
      querySelectorAll(sel) {
        const out = [];
        for (const c of children) {
          if (matchesSimple(c, sel)) out.push(c);
          out.push(...c.querySelectorAll(sel));
        }
        return out;
      },
      addEventListener(type, fn) {
        if (!listeners.has(type)) listeners.set(type, []);
        listeners.get(type).push(fn);
      },
      removeEventListener(type, fn) {
        const list = listeners.get(type);
        if (!list) return;
        const idx = list.indexOf(fn);
        if (idx >= 0) list.splice(idx, 1);
      },
      dispatchEvent(ev) {
        const list = listeners.get(ev.type) ?? [];
        for (const fn of list) fn({ ...ev, target: this, currentTarget: this });
        return true;
      },
      show() { this.open = true; },
      showModal() { this.open = true; },
      close() { this.open = false; },
      matches() { return false; },
      getAnimations() { return []; },
      focus() { doc.activeElement = this; },
      cloneNode(deep = false) {
        const copy = makeNode(tag);
        copy.className = this.className;
        for (const [k, v] of attrs.entries()) copy.attrs.set(k, v);
        Object.assign(copy.dataset, dataset);
        if (this._text) copy._text = this._text;
        if (deep) {
          for (const c of children) copy.append(c.cloneNode(true));
        }
        return copy;
      },
    };
    el.ownerDocument = doc;
    return el;
  }

  const doc = {
    body: null,
    activeElement: null,
    documentElement: null,
    createElement(tag) { return makeNode(tag); },
    createElementNS(_ns, tag) { return makeNode(tag); },
    createDocumentFragment() {
      const frag = makeNode("#fragment");
      frag._isFragment = true;
      return frag;
    },
    addEventListener() {},
    removeEventListener() {},
  };
  doc.documentElement = makeNode("html");
  doc.body = makeNode("body");
  globalThis.document = doc;
  globalThis.matchMedia = () => ({
    matches: false,
    addEventListener() {},
    removeEventListener() {},
  });
  return () => {
    globalThis.document = prevDoc;
    globalThis.matchMedia = prevMatchMedia;
    globalThis.window = prevWindow;
  };
}

function sampleScreen({
  title = "Home",
  statusTitle = "Idle",
  statusSub = "Waiting",
  statusVal = "0",
  vol = 0.25,
  volLabel = "25%",
  query = "ab",
  note = "first",
  due = "2026-12-16",
  alerts = false,
  confirmAlerts = false,
  completed = 2,
  progressLabel = "20%",
  statTitle = "10 ms",
  extra = false,
} = {}) {
  const lit = (s) => ({ kind: "literal", text: s });
  const statsItems = [
    {
      kind: "row",
      id: "stat",
      title: lit(statTitle),
      subtitle: null,
      value: null,
      icon: null,
      tone: "default",
      accessory: { kind: "none" },
      disabled: false,
      action: null,
      actions: [],
    },
  ];
  const mainItems = [
    {
      kind: "row",
      id: "status",
      title: lit(statusTitle),
      subtitle: statusSub == null ? null : lit(statusSub),
      value: statusVal == null ? null : lit(statusVal),
      icon: null,
      tone: "default",
      accessory: { kind: "none" },
      disabled: false,
      action: null,
      actions: [],
    },
    {
      kind: "slider",
      id: "vol",
      title: lit("Volume"),
      value: vol,
      min: 0,
      max: 1,
      step: 0.05,
      label: volLabel == null ? null : lit(volLabel),
      disabled: false,
    },
    {
      kind: "text_field",
      id: "query",
      title: lit("Search"),
      value: query,
      placeholder: lit("Type"),
      disabled: false,
    },
    {
      kind: "text_area",
      id: "note",
      title: lit("Notes"),
      value: note,
      placeholder: lit(""),
      disabled: false,
      min_lines: 2,
      max_lines: 5,
    },
    {
      kind: "date_picker",
      id: "due",
      title: lit("Due"),
      value: due,
      mode: "date",
      min: null,
      max: null,
      disabled: false,
    },
    {
      kind: "toggle",
      id: "alerts",
      title: lit("Alerts"),
      subtitle: null,
      checked: alerts,
      action: { event_json: { type: "toggle_alerts" }, open_sheet: null, dismiss_sheet: false,
        confirm: confirmAlerts ? { title: lit("Change alerts?"), body: null,
          confirm_label: lit("OK"), cancel_label: null, destructive: false } : null },
    },
    {
      kind: "progress",
      id: "sync",
      title: lit("Sync"),
      completed,
      total: 10,
      label: lit(progressLabel),
    },
  ];
  if (extra) {
    mainItems.push({
      kind: "row",
      id: "extra",
      title: lit("Extra Row"),
      subtitle: null,
      value: null,
      icon: null,
      tone: "default",
      accessory: { kind: "none" },
      disabled: false,
      action: null,
      actions: [],
    });
  }
  return {
    id: "home",
    title: lit(title),
    title_mode: "large",
    sections: [
      { id: "controls", header: lit("Controls"), footer: null, items: mainItems },
      {
        id: "stats",
        header: lit("Stats"),
        footer: null,
        items: statsItems,
        composition: {
          kind: "column",
          slot: -1,
          children: [
            {
              kind: "text",
              slot: 0,
              children: [],
              gap: 0,
              run_gap: 0,
              align: "stretch",
              axis: "",
              below: 0,
              weight: 0,
              typography: { size: 16, weight: 600, line_height: 1.5, tracking: 0, heading: 0 },
            },
          ],
          gap: 12,
          run_gap: 0,
          align: "stretch",
          axis: "",
          below: 0,
          weight: 0,
        },
      },
    ],
    sheets: [],
  };
}

test("applyValuesPatchToScreen and createDengCore merge slices and isolate custom telemetry slice", () => {
  const full = sampleScreen();
  let rev = 1;
  const bundle = {
    deng_snapshot() {
      return JSON.stringify({
        rev,
        view_model: {},
        changed: true,
        pending_effects: 0,
        active_subscriptions: 0,
        changed_slices: ["main", "telemetry"],
        slices: { main: full, telemetry: { fps: 60 } },
        effects: [],
      });
    },
    deng_dispatch(raw) {
      rev += 1;
      const ev = JSON.parse(raw);
      if (ev.type === "telemetry") {
        return JSON.stringify({
          rev,
          changed: false,
          pending_effects: 0,
          changed_slices: ["telemetry"],
          slices: { telemetry: { fps: 120 } },
          effects: [],
        });
      }
      return JSON.stringify({
        rev,
        changed: false,
        pending_effects: 0,
        changed_slices: ["main"],
        slices: {
          main: {
            $values: {
              $title: "Home *",
              vol: 0.75,
              "vol.$label": null,
            },
          },
        },
        effects: [],
      });
    },
  };
  const core = createDengCore(bundle);
  const mainEvents = [];
  const telemetryEvents = [];
  core.subscribeSlice("main", (val) => mainEvents.push(val));
  core.subscribeSlice("telemetry", (val) => telemetryEvents.push(val));
  core.start();

  assert.equal(mainEvents.length, 1);
  assert.equal(telemetryEvents.length, 1);

  core.dispatch({ type: "telemetry" });
  assert.equal(mainEvents.length, 1);
  assert.equal(telemetryEvents.length, 2);
  assert.deepEqual(telemetryEvents[1], { fps: 120 });

  core.dispatch({ type: "slide" });
  assert.equal(mainEvents.length, 2);
  assert.equal(isValuesPatch(mainEvents[1]), true);

  // Stored slice & late subscriber receive complete merged screen
  const late = [];
  core.subscribeSlice("main", (val) => late.push(val));
  assert.equal(late.length, 1);
  assert.equal(late[0].title.text, "Home *");
  const volItem = late[0].sections[0].items.find((x) => x.id === "vol");
  assert.equal(volItem.value, 0.75);
  assert.equal(volItem.label, null);

  assert.deepEqual(
    applyValuesPatchToScreen(full, { "$title": "Direct" }).title,
    { kind: "literal", text: "Direct" },
  );
});

test("mountSemantic applies $values patches in-place preserving DOM nodes and falls back on structural changes", () => {
  const restore = installFakeDom();
  try {
    const root = document.createElement("div");
    document.body.append(root);

    let rev = 1;
    const dispatched = [];
    const bundle = {
      deng_snapshot() {
        return JSON.stringify({
          rev,
          view_model: {},
          changed: true,
          pending_effects: 0,
          active_subscriptions: 0,
          changed_slices: ["main"],
          slices: { main: sampleScreen({ confirmAlerts: true }) },
          effects: [],
        });
      },
      deng_dispatch(raw) {
        rev += 1;
        const ev = JSON.parse(raw);
        dispatched.push(ev);
        if (ev.kind === "add_extra") {
          return JSON.stringify({
            rev,
            changed: true,
            pending_effects: 0,
            changed_slices: ["main"],
            slices: { main: sampleScreen({ extra: true, statTitle: "20 ms", confirmAlerts: true }) },
            effects: [],
          });
        }
        return JSON.stringify({
          rev,
          changed: false,
          pending_effects: 0,
          changed_slices: ["main"],
          slices: {
            main: {
              $values: {
                $title: "Home *",
                status: "Done",
                "status.$subtitle": null,
                "status.$value": "2",
                vol: 0.75,
                "vol.$label": null,
                query: "xyz",
                note: "line1\nline2",
                due: "2026-12-20",
                alerts: true,
                sync: { completed: 5, label: "50%" },
                stat: "15 ms",
              },
            },
          },
          effects: [],
        });
      },
    };
    const core = createDengCore(bundle);
    const errors = [];
    const view = mountSemantic(root, core, "main", {
      onError: (e) => errors.push(e),
    });
    core.start();
    assert.deepEqual(errors, []);

    const h1 = root.querySelector("h1");
    const sectionControls = root.querySelectorAll("section")[0];
    const sliderRange = root.querySelectorAll("[data-du-id]").find((e) => e.dataset.duId === "vol");
    const queryInput = root.querySelectorAll("[data-du-id]").find((e) => e.dataset.duId === "query");
    const alertsSwitch = root.querySelectorAll("[data-du-id]").find((e) => e.dataset.duId === "alerts");
    const statNode = root.querySelectorAll("[data-du-id]").find((e) => e.dataset.duId === "stat");
    const progressEl = root.querySelector(".du-progress");

    assert.equal(h1.textContent, "Home");
    assert.equal(statNode.textContent, "10 ms");

    const confirm = root.querySelector(".du-confirm");
    assert.ok(view.command({ cmd: "activate", id: "alerts", rev: view.inspect().rev }).ok);
    assert.equal(confirm.open, true);
    core.dispatch({ kind: "patch_values" });
    assert.equal(confirm.open, false);
    assert.deepEqual(errors, []);

    // Exact same DOM node references preserved
    assert.equal(root.querySelector("h1"), h1);
    assert.equal(root.querySelectorAll("section")[0], sectionControls);
    assert.equal(root.querySelectorAll("[data-du-id]").find((e) => e.dataset.duId === "vol"), sliderRange);
    assert.equal(root.querySelectorAll("[data-du-id]").find((e) => e.dataset.duId === "query"), queryInput);
    assert.equal(root.querySelectorAll("[data-du-id]").find((e) => e.dataset.duId === "alerts"), alertsSwitch);
    assert.equal(root.querySelectorAll("[data-du-id]").find((e) => e.dataset.duId === "stat"), statNode);
    assert.equal(root.querySelector(".du-progress"), progressEl);

    // Slot values updated in place
    assert.equal(h1.textContent, "Home *");
    assert.equal(sliderRange.value, "0.75");
    assert.equal(sliderRange.parentElement.querySelector(".du-slider-val").textContent, "0.75");
    assert.equal(queryInput.value, "xyz");
    assert.equal(alertsSwitch.getAttribute("aria-checked"), "true");
    assert.equal(statNode.textContent, "15 ms");
    assert.equal(progressEl.getAttribute("aria-valuenow"), "5");
    assert.equal(progressEl.getAttribute("aria-valuetext"), "50%");

    // Slider local drag throttle + flush on change
    sliderRange.dispatchEvent({ type: "pointerdown" });
    sliderRange.value = "0.85";
    sliderRange.dispatchEvent({ type: "input" });
    // First drag tick sends right away and updates label locally
    assert.equal(sliderRange.parentElement.querySelector(".du-slider-val").textContent, "0.85");
    const countAfterFirst = dispatched.length;
    sliderRange.value = "0.9";
    sliderRange.dispatchEvent({ type: "input" });
    // Coalesced within 32ms window
    assert.equal(dispatched.length, countAfterFirst);
    sliderRange.value = "0.95";
    sliderRange.dispatchEvent({ type: "change" });
    // Guaranteed flush on change
    assert.equal(dispatched.length, countAfterFirst + 1);
    assert.deepEqual(dispatched[dispatched.length - 1], { $dengui_input: { id: "vol", kind: "slider", value: 0.95 } });

    // Structural change falls back smoothly to full paintRoot
    core.dispatch({ kind: "add_extra" });
    assert.deepEqual(errors, []);
    const allTexts = root.querySelectorAll("strong").map((el) => el.textContent);
    assert.equal(allTexts.includes("Extra Row"), true);
    // The full screen restores the original values after a patch.
    assert.equal(root.querySelectorAll("[data-du-id]").find((e) => e.dataset.duId === "alerts").getAttribute("aria-checked"), "false");
    assert.equal(root.querySelector(".du-progress").getAttribute("aria-valuenow"), "2");
    assert.equal(root.querySelectorAll("[data-du-id]").find((e) => e.dataset.duId === "stat").textContent, "20 ms");

    view.destroy();
  } finally {
    restore();
  }
});

test("createSliderThrottle coalesces 120Hz bursts to 32ms intervals and flushes final value", async () => {
  let clock = 0;
  const sent = [];
  const throttle = createSliderThrottle(32, (v) => sent.push({ t: clock, v }), () => clock);

  clock = 0;
  throttle.onInput(0.1);
  assert.deepEqual(sent, [{ t: 0, v: 0.1 }]);

  clock = 8;
  throttle.onInput(0.2);
  clock = 16;
  throttle.onInput(0.3);
  clock = 24;
  throttle.onInput(0.4);
  assert.equal(sent.length, 1);

  clock = 40;
  await new Promise((r) => setTimeout(r, 45));
  assert.equal(sent.length, 2);
  assert.equal(sent[1].v, 0.4);

  throttle.onInput(0.45);
  throttle.flush(0.99);
  assert.equal(sent[sent.length - 1].v, 0.99);
  throttle.dispose();
});

test("renderComposition applies gradient CSS, data-material, text gradients, and image states", () => {
  const restore = installFakeDom();
  try {
    const host = document.createElement("div");
    const tree = {
      kind: "column",
      slot: -1,
      gap: 8,
      run_gap: 0,
      align: "stretch",
      axis: "",
      below: 0,
      weight: 0,
      modifiers: [
        { kind: "padding", top: 12, trailing: 16, bottom: 12, leading: 16 },
        { kind: "clip_rounded", radius: 16 },
        { kind: "shadow", elevation: 2 },
        { kind: "material", material: "regular" },
        {
          kind: "gradient",
          gradient: {
            kind: "linear",
            angle: 135,
            cx: 50,
            cy: 50,
            stops: [
              { position: 0, paint: { light: 0x0f766e, dark: 0x134e4a, opacity: 92 } },
              { position: 100, paint: { light: 0x1d4ed8, dark: 0x1e3a8a, opacity: 88 } },
            ],
          },
        },
      ],
      children: [
        {
          kind: "text",
          slot: 0,
          children: [],
          gap: 0,
          run_gap: 0,
          align: "stretch",
          axis: "",
          below: 0,
          weight: 0,
          typography: {
            size: 24,
            weight: 700,
            line_height: 1.3,
            tracking: 0,
            color: null,
            heading: 2,
            gradient: {
              kind: "radial",
              angle: 0,
              cx: 30,
              cy: 40,
              stops: [
                { position: 0, paint: { light: 0xffffff, dark: 0xf0f9ff, opacity: 100 } },
                { position: 100, paint: { light: 0x7dd3fc, dark: 0x38bdf8, opacity: 100 } },
              ],
            },
          },
        },
        {
          kind: "image",
          slot: 1,
          children: [],
          gap: 0,
          run_gap: 0,
          align: "stretch",
          axis: "",
          below: 0,
          weight: 0,
          modifiers: [{ kind: "clip_rounded", radius: 12 }],
          image: {
            src: "https://example.com/pic.jpg",
            dark: "https://example.com/pic.jpg",
            fit: "cover",
            ratio: 1.5,
          },
        },
      ],
    };
    const items = [
      { kind: "row", id: "hero", title: { kind: "literal", text: "Studio" } },
      { kind: "row", id: "pic", title: { kind: "literal", text: "Cover" } },
    ];
    renderComposition(
      host,
      tree,
      items,
      [{ el: document.createElement("div") }, { el: document.createElement("div") }],
      {
        node: (tag, cls) => {
          const el = document.createElement(tag);
          if (cls) el.className = cls;
          return el;
        },
        text: (lbl) => lbl?.text ?? "",
        reconcile,
        getDarkMedia: () => "(prefers-color-scheme: dark)",
      },
      null,
      0,
    );
    const rootNode = host.firstElementChild;
    assert.equal(rootNode.dataset.material, "regular");
    assert.equal(rootNode.dataset.elevation, "2");
    assert.equal(rootNode.style.backgroundImage.startsWith("linear-gradient(135deg,"), true);
    assert.equal(rootNode.style.columnGap, "8px");
    assert.equal(rootNode.style.rowGap, "8px");
    assert.equal(rootNode.style.backgroundColor, "");

    const textNode = rootNode.children[0];
    assert.equal(textNode.classList.contains("du-text-gradient"), true);
    assert.equal(textNode.style.backgroundImage.startsWith("radial-gradient(circle at 30% 40%,"), true);
    assert.equal(textNode.style.color, "");

    const imgNode = rootNode.children[1];
    const imgEl = imgNode.firstElementChild.children[1];
    assert.equal(imgNode.classList.contains("du-img-loading"), true);
    imgEl.dispatchEvent({ type: "load" });
    assert.equal(imgNode.classList.contains("du-img-loading"), false);
    assert.equal(imgNode.classList.contains("du-img-error"), false);
    imgEl.dispatchEvent({ type: "error" });
    assert.equal(imgNode.classList.contains("du-img-error"), true);
  } finally {
    restore();
  }
});

test("mountSemantic manages renderCustomSlot lifecycle, fallback, and interactive auto-dismiss toast", async () => {
  const restore = installFakeDom();
  try {
    const customSection = (includeSlot) => ({
      id: "sec",
      header: null,
      footer: null,
      items: includeSlot
        ? [{
            kind: "row",
            id: "wave",
            title: { kind: "literal", text: "Waveform fallback" },
            subtitle: null,
            value: null,
            icon: null,
            tone: "default",
            accessory: { kind: "none" },
            disabled: false,
            action: null,
            actions: [],
          }]
        : [{ kind: "divider" }],
      composition: includeSlot
        ? {
            kind: "custom",
            slot: 0,
            children: [],
            gap: 0,
            run_gap: 0,
            align: "stretch",
            axis: "",
            below: 0,
            weight: 0,
            modifiers: [{ kind: "clip_rounded", radius: 12 }],
            custom: { id: "wave", slice: "telemetry", ratio: 2.0 },
          }
        : undefined,
    });
    const screen1 = {
      id: "home",
      title: { kind: "literal", text: "Home" },
      title_mode: "large",
      sections: [customSection(true)],
      sheets: [],
      toast: {
        id: "t1",
        message: { kind: "literal", text: "Preset applied" },
        tone: "positive",
        duration_ms: 25,
        action: {
          id: "undo",
          label: { kind: "literal", text: "Undo" },
          icon: null,
          role: "secondary",
          disabled: false,
          action: { event_json: { kind: "undo" }, open_sheet: null, dismiss_sheet: false, confirm: null },
        },
        on_dismiss: { event_json: { kind: "dismiss_toast" }, open_sheet: null, dismiss_sheet: false, confirm: null },
      },
    };
    let phase = 1;
    const dispatched = [];
    const bundle = {
      deng_snapshot() {
        return JSON.stringify({
          rev: 1,
          view_model: {},
          changed: true,
          pending_effects: 0,
          active_subscriptions: 0,
          changed_slices: ["main"],
          slices: { main: screen1 },
          effects: [],
        });
      },
      deng_dispatch(raw) {
        const ev = JSON.parse(raw);
        dispatched.push(ev);
        if (ev.kind === "hide_slot") {
          phase = 2;
          return JSON.stringify({
            rev: 2,
            changed: true,
            pending_effects: 0,
            active_subscriptions: 0,
            changed_slices: ["main"],
            slices: {
              main: { ...screen1, sections: [customSection(false)], toast: { ...screen1.toast, id: "t2", duration_ms: 20 } },
            },
            effects: [],
          });
        }
        return JSON.stringify({ rev: 3, changed: false, pending_effects: 0, active_subscriptions: 0, changed_slices: [], slices: {}, effects: [] });
      },
    };

    const core = createDengCore(bundle);
    const root = document.createElement("div");
    document.body.append(root);
    let mounts = 0;
    let destroys = 0;
    const canvas = document.createElement("canvas");
    const view = mountSemantic(root, core, "main", {
      renderCustomSlot(info) {
        if (info.id !== "wave") return null;
        mounts += 1;
        return { element: canvas, destroy() { destroys += 1; } };
      },
    });
    core.start();

    assert.equal(mounts, 1);
    assert.equal(destroys, 0);
    assert.equal(root.querySelector(".du-node")?.firstElementChild, canvas);

    const toastEl = root.querySelector(".du-toast");
    assert.equal(toastEl.hidden, false);
    assert.equal(toastEl.dataset.tone, "positive");
    assert.equal(toastEl.querySelector(".du-toast-msg").textContent, "Preset applied");

    // Click toast action -> dispatches undo and hides toast
    toastEl.querySelector(".du-toast-action").dispatchEvent({ type: "click" });
    assert.equal(toastEl.hidden, true);
    assert.deepEqual(dispatched, [{ kind: "undo" }]);

    // Remove custom slot via structural update -> calls destroy() and shows t2
    core.dispatch({ kind: "hide_slot" });
    assert.equal(phase, 2);
    assert.equal(destroys, 1);
    assert.equal(toastEl.hidden, false);

    // Wait for t2 auto-dismiss -> dispatches dismiss_toast and hides toast
    await new Promise((r) => setTimeout(r, 45));
    assert.equal(toastEl.hidden, true);
    assert.deepEqual(dispatched.at(-1), { kind: "dismiss_toast" });

    // Without renderCustomSlot registered, renders accessible fallback
    const root2 = document.createElement("div");
    document.body.append(root2);
    const core2 = createDengCore(bundle);
    const viewFallback = mountSemantic(root2, core2, "main");
    core2.start();
    assert.equal(root2.querySelector(".du-custom-fallback").textContent, "Waveform fallback");

    view.destroy();
    viewFallback.destroy();
  } finally {
    restore();
  }
});

test("mountSemantic renders search bar, applies programmatic focus once per seq, and handles keyboard shortcuts", () => {
  const restore = installFakeDom();
  try {
    let queryValue = "ab";
    let focusTarget = { id: "search-box", seq: 1 };
    let seqPhase = 1;
    const dispatched = [];
    const lit = (text) => ({ kind: "literal", text });
    const makeScreen = () => ({
      id: "studio",
      title: lit("Studio"),
      title_mode: "large",
      sections: [
        {
          id: "form",
          header: null,
          footer: null,
          items: [
            {
              kind: "text_field",
              id: "notes",
              title: lit("Notes"),
              value: "hello",
              placeholder: lit(""),
              disabled: false,
            },
          ],
        },
      ],
      sheets: [],
      search: {
        id: "search-box",
        value: queryValue,
        placeholder: lit("Search"),
        disabled: false,
        on_submit: { event_json: { kind: "submit" }, open_sheet: null, dismiss_sheet: false, confirm: null },
      },
      focus: focusTarget,
      shortcuts: [
        {
          id: "sc-search",
          key: "k",
          modifiers: ["primary"],
          label: lit("Focus Search"),
          action: { event_json: { kind: "focus_search" }, open_sheet: null, dismiss_sheet: false, confirm: null },
          allow_in_input: true,
        },
        {
          id: "sc-slash",
          key: "slash",
          modifiers: [],
          label: lit("Quick"),
          action: { event_json: { kind: "quick_slash" }, open_sheet: null, dismiss_sheet: false, confirm: null },
          allow_in_input: false,
        },
      ],
    });
    const bundle = {
      deng_snapshot() {
        return JSON.stringify({
          rev: 1,
          view_model: {},
          changed: true,
          pending_effects: 0,
          active_subscriptions: 0,
          changed_slices: ["main"],
          slices: { main: makeScreen() },
          effects: [],
        });
      },
      deng_dispatch(raw) {
        const ev = JSON.parse(raw);
        dispatched.push(ev);
        seqPhase += 1;
        if (ev.$dengui_input?.id === "search-box") {
          queryValue = ev.$dengui_input.value;
        } else if (ev.kind === "focus_search") {
          focusTarget = { id: "search-box", seq: focusTarget.seq + 1 };
        }
        return JSON.stringify({
          rev: seqPhase,
          changed: true,
          pending_effects: 0,
          active_subscriptions: 0,
          changed_slices: ["main"],
          slices: { main: makeScreen() },
          effects: [],
        });
      },
    };
    const core = createDengCore(bundle);
    const root = document.createElement("div");
    document.body.append(root);
    const view = mountSemantic(root, core, "main");
    core.start();

    const searchWrap = root.querySelector(".du-search");
    const searchInput = root.querySelector(".du-search-input");
    const clearBtn = root.querySelector(".du-search-clear");
    assert.equal(searchWrap.hidden, false);
    assert.equal(searchInput.value, "ab");
    assert.equal(document.activeElement, searchInput);

    // Move focus elsewhere and trigger a screen update with identical (id, seq): must NOT steal focus!
    const notesInput = [...root.querySelectorAll("[data-du-id]")].find((el) => el.dataset.duId === "notes");
    notesInput.focus();
    assert.equal(document.activeElement, notesInput);

    searchInput.value = "gpu";
    searchInput.dispatchEvent({ type: "input", isComposing: false });
    assert.equal(dispatched.at(-1).$dengui_input.value, "gpu");
    // Exact same <input> DOM node is retained, and focus stays on notesInput because focus.seq stayed 1.
    assert.equal(root.querySelector(".du-search-input"), searchInput);
    assert.equal(document.activeElement, notesInput);

    // Submit search via Enter -> activate $search_submit
    searchInput.dispatchEvent({ type: "keydown", key: "Enter", isComposing: false });
    assert.deepEqual(dispatched.at(-1), { kind: "submit" });

    // Bare "/" shortcut inside text input is ignored when allow_in_input: false.
    const main = root.firstElementChild;
    main.dispatchEvent({ type: "keydown", key: "/" });
    assert.deepEqual(dispatched.at(-1), { kind: "submit" });

    // Primary+K (Ctrl/Cmd) even inside text input fires sc-search and increments focus.seq -> moves focus to searchInput!
    main.dispatchEvent({ type: "keydown", key: "k", metaKey: true });
    assert.deepEqual(dispatched.at(-1), { kind: "focus_search" });
    assert.equal(document.activeElement, searchInput);

    // Clicking clear button clears value to "".
    clearBtn.dispatchEvent({ type: "click" });
    assert.equal(dispatched.at(-1).$dengui_input.value, "");
    assert.equal(clearBtn.hidden, true);

    // Outside inputs, bare "/" shortcut fires sc-slash.
    document.activeElement = document.body;
    main.dispatchEvent({ type: "keydown", key: "/" });
    assert.deepEqual(dispatched.at(-1), { kind: "quick_slash" });

    // IME composition must not fire shortcut.
    const beforeIme = dispatched.length;
    main.dispatchEvent({ type: "keydown", key: "/", isComposing: true });
    assert.equal(dispatched.length, beforeIme);

    // Destroy removes keydown listener.
    view.destroy();
    main.dispatchEvent({ type: "keydown", key: "k", metaKey: true });
    assert.equal(dispatched.length, beforeIme);
  } finally {
    restore();
  }
});

test("mountSemantic supports secure/keyboard/submit/error text fields and SearchPicker with $values patching", () => {
  const restore = installFakeDom();
  try {
    const lit = (text) => ({ kind: "literal", text });
    const dispatched = [];
    let rev = 1;
    const screen = {
      id: "signup",
      title: lit("Sign up"),
      title_mode: "large",
      sections: [
        {
          id: "account",
          header: null,
          footer: null,
          items: [
            {
              kind: "text_field",
              id: "email",
              title: lit("Email"),
              value: "bad",
              placeholder: lit("you@example.com"),
              disabled: false,
              keyboard: "email",
              submit_label: "next",
              on_submit: { event_json: { kind: "focus_pw" }, open_sheet: null, dismiss_sheet: false, confirm: null },
              error: lit("Invalid email"),
            },
            {
              kind: "text_field",
              id: "password",
              title: lit("Password"),
              value: "secret",
              placeholder: null,
              disabled: false,
              secure: true,
              submit_label: "go",
            },
            {
              kind: "search_picker",
              id: "country",
              title: lit("Country"),
              selected: "fr",
              placeholder: lit("Search countries"),
              clearable: true,
              disabled: false,
              options: [
                { value: "cn", label: lit("China"), detail: lit("+86") },
                { value: "fr", label: lit("France"), detail: lit("+33") },
                { value: "jp", label: lit("Japan"), detail: lit("+81"), icon: "globe" },
              ],
            },
          ],
        },
      ],
      sheets: [],
    };
    const bundle = {
      deng_setup() {},
      deng_snapshot() {
        return JSON.stringify({
          rev: 1,
          view_model: {},
          changed: true,
          pending_effects: 0,
          active_subscriptions: 0,
          changed_slices: ["main"],
          slices: { main: screen },
          effects: [],
        });
      },
      deng_dispatch(raw) {
        const ev = JSON.parse(raw);
        dispatched.push(ev);
        rev += 1;
        let patch = {};
        if (ev.$dengui_input?.id === "email") {
          patch = { email: ev.$dengui_input.value, "email.$error": null };
        } else if (ev.$dengui_input?.id === "country") {
          patch = { country: ev.$dengui_input.value === "" ? null : ev.$dengui_input.value };
        } else if (ev.kind === "focus_pw") {
          patch = { "email.$error": "Check domain" };
        }
        return JSON.stringify({
          rev,
          changed: true,
          pending_effects: 0,
          active_subscriptions: 0,
          changed_slices: ["main"],
          slices: { main: { $values: patch } },
          effects: [],
        });
      },
    };
    const core = createDengCore(bundle);
    const root = document.createElement("div");
    document.body.append(root);
    const view = mountSemantic(root, core, "main");
    core.start();

    const emailInput = [...root.querySelectorAll("[data-du-id]")].find((el) => el.dataset.duId === "email");
    const pwInput = [...root.querySelectorAll("[data-du-id]")].find((el) => el.dataset.duId === "password");
    const emailRow = emailInput.parentElement;
    const errEl = emailRow.querySelector(".du-field-error");
    assert.equal(emailInput.type, "email");
    assert.equal(emailInput.getAttribute("inputmode"), "email");
    assert.equal(emailInput.getAttribute("enterkeyhint"), "next");
    assert.equal(emailInput.getAttribute("aria-invalid"), "true");
    assert.equal(errEl.hidden, false);
    assert.equal(errEl.textContent, "Invalid email");
    assert.equal(pwInput.type, "password");
    assert.equal(pwInput.getAttribute("enterkeyhint"), "go");

    // Typing clears email.$error via $values in-place while retaining the same <input>.
    emailInput.value = "a@b.co";
    emailInput.dispatchEvent({ type: "input", isComposing: false });
    assert.equal(dispatched.at(-1).$dengui_input.value, "a@b.co");
    assert.equal([...root.querySelectorAll("[data-du-id]")].find((el) => el.dataset.duId === "email"), emailInput);
    assert.equal(errEl.hidden, true);
    assert.equal(emailInput.getAttribute("aria-invalid"), null);

    // Pressing Enter fires email.$submit and updates email.$error via $values.
    emailInput.dispatchEvent({ type: "keydown", key: "Enter", isComposing: false });
    assert.deepEqual(dispatched.at(-1), { kind: "focus_pw" });
    assert.equal(errEl.hidden, false);
    assert.equal(errEl.textContent, "Check domain");

    // SearchPicker shows France · +33, filters locally, selects Japan, then clears to null.
    const trigger = [...root.querySelectorAll("[data-du-id]")].find((el) => el.dataset.duId === "country");
    const pickerRoot = root.querySelector(".du-search-picker");
    const clearBtn = pickerRoot.querySelector(".du-picker-clear");
    const dialog = pickerRoot.querySelector(".du-search-picker-dialog");
    assert.equal(trigger.querySelector(".du-picker-trigger-label").textContent, "France · +33");
    assert.equal(clearBtn.hidden, false);

    trigger.dispatchEvent({ type: "click" });
    assert.equal(dialog.open, true);
    const filterInput = dialog.querySelector(".du-search-picker-input");
    filterInput.value = "+81";
    filterInput.dispatchEvent({ type: "input" });
    const opts = dialog.querySelectorAll(".du-search-picker-option");
    assert.equal(opts.length, 1);
    assert.equal(opts[0].dataset.value, "jp");

    opts[0].dispatchEvent({ type: "click" });
    assert.deepEqual(dispatched.at(-1), {
      $dengui_input: { id: "country", kind: "choice", value: "jp" },
    });
    assert.equal(trigger.querySelector(".du-picker-trigger-label").textContent, "Japan · +81");
    assert.equal(dialog.open, false);

    clearBtn.dispatchEvent({ type: "click" });
    assert.deepEqual(dispatched.at(-1), {
      $dengui_input: { id: "country", kind: "choice", value: "" },
    });
    assert.equal(trigger.querySelector(".du-picker-trigger-label").textContent, "Search countries");
    assert.equal(clearBtn.hidden, true);

    view.destroy();
  } finally {
    restore();
  }
});

test("mountSemantic renders sticky headers, reorderable sections, and sortable DataTable", () => {
  const restore = installFakeDom();
  try {
    const lit = (text) => ({ kind: "literal", text });
    const dispatched = [];
    let rev = 1;
    const screen = {
      id: "ops",
      title: lit("Ops"),
      title_mode: "large",
      sections: [
        {
          id: "tasks",
          header: lit("Queue"),
          footer: null,
          sticky_header: true,
          reorderable: true,
          items: [
            { kind: "row", id: "t1", title: lit("First"), subtitle: null, value: null, icon: null, tone: "default", accessory: { kind: "none" }, disabled: false, action: null, actions: [] },
            { kind: "row", id: "t2", title: lit("Second"), subtitle: null, value: null, icon: null, tone: "default", accessory: { kind: "none" }, disabled: false, action: null, actions: [] },
          ],
        },
        {
          id: "tbl-sec",
          header: lit("Services"),
          footer: null,
          sticky_header: true,
          items: [
            {
              kind: "table",
              id: "metrics",
              title: lit("Latency"),
              columns: [
                { id: "name", title: lit("Service"), sortable: true, width: 160 },
                { id: "ms", title: lit("p95"), align: "end", sortable: true },
              ],
              rows: [
                { id: "svc-api", cells: [lit("API"), lit("18")], action: { event_json: { kind: "open_api" }, open_sheet: null, dismiss_sheet: false, confirm: null } },
                { id: "svc-worker", cells: [lit("Worker"), lit("42")] },
              ],
              sort: { column: "ms", direction: "asc" },
              striped: true,
            },
          ],
        },
      ],
      sheets: [],
    };
    const bundle = {
      deng_setup() {},
      deng_snapshot() {
        return JSON.stringify({
          rev: 1,
          view_model: {},
          changed: true,
          pending_effects: 0,
          active_subscriptions: 0,
          changed_slices: ["main"],
          slices: { main: screen },
          effects: [],
        });
      },
      deng_dispatch(raw) {
        dispatched.push(JSON.parse(raw));
        rev += 1;
        if (dispatched.at(-1).kind === "toggle_reorder") {
          screen.sections[0].reorderable = !screen.sections[0].reorderable;
          return JSON.stringify({
            rev, changed: true, pending_effects: 0, active_subscriptions: 0,
            changed_slices: ["main"], slices: { main: screen }, effects: [],
          });
        }
        return JSON.stringify({
          rev,
          changed: false,
          pending_effects: 0,
          active_subscriptions: 0,
          changed_slices: [],
          slices: {},
          effects: [],
        });
      },
    };
    const core = createDengCore(bundle);
    const root = document.createElement("div");
    document.body.append(root);
    const view = mountSemantic(root, core, "main");
    core.start();

    const groups = root.querySelectorAll(".du-group");
    assert.equal(groups.length, 2);
    assert.equal(groups[0].classList.contains("du-sticky-header"), true);
    assert.equal(groups[1].classList.contains("du-sticky-header"), true);

    const list = groups[0].querySelector(".du-list");
    assert.equal(list.classList.contains("du-reorderable"), true);
    assert.equal(list.children.length, 2);
    assert.equal(list.children[0].dataset.duReorderId, "t1");
    assert.equal(list.children[1].dataset.duReorderId, "t2");

    // Keyboard Alt+ArrowDown on first item emits reorder ["t2", "t1"]
    const handle = list.children[0].querySelector(".du-drag-handle");
    assert.equal(handle.tabIndex, 0);
    const down = { type: "keydown", key: "ArrowDown", altKey: true, preventDefault() {} };
    handle.dispatchEvent(down);
    assert.deepEqual(dispatched.at(-1), {
      $dengui_input: { id: "tasks", kind: "reorder", value: ["t2", "t1"] },
    });
    handle.dispatchEvent({ type: "dragstart" });
    list.children[1].dispatchEvent({ type: "drop", preventDefault() {} });
    handle.dispatchEvent({ type: "dragend" });
    assert.equal(dispatched.length, 2);
    assert.deepEqual(dispatched[1], dispatched[0]);

    core.dispatch({ kind: "toggle_reorder" });
    assert.equal(list.querySelector(".du-drag-handle"), null);
    handle.dispatchEvent(down);
    assert.equal(dispatched.length, 3);
    core.dispatch({ kind: "toggle_reorder" });
    assert.equal(list.querySelectorAll(".du-drag-handle").length, 2);
    list.querySelector(".du-drag-handle").dispatchEvent(down);
    assert.equal(dispatched.length, 5);
    assert.deepEqual(dispatched.at(-1), dispatched[0]);

    // DataTable renders striped table, toggles active asc sort -> desc, and activates interactive row
    const table = root.querySelector(".du-table");
    assert.equal(table.dataset.striped, "true");
    const sortButtons = table.querySelectorAll(".du-table-sort");
    assert.equal(sortButtons.length, 2);
    sortButtons[1].dispatchEvent({ type: "click" });
    assert.deepEqual(dispatched.at(-1), {
      $dengui_input: { id: "metrics", kind: "sort", value: { column: "ms", direction: "desc" } },
    });
    const actionRow = table.querySelector(".du-table-row-action");
    actionRow.dispatchEvent({ type: "click" });
    assert.deepEqual(dispatched.at(-1), { kind: "open_api" });

    view.destroy();
  } finally {
    restore();
  }
});

test("mobile sheet placement follows the active sheet without leaking to other dialogs", () => {
  const restore = installFakeDom();
  try {
    const root = document.createElement("div");
    let present;
    const host = mountSemantic(root, {
      subscribeSlice(_key, callback) { present = callback; return () => {}; },
      dispatch() { assert.fail("opening a sheet should not dispatch"); },
    }, "main", { sheetPlacement: id => id === "photo" ? "fullscreen" : id === "options" ? "bottom" : undefined });
    const label = { kind: "literal", text: "Details" };
    const ids = ["photo", "options", "default"];
    present({
      id: "page", title: label, title_mode: "inline",
      sections: [{ id: "body", header: null, footer: null, items: ids.map(id => ({
        kind: "button", button: { id: "open-" + id, label, role: "plain", disabled: false, icon: null,
          action: { open_sheet: id, dismiss_sheet: false, event_json: null, confirm: null } }
      })) }],
      sheets: ids.map(id => ({ id, title: label, sections: [] })),
    });
    const sheet = root.querySelector(".du-sheet");
    for (const [id, expected] of [["photo", "fullscreen"], ["options", "bottom"], ["default", undefined]]) {
      assert.equal(host.command({ cmd: "activate", id: "open-" + id, rev: host.inspect().rev }).ok, true);
      assert.equal(sheet.dataset.placement, expected);
      assert.equal(sheet.open, true);
      host.command({ cmd: "dismiss", rev: host.inspect().rev });
    }
    host.destroy();
  } finally { restore(); }
});

test("mountSemantic applies $values + $lists patches while preserving untouched row DOM nodes", () => {
  const restore = installFakeDom();
  try {
    const makeRow = (id, title) => ({
      kind: "row",
      id,
      title: { kind: "literal", text: title },
      subtitle: null,
      value: null,
      icon: null,
      tone: "default",
      accessory: { kind: "none" },
      disabled: false,
      action: null,
      actions: [],
    });
    const baseScreen = {
      id: "list-demo",
      title: { kind: "literal", text: "List" },
      title_mode: "large",
      sections: [
        { id: "tasks", header: null, footer: null, items: [makeRow("t-1", "One"), makeRow("t-2", "Two"), makeRow("t-3", "Three")] },
        { id: "other", header: null, footer: null, items: [makeRow("u-1", "Keep me")] },
      ],
      sheets: [],
    };
    let present;
    const root = document.createElement("div");
    const host = mountSemantic(root, {
      subscribeSlice(_key, callback) { present = callback; return () => {}; },
      dispatch() {},
    }, "main");
    present(baseScreen);

    const groupsBefore = root.querySelectorAll(".du-group");
    const taskRowsBefore = groupsBefore[0].querySelectorAll(".du-row");
    const untouchedBefore = groupsBefore[1].querySelectorAll(".du-row")[0];
    const movedBefore = taskRowsBefore[2];
    assert.ok(untouchedBefore);
    assert.ok(movedBefore);

    const patch = {
      $values: {
        $lists: [
          {
            section: "tasks",
            ops: [
              { op: "remove", id: "t-2" },
              { op: "move", id: "t-3", index: 0 },
              { op: "insert", index: 1, item: makeRow("t-4", "Four") },
            ],
          },
        ],
        "t-1": "One *",
      },
    };
    const merged = applyValuesPatchToScreen(baseScreen, patch.$values);
    present(patch, { slices: { main: merged } });

    const groupsAfter = root.querySelectorAll(".du-group");
    const taskRowsAfter = groupsAfter[0].querySelectorAll(".du-row");
    assert.deepEqual(taskRowsAfter.map((el) => el.querySelector("strong").textContent), ["Three", "Four", "One *"]);
    assert.strictEqual(taskRowsAfter[0], movedBefore);
    assert.strictEqual(groupsAfter[1].querySelectorAll(".du-row")[0], untouchedBefore);

    host.destroy();
  } finally {
    restore();
  }
});

test("createFrameCoalescer and createDengCore dispatchCoalesced batch and preserve causal order", () => {
  const scheduled = [];
  let cancels = 0;
  const flushed = [];
  const coalescer = createFrameCoalescer(
    (batch) => flushed.push(batch),
    (cb) => {
      scheduled.push(cb);
      return () => { cancels += 1; };
    },
  );
  coalescer.enqueue({ v: 1 }, "slider");
  coalescer.enqueue({ v: 2 }, "other");
  coalescer.enqueue({ v: 3 }, "slider");
  assert.equal(scheduled.length, 1);
  assert.equal(coalescer.pendingCount, 2);
  scheduled[0]();
  assert.deepEqual(flushed, [[{ v: 2 }, { v: 3 }]]);
  assert.equal(cancels, 1);

  const calls = [];
  const coreScheduled = [];
  const core = createDengCore(
    {
      deng_snapshot: () => JSON.stringify({
        rev: 1, changed: true, pending_effects: 0, active_subscriptions: 0,
        changed_slices: [], slices: {}, effects: [], view_model: { n: 0 },
      }),
      deng_dispatch: (raw) => {
        calls.push(JSON.parse(raw));
        return JSON.stringify({
          rev: calls.length + 1, changed: false, pending_effects: 0, active_subscriptions: 0,
          changed_slices: [], slices: {}, effects: [],
        });
      },
    },
    {
      scheduleFrame: (cb) => {
        coreScheduled.push(cb);
        return () => {};
      },
    },
  );
  core.start();

  // Multiple keyed updates coalesce into 1 batch call on frame flush.
  core.dispatchCoalesced({ type: "slide", v: 10 }, "vol");
  core.dispatchCoalesced({ type: "pan", x: 1 }, "cam");
  core.dispatchCoalesced({ type: "slide", v: 20 }, "vol");
  assert.equal(calls.length, 0);
  assert.equal(coreScheduled.length, 1);
  coreScheduled.pop()();
  assert.deepEqual(calls, [[{ type: "pan", x: 1 }, { type: "slide", v: 20 }]]);

  // Discrete dispatch auto-flushes pending coalesced events first (causal ordering).
  core.dispatchCoalesced({ type: "slide", v: 30 }, "vol");
  core.dispatch({ type: "submit" });
  assert.deepEqual(calls.slice(1), [{ type: "slide", v: 30 }, { type: "submit" }]);

  // $dengui_row flushes pending coalesced events and dispatches individually (never inside batch).
  core.dispatchCoalesced({ type: "slide", v: 40 }, "vol");
  core.dispatchCoalesced({ $dengui_row: { key: "rows", index: 0, generation: 1 } }, "row");
  assert.deepEqual(calls.slice(3), [
    { type: "slide", v: 40 },
    { $dengui_row: { key: "rows", index: 0, generation: 1 } },
  ]);
});

test("renderComposition applies Phase C-1 micro-interactions and declarative animation modifiers", () => {
  const restore = installFakeDom();
  try {
    const host = document.createElement("div");
    const fired = [];
    const tree = {
      kind: "column",
      slot: -1,
      gap: 8,
      run_gap: 0,
      align: "stretch",
      axis: "",
      below: 0,
      weight: 0,
      children: [],
      modifiers: [
        {
          kind: "context_menu",
          actions: [
            {
              id: "ctx_pin",
              label: { kind: "literal", text: "Pin" },
              role: "secondary",
              disabled: false,
              action: { event_json: { event: "Pin" }, open_sheet: null, dismiss_sheet: false, confirm: null },
            },
          ],
        },
        {
          kind: "swipe_actions",
          leading_actions: [
            {
              id: "sw_star",
              label: { kind: "literal", text: "Star" },
              role: "primary",
              disabled: false,
              action: { event_json: { event: "Star" }, open_sheet: null, dismiss_sheet: false, confirm: null },
            },
          ],
          trailing_actions: [
            {
              id: "sw_del",
              label: { kind: "literal", text: "Delete" },
              role: "destructive",
              disabled: false,
              action: { event_json: { event: "Delete" }, open_sheet: null, dismiss_sheet: false, confirm: null },
            },
          ],
        },
        { kind: "animate", ms: 220, curve: "ease_out" },
        { kind: "transition", fade: true, x: 0, y: 12, factor: 0.96, ms: 0, curve: "spring", stiffness: 300, damping: 24 },
        { kind: "matched_id", id: "hero_card", group: "feed" },
      ],
    };
    renderComposition(
      host,
      tree,
      [],
      [],
      {
        node: (tag, cls, txt) => {
          const el = document.createElement(tag);
          if (cls) el.className = cls;
          if (txt != null) el.textContent = txt;
          return el;
        },
        text: (lbl) => lbl?.text ?? "",
        reconcile,
        getDarkMedia: () => "(prefers-color-scheme: dark)",
        activateContainer: (_el, act) => fired.push(act),
      },
      null,
      0,
    );
    const rootNode = host.firstElementChild;
    assert.equal(rootNode.dataset.duContextMenu, "ctx_pin");
    assert.equal(rootNode.dataset.duSwipeLeading, "sw_star");
    assert.equal(rootNode.dataset.duSwipeTrailing, "sw_del");
    assert.equal(rootNode.dataset.duMatchedId, "hero_card");
    assert.equal(rootNode.dataset.duMatchedGroup, "feed");
    assert.equal(rootNode.style.viewTransitionName, "feed-hero_card");
    assert.equal(rootNode.style.transition.includes("220ms"), true);

    rootNode.dispatchEvent({
      type: "contextmenu",
      clientX: 40,
      clientY: 60,
      preventDefault() {},
      stopPropagation() {},
    });
    const menu = document.body.children.find((c) => c.className === "du-context-menu");
    assert.ok(menu);
    assert.equal(menu.children.length, 1);
    menu.children[0].dispatchEvent({ type: "click", stopPropagation() {} });
    assert.equal(fired.length, 1);
    assert.deepEqual(fired[0].event_json, { event: "Pin" });
  } finally {
    restore();
  }
});

test("renderComposition wires Phase C-2 draggable and drop_target modifiers", () => {
  const restore = installFakeDom();
  try {
    const host = document.createElement("div");
    const fired = [];
    const tree = {
      kind: "row",
      slot: -1,
      gap: 8,
      run_gap: 0,
      align: "stretch",
      axis: "",
      below: 0,
      weight: 0,
      children: [
        {
          kind: "column",
          slot: -1,
          gap: 0,
          run_gap: 0,
          align: "stretch",
          axis: "",
          below: 0,
          weight: 0,
          children: [],
          modifiers: [
            { kind: "draggable", id: "card_1", drag_type: "task", payload: "t-101" },
          ],
        },
        {
          kind: "column",
          slot: -1,
          gap: 0,
          run_gap: 0,
          align: "stretch",
          axis: "",
          below: 0,
          weight: 0,
          children: [],
          modifiers: [
            { kind: "drop_target", id: "col_done", accepts: ["task"] },
          ],
        },
      ],
    };
    renderComposition(
      host,
      tree,
      [],
      [],
      {
        node: (tag, cls, txt) => {
          const el = document.createElement(tag);
          if (cls) el.className = cls;
          if (txt != null) el.textContent = txt;
          return el;
        },
        text: (lbl) => lbl?.text ?? "",
        reconcile,
        getDarkMedia: () => "(prefers-color-scheme: dark)",
        activateContainer: (_el, act) => fired.push(act),
      },
      null,
      0,
    );
    const [dragEl, dropEl] = host.firstElementChild.children;
    assert.equal(dragEl.draggable, true);
    assert.equal(dragEl.dataset.duDraggable, "card_1");
    assert.equal(dragEl.dataset.duDragType, "task");
    assert.equal(dropEl.dataset.duDropTarget, "col_done");
    assert.equal(dropEl.dataset.duAccepts, "task");

    const store = new Map();
    const dt = {
      setData(k, v) { store.set(k, v); },
      getData(k) { return store.get(k) ?? ""; },
      effectAllowed: "",
      dropEffect: "",
    };
    dragEl.dispatchEvent({ type: "dragstart", dataTransfer: dt, stopPropagation() {} });
    assert.equal(store.has("application/x-dengui-drag"), true);

    dropEl.dispatchEvent({ type: "dragover", dataTransfer: dt, preventDefault() {} });
    assert.equal(dropEl.classList.contains("du-drop-over"), true);

    dropEl.dispatchEvent({ type: "drop", dataTransfer: dt, preventDefault() {}, stopPropagation() {} });
    assert.equal(dropEl.classList.contains("du-drop-over"), false);
    assert.equal(fired.length, 1);
    assert.deepEqual(fired[0].event_json, {
      $dengui_input: {
        id: "col_done",
        kind: "drop",
        value: { source_id: "card_1", drag_type: "task", payload: "t-101" },
      },
    });

    // Unaccepted drag_type is ignored
    const badDt = {
      getData(k) {
        return k === "application/x-dengui-drag"
          ? JSON.stringify({ source_id: "img_1", drag_type: "image", payload: "p.png" })
          : "";
      },
    };
    dropEl.dispatchEvent({ type: "drop", dataTransfer: badDt, preventDefault() {}, stopPropagation() {} });
    assert.equal(fired.length, 1);
  } finally {
    restore();
  }
});

test("mountSemantic renders Phase C-2 nav_stack, popover, and presentation.placement", () => {
  const restore = installFakeDom();
  try {
    const lit = (text) => ({ kind: "literal", text });
    const dispatched = [];
    let present;
    const root = document.createElement("div");
    document.body.append(root);
    const host = mountSemantic(root, {
      subscribeSlice(_key, callback) { present = callback; return () => {}; },
      dispatch(ev) { dispatched.push(ev); },
    }, "main");
    const frame = {
      id: "board",
      title: lit("Board"),
      title_mode: "large",
      sections: [],
      sheets: [{ id: "editor", title: lit("Editor"), sections: [] }],
      presentation: { id: "editor", on_dismiss: { event: "CloseEditor" }, placement: "fullscreen" },
      nav_stack: {
        entries: [
          { id: "root", title: lit("Projects"), sections: [] },
          { id: "detail", title: lit("Sprint 4"), sections: [] },
        ],
        on_pop: { event_json: { event: "Pop" }, open_sheet: null, dismiss_sheet: false, confirm: null },
      },
      popover: {
        id: "filter_pop",
        anchor_id: "filter_btn",
        edge: "bottom",
        sections: [],
        on_dismiss: { event_json: { event: "DismissFilter" }, open_sheet: null, dismiss_sheet: false, confirm: null },
      },
    };
    present(frame);

    const sheetEl = root.querySelector(".du-sheet");
    assert.equal(sheetEl.open, true);
    assert.equal(sheetEl.dataset.placement, "fullscreen");
    // The full-screen sheet owns interaction. Underlying overlays cannot dispatch.
    const sheetRev = host.inspect().rev;
    assert.equal(host.command({ cmd: "pop", rev: sheetRev }).ok, false);
    assert.equal(host.command({ cmd: "dismiss_popover", rev: sheetRev }).ok, false);
    assert.deepEqual(dispatched, []);
    assert.equal(host.command({ cmd: "dismiss", rev: sheetRev }).ok, true);
    assert.deepEqual(dispatched, [{ event: "CloseEditor" }]);
    const { presentation: _presentation, ...withoutSheet } = frame;
    present(withoutSheet);
    assert.equal(sheetEl.open, false);

    const popEl = root.querySelector(".du-popover");
    const popBackdrop = root.querySelector(".du-popover-backdrop");
    assert.equal(popEl.hidden, false);
    assert.equal(popEl.dataset.duPopover, "filter_pop");
    assert.equal(popEl.dataset.edge, "bottom");
    // The popover now owns interaction, and the stack remains blocked.
    assert.equal(host.command({ cmd: "pop", rev: host.inspect().rev }).ok, false);
    assert.deepEqual(dispatched, [{ event: "CloseEditor" }]);
    popBackdrop.dispatchEvent({ type: "click" });
    assert.deepEqual(dispatched, [{ event: "CloseEditor" }, { event: "DismissFilter" }]);
    const { popover: _popover, ...withoutPopover } = withoutSheet;
    present(withoutPopover);
    assert.equal(popEl.hidden, true);
    assert.equal(popBackdrop.hidden, true);
    const navEl = root.querySelector(".du-nav-stack");
    assert.equal(navEl.hidden, false);
    assert.equal(navEl.dataset.duNavEntry, "detail");
    assert.equal(navEl.querySelector(".du-nav-stack-title").textContent, "Sprint 4");
    navEl.querySelector(".du-nav-back").dispatchEvent({ type: "click" });
    assert.deepEqual(dispatched, [{ event: "CloseEditor" }, { event: "DismissFilter" }, { event: "Pop" }]);

    host.destroy();
  } finally {
    restore();
  }
});

test("Phase D: host_bind evaluator and effect modifier hook", async () => {
  const { evaluateHostExpr, evaluateHostBindings } = await import("./deng-composition.js");

  assert.equal(evaluateHostExpr({ kind: "clamp", scale: -0.5, offset: 100, min: 0, max: 100 }, 50), 75);
  assert.equal(evaluateHostExpr({ kind: "clamp", scale: -0.5, offset: 100, min: 0, max: 100 }, 400), 0);
  assert.ok(Math.abs(evaluateHostExpr({ kind: "interpolate", stops: [[0, 1], [1, 1.08]] }, 0.5) - 1.04) < 1e-6);
  assert.equal(evaluateHostExpr({ kind: "spring", scale: 12, offset: 2, stiffness: 220, damping: 24 }, 0.5), 8);

  const bindings = [
    {
      source: { kind: "scroll", id: "feed", channel: "offset_y" },
      expr: { kind: "clamp", scale: -0.5, offset: 100, min: 0, max: 100 },
      target: "offset_y",
    },
    {
      source: { kind: "scroll", id: "feed", channel: "progress" },
      expr: { kind: "interpolate", stops: [[0, 0], [1, 16]] },
      target: "uniform:u_blur",
    },
  ];
  const res = evaluateHostBindings(bindings, { "scroll:feed:offset_y": 80, "scroll:feed:progress": 0.25 });
  assert.equal(res.offsetY, 60);
  assert.equal(res.uniforms.u_blur, 4);

  const restore = installFakeDom();
  try {
    const effectsSeen = [];
    const root = document.createElement("div");
    document.body.append(root);
    let present;
    const host = mountSemantic(root, {
      subscribeSlice(_key, callback) { present = callback; return () => {}; },
      dispatch(ev) { assert.fail("Purely visual host bindings must not dispatch: " + JSON.stringify(ev)); },
    }, "phase-d", {
      onError(error) { throw error; },
      renderShaderEffect(info, el) {
        effectsSeen.push(info.id);
        el.dataset.duCustomEffect = "applied";
      },
    });
    const screen = sampleScreen();
    screen.sections = [
      {
        ...screen.sections[1],
        id: "hero",
        header: { kind: "literal", text: "Hero" },
        composition: {
          ...screen.sections[1].composition,
          modifiers: [
            {
              kind: "host_bind",
              bindings: [
                {
                  source: { kind: "interaction", id: "card", channel: "hovered" },
                  expr: { kind: "interpolate", stops: [[0, 1], [1, 1.1]] },
                  target: "scale",
                },
              ],
            },
            {
              kind: "effect",
              id: "glass_blur",
              uniforms: [{ name: "u_blur", kind: "float", value: 6 }],
              bindings: [],
            },
          ],
        },
      },
    ];
    present(screen);
    assert.deepEqual(effectsSeen, ["glass_blur"]);
    const fxEl = root.querySelectorAll(".du-node").find(el => el.dataset.duEffect === "glass_blur");
    assert.ok(fxEl);
    assert.equal(fxEl.dataset.duCustomEffect, "applied");
    assert.equal(fxEl.dataset.duHostBind, "scale");
    fxEl.dispatchEvent({ type: "pointerenter" });
    assert.equal(fxEl.style.transform, "scale(1.1)");
    fxEl.dispatchEvent({ type: "pointerleave" });
    assert.equal(fxEl.style.transform, "");
    host.destroy();
  } finally {
    restore();
  }
});

test("Popover auto-flips opposite edge and clamps inside viewport", () => {
  const restore = installFakeDom();
  try {
    globalThis.window = { innerWidth: 400, innerHeight: 800 };
    const lit = (text) => ({ kind: "literal", text });
    let present;
    const root = document.createElement("div");
    document.body.append(root);
    const host = mountSemantic(root, {
      subscribeSlice(_key, cb) { present = cb; return () => {}; },
      dispatch() {},
    }, "main");
    present({
      id: "p_flip",
      title: lit("Flip"),
      title_mode: "large",
      sections: [
        {
          id: "s1",
          header: null,
          footer: null,
          items: [
            {
              kind: "button",
              button: {
                id: "anchor_btn",
                label: lit("Open"),
                icon: null,
                role: "secondary",
                disabled: false,
                action: { event_json: { event: "Open" }, open_sheet: null, dismiss_sheet: false, confirm: null },
              },
            },
          ],
        },
      ],
      sheets: [],
    });
    const btn = root.querySelector('[data-du-id="anchor_btn"]');
    btn.getBoundingClientRect = () => ({ left: 300, right: 380, top: 720, bottom: 764, width: 80, height: 44 });
    present({
      id: "p_flip",
      title: lit("Flip"),
      title_mode: "large",
      sections: [
        {
          id: "s1",
          header: null,
          footer: null,
          items: [
            {
              kind: "button",
              button: {
                id: "anchor_btn",
                label: lit("Open"),
                icon: null,
                role: "secondary",
                disabled: false,
                action: { event_json: { event: "Open" }, open_sheet: null, dismiss_sheet: false, confirm: null },
              },
            },
          ],
        },
      ],
      sheets: [],
      popover: {
        id: "pop1",
        anchor_id: "anchor_btn",
        edge: "bottom",
        sections: [],
        on_dismiss: { event_json: { event: "Close" }, open_sheet: null, dismiss_sheet: false, confirm: null },
      },
    });
    const popEl = root.querySelector(".du-popover");
    assert.equal(popEl.dataset.edge, "bottom");
    assert.equal(popEl.dataset.resolvedEdge, "top");
    assert.ok(parseInt(popEl.style.left, 10) <= 400 - 240 - 12);
    assert.ok(parseInt(popEl.style.top, 10) < 720);
    host.destroy();
  } finally {
    restore();
  }
});

test("context menu position clamps within viewport bounds", async () => {
  const { clampContextMenuPosition } = await import("./deng-composition.js");
  const rightEdge = clampContextMenuPosition(380, 760, 160, 120, 400, 800, 8);
  assert.equal(rightEdge.x, 400 - 160 - 8);
  assert.equal(rightEdge.y, 800 - 120 - 8);
  const topLeft = clampContextMenuPosition(-20, -10, 160, 120, 400, 800, 8);
  assert.equal(topLeft.x, 8);
  assert.equal(topLeft.y, 8);
});

test("host.simulateHostVar drives host_bind transforms, shader updateVars, and CSS blur fallback", () => {
  const restore = installFakeDom();
  try {
    const shaderUpdates = [];
    const root = document.createElement("div");
    document.body.append(root);
    let present;
    const host = mountSemantic(root, {
      subscribeSlice(_key, callback) { present = callback; return () => {}; },
      dispatch() {},
    }, "sim-vars", {
      renderShaderEffect() {
        return {
          updateVars(vars, res) { shaderUpdates.push({ vars, res }); },
          destroy() {},
        };
      },
    });
    const screen = sampleScreen();
    screen.sections = [
      {
        ...screen.sections[1],
        id: "hero",
        header: { kind: "literal", text: "Hero" },
        composition: {
          ...screen.sections[1].composition,
          modifiers: [
            {
              kind: "host_bind",
              bindings: [
                {
                  source: { kind: "scroll", id: "demo", channel: "offset_y" },
                  expr: { kind: "clamp", scale: -0.15, offset: 0, min: -24, max: 0 },
                  target: "offset_y",
                },
                {
                  source: { kind: "interaction", id: "hero", channel: "hovered" },
                  expr: { kind: "interpolate", stops: [[0, 1.0], [1, 1.05]] },
                  target: "scale",
                },
              ],
            },
            {
              kind: "effect",
              id: "liquid_aurora",
              uniforms: [{ name: "u_blur", kind: "float", value: 2 }],
              bindings: [
                {
                  source: { kind: "scroll", id: "demo", channel: "progress" },
                  expr: { kind: "interpolate", stops: [[0, 2], [1, 18]] },
                  target: "uniform:u_blur",
                },
              ],
            },
          ],
        },
      },
    ];
    present(screen);
    const fxEl = root.querySelectorAll(".du-node").find((el) => el.dataset.duEffect === "liquid_aurora");
    assert.ok(fxEl);

    host.simulateHostVar({
      "scroll:demo:progress": 0.5,
      "scroll:demo:offset_y": 100,
      "interaction:hero:hovered": 1,
    });
    assert.equal(fxEl.style.transform, "translate(0px, -15px) scale(1.05)");
    assert.equal(fxEl.style.getPropertyValue("--du-uniform-u_blur"), "10");
    assert.equal(shaderUpdates.at(-1).res.uniforms.u_blur, 10);

    host.simulateHostVar(null);
    assert.equal(fxEl.style.transform, "");
    assert.equal(fxEl.style.getPropertyValue("--du-uniform-u_blur"), "2");
    host.destroy();
  } finally {
    restore();
  }
});

test("scroll snap, safe_area_inset, hover_style, and accessibility render DOM attributes and styles", () => {
  const restore = installFakeDom();
  try {
    const root = document.createElement("div");
    document.body.append(root);
    let present;
    const host = mountSemantic(root, {
      subscribeSlice(_key, callback) { present = callback; return () => {}; },
      dispatch() {},
    }, "p1a-test");
    const screen = sampleScreen();
    screen.sections = [
      {
        id: "snap_sec",
        header: { kind: "literal", text: "Snap" },
        items: [
          {
            kind: "row",
            id: "snap_row",
            title: { kind: "literal", text: "Card" },
            subtitle: null,
            value: null,
            action: null,
            actions: [],
          },
        ],
        composition: {
          kind: "scroll",
          slot: -1,
          gap: 0,
          run_gap: 0,
          align: "stretch",
          axis: "horizontal",
          snap: "page",
          below: 0,
          weight: 0,
          children: [
            {
              kind: "row",
              slot: -1,
              gap: 8,
              run_gap: 0,
              align: "center",
              axis: "",
              below: 0,
              weight: 0,
              children: [
                {
                  kind: "column",
                  slot: -1,
                  gap: 0,
                  run_gap: 0,
                  align: "stretch",
                  axis: "",
                  below: 0,
                  weight: 0,
                  children: [
                    {
                      kind: "item",
                      slot: 0,
                      gap: 0,
                      run_gap: 0,
                      align: "stretch",
                      axis: "",
                      below: 0,
                      weight: 0,
                      children: [],
                    },
                  ],
                  modifiers: [
                    { kind: "safe_area_inset", safe_top: true, safe_bottom: true },
                    { kind: "hover_style", paint: { light: 0xf0f0f0, dark: 0x202020, opacity: 100 }, factor: 1.04, alpha: 0.9 },
                    { kind: "accessibility", label: { kind: "literal", text: "Featured card" }, hint: { kind: "literal", text: "Tap to open" }, role: "button" },
                  ],
                },
              ],
            },
          ],
        },
      },
    ];
    present(screen);

    const scrollEl = root.querySelectorAll(".du-node").find((el) => el.dataset.snap === "page");
    assert.ok(scrollEl);
    assert.equal(scrollEl.style.scrollSnapType, "x mandatory");

    const cardEl = root.querySelectorAll(".du-node").find((el) => el.dataset.duA11yRole === "button");
    assert.ok(cardEl);
    assert.equal(cardEl.style.scrollSnapAlign, "start");
    assert.equal(cardEl.style.scrollSnapStop, "always");
    assert.equal(cardEl.dataset.duSafeArea, "top,bottom");
    assert.equal(cardEl.style.paddingTop, "env(safe-area-inset-top, 0px)");
    assert.equal(cardEl.style.paddingBottom, "env(safe-area-inset-bottom, 0px)");
    assert.equal(cardEl.dataset.duHoverStyle, "1");
    assert.equal(cardEl.getAttribute("aria-label"), "Featured card");
    assert.equal(cardEl.getAttribute("aria-description"), "Tap to open");
    assert.equal(cardEl.getAttribute("role"), "button");

    cardEl.dispatchEvent({ type: "pointerenter" });
    assert.equal(cardEl.style.transform, "scale(1.04)");
    assert.equal(cardEl.style.opacity, "0.9");
    cardEl.dispatchEvent({ type: "pointerleave" });
    assert.equal(cardEl.style.transform, "");
    assert.equal(cardEl.style.opacity, "");

    host.destroy();
  } finally {
    restore();
  }
});

test("interactive TableCell slot with on_tap dispatches action on click", () => {
  const restore = installFakeDom();
  try {
    const dispatched = [];
    const root = document.createElement("div");
    document.body.append(root);
    let present;
    const host = mountSemantic(root, {
      subscribeSlice(_key, callback) { present = callback; return () => {}; },
      dispatch(ev) { dispatched.push(ev); },
    }, "p1b-test");
    const screen = sampleScreen();
    screen.sections = [
      {
        id: "jobs_sec",
        header: { kind: "literal", text: "Jobs" },
        items: [
          {
            kind: "table",
            id: "jobs_tbl",
            title: { kind: "literal", text: "Jobs" },
            columns: [
              { id: "name", title: { kind: "literal", text: "Job" }, align: "start", sortable: false },
              { id: "act", title: { kind: "literal", text: "Action" }, align: "end", sortable: false },
            ],
            rows: [
              {
                id: "r1",
                cells: [{ kind: "literal", text: "Sync" }, { kind: "literal", text: "Retry" }],
                action: null,
                cell_contents: {
                  "1": {
                    kind: "text",
                    slot: -1,
                    gap: 0,
                    run_gap: 0,
                    align: "start",
                    axis: "",
                    below: 0,
                    weight: 0,
                    caption: { kind: "literal", text: "Retry" },
                    typography: { size: 12, weight: 600, line_height: 1.2, tracking: 0, heading: 0 },
                    children: [],
                    modifiers: [
                      {
                        kind: "on_tap",
                        id: "cell_retry",
                        action: { event_json: { type: "retry_row", row: "r1" }, dismiss_sheet: false },
                      },
                    ],
                  },
                },
              },
            ],
            sort: null,
            striped: false,
          },
        ],
      },
    ];
    present(screen);

    const chipEl = root.querySelectorAll(".du-node").find((el) => el.dataset.duId === "cell_retry");
    assert.ok(chipEl);
    chipEl.dispatchEvent({ type: "click", stopPropagation() {} });
    assert.equal(dispatched.length, 1);
    assert.deepEqual(dispatched[0], { type: "retry_row", row: "r1" });

    host.destroy();
  } finally {
    restore();
  }
});

test("P4: attachDengCoreWorker + createWorkerDengCore offloads Core and coalesces commits", async () => {
  const mainListeners = new Set();
  const workerListeners = new Set();
  let terminated = false;

  const mainSide = {
    postMessage(data) {
      queueMicrotask(() => {
        for (const fn of workerListeners) fn({ data });
      });
    },
    addEventListener(type, fn) {
      if (type === "message") mainListeners.add(fn);
    },
    removeEventListener(type, fn) {
      if (type === "message") mainListeners.delete(fn);
    },
    terminate() {
      terminated = true;
    },
  };

  const workerSide = {
    postMessage(data) {
      queueMicrotask(() => {
        for (const fn of mainListeners) fn({ data });
      });
    },
    addEventListener(type, fn) {
      if (type === "message") workerListeners.add(fn);
    },
    removeEventListener(type, fn) {
      if (type === "message") workerListeners.delete(fn);
    },
  };

  let rev = 0;
  let count = 0;
  const workerReceived = [];
  const bundle = {
    deng_setup() {},
    deng_snapshot() {
      rev += 1;
      return JSON.stringify({
        rev,
        changed: true,
        view_model: { count },
        slices: { counter: { count } },
        changed_slices: ["counter"],
        effects: [],
        sub_ops: [],
      });
    },
    deng_dispatch(json) {
      const parsed = JSON.parse(json);
      workerReceived.push(parsed);
      const events = Array.isArray(parsed) ? parsed : [parsed];
      for (const ev of events) {
        if (ev.type === "set") count = ev.value;
        if (ev.type === "inc") count += 1;
      }
      rev += 1;
      return JSON.stringify({
        rev,
        changed: true,
        view_model: { count },
        slices: { counter: { count } },
        changed_slices: ["counter"],
        effects: [],
        sub_ops: [],
      });
    },
    deng_set_env() {
      return bundle.deng_snapshot();
    },
    deng_resolve() {
      return bundle.deng_snapshot();
    },
  };

  const frames = [];
  const scheduleFrame = (cb) => {
    let cancelled = false;
    frames.push(() => {
      if (!cancelled) cb();
    });
    return () => {
      cancelled = true;
    };
  };
  const flushFrames = () => {
    while (frames.length > 0) {
      const fn = frames.shift();
      fn();
    }
  };

  const workerHandle = attachDengCoreWorker(bundle, workerSide, { binary: false });
  const core = createWorkerDengCore(mainSide, { scheduleFrame });

  const observedVm = [];
  const observedSlices = [];
  core.subscribe((vm, meta) => observedVm.push({ count: vm.count, rev: meta.rev }));
  core.subscribeSlice("counter", (val, meta) => observedSlices.push({ count: val.count, rev: meta.rev }));

  core.start();
  // Let microtask round-trip complete, then flush 1 animation frame.
  await new Promise((r) => setTimeout(r, 0));
  flushFrames();
  await core.awaitIdle();
  assert.equal(core.getRev(), 1);
  assert.deepEqual(core.getViewModel(), { count: 0 });
  assert.equal(observedVm.length, 1);

  // Coalesced high-frequency events (same key -> last-wins) + burst of direct dispatches.
  core.dispatchCoalesced({ type: "set", value: 10 }, "slider");
  core.dispatchCoalesced({ type: "set", value: 42 }, "slider");
  // Direct dispatch flushes coalesced queue first, then sends two inc events.
  core.dispatch({ type: "inc" });
  core.dispatch({ type: "inc" });

  await new Promise((r) => setTimeout(r, 0));
  // Before flushing the animation frame, main-thread listeners have not been spammed.
  assert.equal(observedVm.length, 1);
  flushFrames();
  await core.awaitIdle();

  // Worker saw last-wins {type:"set", value:42} then two {type:"inc"} -> count = 44, rev = 4.
  assert.deepEqual(workerReceived, [
    { type: "set", value: 42 },
    { type: "inc" },
    { type: "inc" },
  ]);
  assert.equal(core.getRev(), 4);
  assert.deepEqual(core.getViewModel(), { count: 44 });
  // All 3 worker replies were coalesced into 1 UI commit notification!
  assert.equal(observedVm.length, 2);
  assert.deepEqual(observedVm[1], { count: 44, rev: 4 });
  assert.equal(observedSlices.length, 2);
  assert.deepEqual(observedSlices[1], { count: 44, rev: 4 });

  core.destroy();
  workerHandle.detach();
  assert.equal(terminated, true);
  assert.equal(mainListeners.size, 0);
  assert.equal(workerListeners.size, 0);
});

test("capabilities_v1.json envelopes match capabilityOk/capabilityError helpers", () => {
  const specUrl = new URL("../../testing/conformance/capabilities_v1.json", import.meta.url);
  const spec = JSON.parse(fs.readFileSync(specUrl, "utf8"));
  assert.equal(spec.version, 1);
  assert.ok(Array.isArray(spec.error_codes) && spec.error_codes.includes("unsupported"));

  const validCodes = new Set(spec.error_codes);
  for (const tc of spec.cases) {
    if (tc.response.ok) {
      assert.deepEqual(capabilityOk(tc.response.value), tc.response, tc.name);
    } else {
      const { code, message, retryable } = tc.response.error;
      assert.ok(validCodes.has(code), `${tc.name}: unknown code ${code}`);
      assert.deepEqual(capabilityError(code, message, retryable), tc.response, tc.name);
    }
  }
});

test("generated WaveSlot ViewModel merges $values patches and emits typed triggers", async () => {
  const mod = await import("../../demos/hybrid_wave/web/wave_slot.generated.js");
  const full = mod.applyWaveSlotSlice(mod.EMPTY_WAVE_SLOT, {
    freq: 3.0,
    amp: 75,
    phase: 0.5,
    kind: "sine",
    playing: true,
    samples: [0, 0.5, 1, 0.5, 0],
  });
  assert.equal(full.freq, 3.0);
  assert.deepEqual(full.samples, [0, 0.5, 1, 0.5, 0]);

  const patched = mod.applyWaveSlotSlice(full, {
    $values: { freq: 4.5, kind: "square", samples: [999] },
  });
  assert.equal(patched.freq, 4.5);
  assert.equal(patched.kind, "square");
  // Non-patchable array field is ignored in $values patch and preserved from current state.
  assert.deepEqual(patched.samples, [0, 0.5, 1, 0.5, 0]);

  const dispatched = [];
  const triggers = mod.createWaveSlotTriggers({ dispatch: (ev) => dispatched.push(ev) });
  triggers.emitSetPhase(1.25);
  triggers.emitResetPhase();
  assert.deepEqual(dispatched, [
    { event: ["SetPhase", 1.25] },
    { event: "ResetPhase" },
  ]);
});
