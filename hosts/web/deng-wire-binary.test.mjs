import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import { decodeBinaryStep, decodeBinaryRowPage } from "./deng-wire-binary.js";

const v2 = JSON.parse(
  fs.readFileSync(
    new URL("../../testing/conformance/wire_binary_v2.json", import.meta.url),
    "utf8",
  ),
);

function b64(s) {
  return new Uint8Array(Buffer.from(s, "base64"));
}

function makeDgw2RowPage(rev, generation, offset, total, nextOffset, items) {
  const enc = new TextEncoder();
  const out = [0x44, 0x47, 0x57, 0x32, 2, 2, nextOffset >= 0 ? 3 : 2, 0];
  const i32 = (val) => {
    const tmp = new ArrayBuffer(4);
    new DataView(tmp).setInt32(0, val, true);
    out.push(...new Uint8Array(tmp));
  };
  out.push(0x10);
  i32(20);
  i32(rev);
  i32(generation);
  i32(offset);
  i32(total);
  i32(nextOffset);
  for (const item of items) {
    const bytes = enc.encode(JSON.stringify(item));
    out.push(0x11);
    i32(bytes.length);
    out.push(...bytes);
  }
  return new Uint8Array(out);
}

function makeDgw2Error(message) {
  const bytes = new TextEncoder().encode(message);
  const out = [0x44, 0x47, 0x57, 0x32, 2, 3, 0, 0, 0x1f];
  const tmp = new ArrayBuffer(4);
  new DataView(tmp).setInt32(0, bytes.length, true);
  out.push(...new Uint8Array(tmp), ...bytes);
  return new Uint8Array(out);
}

test("DGW2 golden zero-JSON frames and row pages decode identically on Web", () => {
  const { frames, expected } = v2;

  const snap = decodeBinaryStep(b64(frames.snapshot_screen));
  assert.equal(snap.ok, true);
  assert.equal(snap.rev, expected.snapshot_rev);
  assert.equal(snap.slices.main.id, expected.screen_id);
  assert.equal(snap.slices.main.title.text, expected.snapshot_title);
  assert.equal(snap.slices.main.sections[0].items.length, expected.snapshot_item_count);
  assert.equal(snap.slices.main.row_source, expected.snapshot_row_source);

  const leaf = decodeBinaryStep(b64(frames.patch_leaf));
  assert.equal(leaf.ok, true);
  assert.equal(leaf.rev, expected.patch_leaf_rev);
  assert.equal(leaf.slices.main.$values.$title.text, expected.patch_leaf_title);
  assert.equal(leaf.slices.main.$values.$selected_row, expected.patch_leaf_selected_row);
  assert.equal(leaf.slices.main.$values.$toast.message.text, expected.patch_leaf_toast_message);
  assert.equal(leaf.slices.main.$values.volume, expected.patch_leaf_volume);
  assert.equal(leaf.slices.main.$values["volume.$label"].text, expected.patch_leaf_volume_label);

  const lists = decodeBinaryStep(b64(frames.patch_lists));
  assert.equal(lists.ok, true);
  assert.equal(lists.rev, expected.patch_lists_rev);
  assert.equal(lists.slices.main.$values["r-1"].text, expected.patch_lists_r1_title);
  assert.equal(lists.slices.main.$values.$lists.length, 1);

  const err = decodeBinaryStep(b64(frames.error));
  assert.equal(err.ok, false);
  assert.equal(err.error, expected.error_message);

  const page = decodeBinaryRowPage(
    makeDgw2RowPage(2, 2, 0, 3, 2, [{ id: "r-0", n: 1 }, { id: "r-1", n: 2 }]),
  );
  assert.equal(page.ok, true);
  assert.equal(page.rev, 2);
  assert.equal(page.generation, 2);
  assert.equal(page.offset, 0);
  assert.equal(page.total, 3);
  assert.equal(page.next_offset, 2);
  assert.deepEqual(page.items, [{ id: "r-0", n: 1 }, { id: "r-1", n: 2 }]);

  const pageErr = decodeBinaryRowPage(makeDgw2Error("stale row generation"));
  assert.equal(pageErr.ok, false);
  assert.equal(pageErr.error, "stale row generation");
});

