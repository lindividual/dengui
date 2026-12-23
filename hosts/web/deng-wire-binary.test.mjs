import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import { decodeBinaryStep, decodeBinaryRowPage } from "./deng-wire-binary.js";

const fixture = JSON.parse(
  fs.readFileSync(
    new URL("../../testing/conformance/wire_binary_v1.json", import.meta.url),
    "utf8",
  ),
);

function b64(s) {
  return new Uint8Array(Buffer.from(s, "base64"));
}

test("DGW1 golden binary frames decode identically on Web", () => {
  const { frames, expected } = fixture;

  const snap = decodeBinaryStep(b64(frames.snapshot));
  assert.equal(snap.ok, true);
  assert.equal(snap.rev, expected.snapshot_rev);
  assert.equal(snap.changed, true);
  assert.equal(snap.view_model.step, expected.snapshot_step);
  assert.equal(snap.slices.main.title.text, expected.snapshot_title);
  assert.deepEqual(snap.slices.rows, { count: 3, generation: 1 });

  const patch = decodeBinaryStep(b64(frames.patch));
  assert.equal(patch.ok, true);
  assert.equal(patch.rev, expected.patch_rev);
  assert.equal(patch.pending_effects, expected.patch_pending_effects);
  assert.equal(patch.effects.length, 1);
  assert.equal(patch.slices.main.$values.$title, expected.patch_title);
  assert.equal(patch.slices.main.$values.volume, expected.patch_volume);
  assert.equal(patch.view_model.step, expected.patch_step);

  const err = decodeBinaryStep(b64(frames.error));
  assert.equal(err.ok, false);
  assert.equal(err.error, expected.error_message);

  const page = decodeBinaryRowPage(b64(frames.row_page));
  assert.equal(page.ok, true);
  assert.equal(page.rev, expected.row_page_rev);
  assert.equal(page.generation, expected.row_page_generation);
  assert.equal(page.offset, expected.row_page_offset);
  assert.equal(page.total, expected.row_page_total);
  assert.equal(page.next_offset, expected.row_page_next_offset);
  assert.deepEqual(page.items, [{ id: "r-0", n: 1 }, { id: "r-1", n: 2 }]);

  const pageErr = decodeBinaryRowPage(b64(frames.row_page_error));
  assert.equal(pageErr.ok, false);
  assert.equal(pageErr.error, expected.row_page_error_message);
});

test("DGW1 decoder rejects malformed frames", () => {
  assert.throws(() => decodeBinaryStep(new Uint8Array(0)));
  assert.throws(() => decodeBinaryStep(new Uint8Array([0, 1, 2, 3, 4, 5, 6, 7])));
  assert.throws(() => decodeBinaryRowPage(new Uint8Array([0x44, 0x47, 0x57, 0x31, 0x02, 0x02, 0x02, 0x00])));
});

test("createDengCore prefers live DGW1 binary exports when present", async () => {
  const { createDengCore } = await import("./deng-core.js");
  const { frames, expected } = fixture;
  const calls = [];
  const bundle = {
    deng_setup() { calls.push("setup"); },
    deng_snapshot() { throw new Error("should not call JSON snapshot"); },
    deng_dispatch() { throw new Error("should not call JSON dispatch"); },
    deng_resolve() { throw new Error("should not call JSON resolve"); },
    deng_set_env() { throw new Error("should not call JSON set_env"); },
    deng_snapshot_bin() { calls.push("snapshot_bin"); return b64(frames.snapshot); },
    deng_dispatch_bin(bytes) {
      assert.ok(bytes instanceof Uint8Array);
      calls.push("dispatch_bin");
      return b64(frames.patch);
    },
    deng_resolve_bin() { calls.push("resolve_bin"); return b64(frames.snapshot); },
    deng_set_env_bin() { calls.push("set_env_bin"); return b64(frames.snapshot); },
    deng_rows_bin() { calls.push("rows_bin"); return b64(frames.row_page); },
  };
  const core = createDengCore(bundle, {
    effects: {
      "storage.get": () => new Promise(() => {}),
    },
  });
  core.start();
  assert.equal(core.getRev(), expected.snapshot_rev);
  assert.equal(core.getViewModel().step, expected.snapshot_step);
  const step = core.dispatch({ type: "bump" });
  assert.equal(step.rev, expected.patch_rev);
  assert.equal(core.getSlices().main.title.text, expected.patch_title);
  const page = core.readRows("rows", 0, 2, expected.row_page_generation);
  assert.equal(page.items.length, 2);
  assert.deepEqual(calls, ["setup", "snapshot_bin", "dispatch_bin", "rows_bin"]);
});

test("DGW2 golden zero-JSON frames decode identically on Web", () => {
  const v2 = JSON.parse(
    fs.readFileSync(
      new URL("../../testing/conformance/wire_binary_v2.json", import.meta.url),
      "utf8",
    ),
  );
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
});

test("Web decode benchmark (JSON vs DGW1 vs DGW2 500-item screen & patch)", () => {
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

  const patchJsonBytes = enc.encode(JSON.stringify({ $values: { volume: 80, "volume.$label": "80%" } }));
  const keyB = enc.encode("main");
  const dgw1Patch = [0x44, 0x47, 0x57, 0x31, 1, 1, 3, 0];
  tlv(dgw1Patch, 0x01, revB);
  const entry = []; u16(entry, keyB.length); entry.push(...keyB, ...patchJsonBytes);
  tlv(dgw1Patch, 0x05, entry);
  const dgw1PatchBytes = new Uint8Array(dgw1Patch);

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
  for (let i = 0; i < pIters; i += 1) decodeBinaryStep(dgw1PatchBytes);
  const patchDgw1Ms = (performance.now() - t0) / pIters;

  t0 = performance.now();
  for (let i = 0; i < pIters; i += 1) decodeBinaryStep(dgw2PatchBytes);
  const patchDgw2Ms = (performance.now() - t0) / pIters;

  console.log(
    `[bench:web] full_500_json_ms=${fullJsonMs.toFixed(3)} full_500_dgw2_ms=${fullDgw2Ms.toFixed(3)} values_patch_dgw1_ms=${patchDgw1Ms.toFixed(3)} values_patch_dgw2_ms=${patchDgw2Ms.toFixed(3)}`,
  );
  assert.equal(decodeBinaryStep(dgw2FullBytes).slices.main.sections[0].items.length, itemCount);
});
