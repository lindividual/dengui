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