test("DGW2 decoder rejects malformed and legacy DGW1 frames", () => {
  assert.throws(() => decodeBinaryStep(new Uint8Array(0)));
  assert.throws(() => decodeBinaryStep(new Uint8Array([0, 1, 2, 3, 4, 5, 6, 7])));
  assert.throws(() => decodeBinaryStep(new Uint8Array([0x44, 0x47, 0x57, 0x31, 0x01, 0x01, 0x02, 0x00])));
  assert.throws(() => decodeBinaryStep(new Uint8Array([0x44, 0x47, 0x57, 0x32, 0x01, 0x01, 0x02, 0x00])));
  assert.throws(() => decodeBinaryRowPage(new Uint8Array([0x44, 0x47, 0x57, 0x31, 0x01, 0x02, 0x02, 0x00])));
  assert.throws(() => decodeBinaryRowPage(new Uint8Array([0x44, 0x47, 0x57, 0x32, 0x01, 0x02, 0x02, 0x00])));
});

test("createDengCore prefers live DGW2 binary exports when present", async () => {
  const { createDengCore } = await import("./deng-core.js");
  const { frames, expected } = v2;
  const calls = [];
  const bundle = {
    deng_setup() { calls.push("setup"); },
    deng_snapshot() { throw new Error("should not call JSON snapshot"); },
    deng_dispatch() { throw new Error("should not call JSON dispatch"); },
    deng_resolve() { throw new Error("should not call JSON resolve"); },
    deng_set_env() { throw new Error("should not call JSON set_env"); },
    deng_snapshot_bin() { calls.push("snapshot_bin"); return b64(frames.snapshot_screen); },
    deng_dispatch_bin(bytes) {
      assert.ok(bytes instanceof Uint8Array);
      calls.push("dispatch_bin");
      return b64(frames.patch_leaf);
    },
    deng_resolve_bin() { calls.push("resolve_bin"); return b64(frames.snapshot_screen); },
    deng_set_env_bin() { calls.push("set_env_bin"); return b64(frames.snapshot_screen); },
  };
  const core = createDengCore(bundle);
  core.start();
  assert.equal(core.getRev(), expected.snapshot_rev);
  assert.equal(core.getSlices().main.title.text, expected.snapshot_title);
  const step = core.dispatch({ event: "leaf" });
  assert.equal(step.rev, expected.patch_leaf_rev);
  assert.equal(core.getSlices().main.title.text, expected.patch_leaf_title);
  assert.deepEqual(calls, ["setup", "snapshot_bin", "dispatch_bin"]);
});

test("Web decode benchmark (JSON vs DGW2 500-item screen & patch)", () => {
  const itemCount = 500;
  const items = [{
    kind: "slider", id: "volume", title: { kind: "literal", text: "Volume" },
    value: 25, min: 0, max: 100, step: 1, label: { kind: "literal", text: "25%" }, disabled: false,
  }];
  for (let i = 1; i < itemCount; i += 1) {
    items.push({
      kind: "row", id: `row_${i}`, title: { kind: "literal", text: `Order #${i}` },
      subtitle: { kind: "literal", text: `Desk ${i % 8}` }, value: { kind: "literal", text: `$${100 + i}` },
      tone: "default", accessory: { kind: "none" }, disabled: false, actions: [],
    });
  }
  const fullJson = JSON.stringify({
    version: 2, ok: true, rev: 1, changed: true, view_model: { step: 1 },
    effects: [], pending_effects: 0, sub_ops: [], active_subscriptions: 0,
    changed_slices: ["main"],
    slices: { main: { id: "bench-orders", title: { kind: "literal", text: "Orders" }, title_mode: "large", sections: [{ id: "orders", items }], sheets: [] } },
  });

  // Build DGW2 500-item screen frame
  const strings = [];
  const strIdx = new Map();
  const intern = (s) => {
    if (strIdx.has(s)) return strIdx.get(s);
    const id = strings.length;
    strings.push(s);
    strIdx.set(s, id);
    return id;
  };
  const varint = (buf, val) => {
    let v = val >>> 0;
    while (v >= 0x80) { buf.push((v & 0x7f) | 0x80); v >>>= 7; }
    buf.push(v);
  };
  const i32 = (buf, val) => {
    const tmp = new ArrayBuffer(4);
    new DataView(tmp).setInt32(0, val, true);
    buf.push(...new Uint8Array(tmp));
  };
  const u16 = (buf, val) => {
    buf.push(val & 0xff, (val >>> 8) & 0xff);
  };
  const f64 = (buf, val) => {
    const tmp = new ArrayBuffer(8);
    new DataView(tmp).setFloat64(0, val, true);
    buf.push(...new Uint8Array(tmp));
  };
  const tlv = (buf, tag, payload) => {
    buf.push(tag); i32(buf, payload.length); buf.push(...payload);
  };
  const body = [];
  varint(body, intern("main"));
  varint(body, intern("bench-orders"));
  body.push(0); varint(body, intern("Orders"));
  body.push(0); u16(body, 0);
  varint(body, 1);
  varint(body, intern("orders")); body.push(0); varint(body, itemCount);
  body.push(1, 1); varint(body, intern("volume"));
  body.push(0); varint(body, intern("Volume"));
  f64(body, 25); f64(body, 0); f64(body, 100); f64(body, 1);
  body.push(0); varint(body, intern("25%"));
  for (let i = 1; i < itemCount; i += 1) {
    body.push(0, 3); varint(body, intern(`row_${i}`));
    body.push(0); varint(body, intern(`Order #${i}`));
    body.push(0);
    body.push(0); varint(body, intern(`Desk ${i % 8}`));
    body.push(0); varint(body, intern(`$${100 + i}`));
  }
  varint(body, 0);
  const enc = new TextEncoder();
  const strTbl = [];
  varint(strTbl, strings.length);
  for (const s of strings) {
    const b = enc.encode(s);
    varint(strTbl, b.length);
    for (let k = 0; k < b.length; k += 1) strTbl.push(b[k]);
  }
  const dgw2Full = [0x44, 0x47, 0x57, 0x32, 2, 1, 3, 0];
  tlv(dgw2Full, 0x0a, strTbl);
  const revB = []; i32(revB, 1); tlv(dgw2Full, 0x01, revB);
  tlv(dgw2Full, 0x0c, body);
  const dgw2FullBytes = new Uint8Array(dgw2Full);

  const pStr = []; varint(pStr, 3);
  for (const s of ["main", "volume", "80%"]) { const b = enc.encode(s); varint(pStr, b.length); pStr.push(...b); }
  const pBody = []; varint(pBody, 0); varint(pBody, 2);
  pBody.push(0x08); varint(pBody, 1); f64(pBody, 80);
  pBody.push(0x09); varint(pBody, 1); pBody.push(1, 0); varint(pBody, 2);
  const dgw2Patch = [0x44, 0x47, 0x57, 0x32, 2, 1, 3, 0];
  tlv(dgw2Patch, 0x0a, pStr);
  tlv(dgw2Patch, 0x01, revB);
  tlv(dgw2Patch, 0x0d, pBody);
  const dgw2PatchBytes = new Uint8Array(dgw2Patch);

  const iters = 50;
  let t0 = performance.now();
  for (let i = 0; i < iters; i += 1) JSON.parse(fullJson);
  const fullJsonMs = (performance.now() - t0) / iters;

  t0 = performance.now();
  for (let i = 0; i < iters; i += 1) decodeBinaryStep(dgw2FullBytes);
  const fullDgw2Ms = (performance.now() - t0) / iters;

  const pIters = 200;
  t0 = performance.now();
  for (let i = 0; i < pIters; i += 1) decodeBinaryStep(dgw2PatchBytes);
  const patchDgw2Ms = (performance.now() - t0) / pIters;

  console.log(
    `[bench:web] full_500_json_ms=${fullJsonMs.toFixed(3)} full_500_dgw2_ms=${fullDgw2Ms.toFixed(3)} values_patch_dgw2_ms=${patchDgw2Ms.toFixed(3)}`,
  );
  assert.equal(decodeBinaryStep(dgw2FullBytes).slices.main.sections[0].items.length, itemCount);
});

test("DGW2 decodes native Picker (0x0C), Menu (0x0D), and Table (0x0E) items on Web", () => {
  const strings = [
    "main", "native-items", "Catalog", "sec1",
    "p1", "View", "grid", "Grid", "list", "List",
    "m1", "More", "b1", "Export",
    "t1", "Orders", "c_sym", "Symbol", "c_px", "Price", "row1", "AAPL", "192.50",
  ];
  const varint = (buf, val) => {
    let v = val >>> 0;
    while (v >= 0x80) { buf.push((v & 0x7f) | 0x80); v >>>= 7; }
    buf.push(v);
  };
  const i32 = (buf, val) => {
    const tmp = new ArrayBuffer(4);
    new DataView(tmp).setInt32(0, val, true);
    buf.push(...new Uint8Array(tmp));
  };
  const tlv = (buf, tag, payload) => {
    buf.push(tag); i32(buf, payload.length); buf.push(...payload);
  };
  const enc = new TextEncoder();
  const strTbl = [];
  varint(strTbl, strings.length);
  for (const s of strings) {
    const b = enc.encode(s);
    varint(strTbl, b.length);
    strTbl.push(...b);
  }
  const body = [];
  varint(body, 0);
  varint(body, 1);
  body.push(0); varint(body, 2);
  body.push(0, 0, 0);
  varint(body, 1);
  varint(body, 3); body.push(0); varint(body, 3);

  // 0x0C Picker
  body.push(0x0c);
  varint(body, 4); body.push(0); varint(body, 5);
  body.push(1);
  varint(body, 6);
  varint(body, 2);
  varint(body, 6); body.push(0); varint(body, 7); body.push(0);
  varint(body, 8); body.push(0); varint(body, 9); body.push(0);

  // 0x0D Menu
  body.push(0x0d, 1);
  varint(body, 10); body.push(0); varint(body, 11);
  body.push(1, 16);
  varint(body, 1);
  body.push(0); varint(body, 12); body.push(0); varint(body, 13); body.push(0, 0);

  // 0x0E Table
  body.push(0x0e, 3);
  varint(body, 14); body.push(0); varint(body, 15);
  varint(body, 2);
  body.push(1); varint(body, 16); body.push(0); varint(body, 17);
  body.push(7); varint(body, 18); body.push(0); varint(body, 19); body.push(2); i32(body, 120);
  varint(body, 1);
  body.push(0); varint(body, 20); varint(body, 2);
  body.push(0); varint(body, 21);
  body.push(0); varint(body, 22);
  varint(body, 18); body.push(1);

  varint(body, 0);

  const frame = [0x44, 0x47, 0x57, 0x32, 2, 1, 3, 0];
  tlv(frame, 0x0a, strTbl);
  const revB = []; i32(revB, 1); tlv(frame, 0x01, revB);
  tlv(frame, 0x0c, body);

  const decoded = decodeBinaryStep(new Uint8Array(frame));
  assert.equal(decoded.ok, true);
  const items = decoded.slices.main.sections[0].items;
  assert.equal(items.length, 3);
  assert.equal(items[0].kind, "picker");
  assert.equal(items[0].style, "menu");
  assert.equal(items[0].selected, "grid");
  assert.equal(items[0].options.length, 2);
  assert.equal(items[1].kind, "menu");
  assert.equal(items[1].icon, "settings");
  assert.equal(items[1].actions[0].id, "b1");
  assert.equal(items[2].kind, "table");
  assert.equal(items[2].columns[1].align, "end");
  assert.equal(items[2].columns[1].width, 120);
  assert.equal(items[2].rows[0].cells[1].text, "192.50");
  assert.deepEqual(items[2].sort, { column: "c_px", direction: "desc" });
  assert.equal(items[2].striped, true);
});

test("DGW2 golden snapshot_native_items decodes Picker, Menu, and Table on Web", () => {
  const { frames, expected } = v2;
  const decoded = decodeBinaryStep(b64(frames.snapshot_native_items));
  assert.equal(decoded.ok, true);
  assert.equal(decoded.rev, 1);
  const screen = decoded.slices.main;
  assert.equal(screen.id, expected.native_items_screen_id);
  assert.equal(screen.title.text, expected.native_items_title);
  assert.equal(screen.style.inset, 16);
  assert.equal(screen.style.max_width, 1040);
  assert.equal(screen.style.serif, false);
  assert.equal(screen.layout.length, 1);
  assert.equal(screen.layout[0].columns, 1);
  assert.equal(screen.layout[0].motion.curve, "EaseOut");

  const items = screen.sections[0].items;
  assert.equal(items.length, 3);

  assert.equal(items[0].kind, "picker");
  assert.equal(items[0].id, expected.native_items_picker_id);
  assert.equal(items[0].style, "menu");
  assert.equal(items[0].selected, expected.native_items_picker_selected);
  assert.equal(items[0].options.length, 2);
  assert.deepEqual(items[0].options[0].action.event_json, { event: 1 });
  assert.deepEqual(items[0].options[1].action.event_json, { event: 2 });

  assert.equal(items[1].kind, "menu");
  assert.equal(items[1].id, expected.native_items_menu_id);
  assert.equal(items[1].icon, "settings");
  assert.equal(items[1].disabled, false);
  assert.equal(items[1].actions[0].id, expected.native_items_menu_action_id);
  assert.equal(items[1].actions[0].role, "primary");
  assert.deepEqual(items[1].actions[0].action.event_json, { event: 3 });

  assert.equal(items[2].kind, "table");
  assert.equal(items[2].id, expected.native_items_table_id);
  assert.equal(items[2].columns[0].sortable, true);
  assert.equal(items[2].columns[1].align, "end");
  assert.equal(items[2].columns[1].width, 120);
  assert.equal(items[2].rows.length, expected.native_items_table_row_count);
  assert.equal(items[2].rows[0].cells[0].text, "AAPL");
  assert.equal(items[2].rows[0].cells[1].text, "192.50");
  assert.equal(items[2].rows[1].cells[0].text, "MSFT");
  assert.equal(items[2].rows[1].cells[1].text, "420.10");
  assert.deepEqual(items[2].sort, {
    column: expected.native_items_table_sort_column,
    direction: "desc",
  });
  assert.equal(items[2].striped, true);
});

test("DGW2 golden snapshot_native_screen_fields decodes Row.accessory and native screen fields on Web", () => {
  const { frames, expected } = v2;
  const decoded = decodeBinaryStep(b64(frames.snapshot_native_screen_fields));
  assert.equal(decoded.ok, true);
  assert.equal(decoded.rev, 1);
  const screen = decoded.slices.main;
  assert.equal(screen.id, expected.native_screen_id);
  assert.equal(screen.title.text, expected.native_screen_title);
  assert.equal(screen.style.inset, 16);
  assert.equal(screen.style.light.page, 0xf3f2ed);
  assert.equal(screen.style.dark.accent, 0x91e5cd);
  assert.equal(screen.layout.length, 3);
  assert.equal(screen.layout[2].motion.fade, true);
  assert.deepEqual(screen.navigation, {
    section: expected.native_screen_nav_section,
    selected: expected.native_screen_nav_selected,
    rail_width: 0,
    style: expected.native_screen_nav_style,
  });
  assert.deepEqual(screen.floating_bars, {
    navigation: expected.native_screen_nav_section,
    toolbar: expected.native_screen_toolbar,
  });
  assert.deepEqual(screen.presentation, {
    id: expected.native_screen_presentation_id,
    on_dismiss: { event: 9 },
    placement: expected.native_screen_presentation_placement,
  });

  const rows = screen.sections[2].items;
  assert.equal(rows.length, 3);
  assert.deepEqual(rows[0].accessory, { kind: "chevron" });
  assert.deepEqual(rows[1].accessory, { kind: "checkmark" });
  assert.deepEqual(rows[2].accessory, {
    kind: "badge",
    text: { kind: "literal", text: expected.native_screen_badge_text },
  });
});

test("DGW2 decodes native extended screen fields (flags & 16384) on Web", () => {
  const strings = [
    "main", "ext-screen", "Extended",
    "history", "entries",
    "sc1", "k", "Search",
    "d1", "Detail", "dsec",
    "pop1", "anchor_btn", "psec",
  ];
  const varint = (buf, val) => {
    let v = val >>> 0;
    while (v >= 0x80) { buf.push((v & 0x7f) | 0x80); v >>>= 7; }
    buf.push(v);
  };
  const i32 = (buf, val) => {
    const tmp = new ArrayBuffer(4);
    new DataView(tmp).setInt32(0, val, true);
    buf.push(...new Uint8Array(tmp));
  };
  const tlv = (buf, tag, payload) => {
    buf.push(tag); i32(buf, payload.length); buf.push(...payload);
  };
  const enc = new TextEncoder();
  const strTbl = [];
  varint(strTbl, strings.length);
  for (const s of strings) {
    const b = enc.encode(s);
    varint(strTbl, b.length);
    strTbl.push(...b);
  }
  const body = [];
  varint(body, 0);
  varint(body, 1);
  body.push(0); varint(body, 2);
  body.push(0, 0x00, 0x40); // title_mode=0, flags=16384
  varint(body, 0); // 0 sections
  varint(body, 0); // 0 sheets

  body.push(0x3f); // ext_flags = all 6 fields
  // bit 0: route + allows_exit
  body.push(3);
  i32(body, 5); i32(body, 1);
  varint(body, 2); i32(body, 1); i32(body, 4);
  varint(body, 3); i32(body, 1); i32(body, 2); i32(body, 4);
  // bit 1: motion_theme
  for (const v of [300, 220, 400, 200, 70, 310, 95, 24, 18]) i32(body, v);
  // bit 2: sheet_rows
  varint(body, 1); varint(body, 3); varint(body, 4);
  // bit 3: shortcuts
  varint(body, 1);
  body.push(3);
  varint(body, 5); varint(body, 6);
  varint(body, 2); body.push(0, 1);
  body.push(0);
  body.push(0); varint(body, 7);
  // bit 4: nav_stack
  varint(body, 1);
  varint(body, 8); body.push(0); varint(body, 9);
  varint(body, 1); varint(body, 10); body.push(0); varint(body, 1); body.push(0x0a);
  body.push(0);
  // bit 5: popover
  varint(body, 11); varint(body, 12); body.push(3);
  varint(body, 1); varint(body, 13); body.push(0); varint(body, 1); body.push(0x0a);
  body.push(0);

  const frame = [0x44, 0x47, 0x57, 0x32, 2, 1, 3, 0];
  tlv(frame, 0x0a, strTbl);
  const revB = []; i32(revB, 1); tlv(frame, 0x01, revB);
  tlv(frame, 0x0c, body);

  const decoded = decodeBinaryStep(new Uint8Array(frame));
  assert.equal(decoded.ok, true);
  const screen = decoded.slices.main;
  assert.deepEqual(screen.route, {
    version: 5,
    path: [1, 4],
    retained: [1, 2, 4],
    presented: true,
    tab: 1,
  });
  assert.equal(screen.allows_exit, true);
  assert.deepEqual(screen.motion_theme, {
    route_ms: 300,
    tab_ms: 220,
    card_ms: 400,
    fade_ms: 200,
    press_ms: 70,
    release_ms: 310,
    press_percent: 95,
    parallax_percent: 24,
    corner: 18,
  });
  assert.deepEqual(screen.sheet_rows, { history: "entries" });
  assert.equal(screen.shortcuts.length, 1);
  assert.equal(screen.shortcuts[0].id, "sc1");
  assert.equal(screen.shortcuts[0].key, "k");
  assert.deepEqual(screen.shortcuts[0].modifiers, ["primary", "shift"]);
  assert.deepEqual(screen.shortcuts[0].label, { kind: "literal", text: "Search" });
  assert.equal(screen.shortcuts[0].allow_in_input, true);
  assert.equal(screen.nav_stack.entries.length, 1);
  assert.equal(screen.nav_stack.entries[0].id, "d1");
  assert.equal(screen.nav_stack.entries[0].title.text, "Detail");
  assert.equal(screen.nav_stack.entries[0].sections[0].id, "dsec");
  assert.equal(screen.popover.id, "pop1");
  assert.equal(screen.popover.anchor_id, "anchor_btn");
  assert.equal(screen.popover.edge, "trailing");
  assert.equal(screen.popover.sections[0].id, "psec");
});
