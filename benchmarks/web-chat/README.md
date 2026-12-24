# Matched Chat Workload in a Browser

End-to-end Web benchmark for Roadmap Check #1 (`docs/roadmap-v1.md`):
seeds **5,000 messages across 100 conversations** (50 messages each) in
[`chat_workload.mbt`](./chat_workload.mbt), then drives the real DOM from an
external same-origin iframe ([`probe.html`](./probe.html)) inside fresh
headless Chrome launches.

## What is measured

- **Cold ready**: navigation to first animation frame where `Conv #1`, `5,000`,
  `composer`, `next_conv`, `burst_100`, and `msg-0` are visible and hit-testable.
- **Edit draft**: synthetic `input` event on `composer` until value matches and
  `send` is enabled.
- **Send message**: `click()` on `send` until `Total` increments, `composer`
  clears, and the new message appears at `msg-0`.
- **Switch conversation**: `click()` on `next_conv` until `Conv #N` and its
  first message row are visible and hit-testable.
- **Burst +100 messages**: `click()` on `burst_100` until `Total` increases by
  100 and the burst message renders at `msg-0`.
- **Scroll cadence & memory**: 32-step scroll `requestAnimationFrame` intervals,
  dropped frames (`> 20 ms`), and `performance.memory.usedJSHeapSize` peak.

Fixture generation runs once in `init`, outside timed sections. Each browser
launch runs 2 warmup cycles (excluded) followed by 16 measured cycles.

## Reproduce

Run from the SDK root (macOS auto-detects Google Chrome; set `CHROME_BIN` on
Linux if Chrome is not `google-chrome`):

```sh
moon build --target native --release scripts/cmd/dengui
DENGUI="$PWD/_build/native/release/build/scripts/cmd/dengui/dengui.exe"
"$DENGUI" build web --source benchmarks/web-chat/chat_workload.mbt
moon run benchmarks/web-chat/run.mbtx -- dist/org.dengui.preview.x636861745f776f726b6c6f6164/web 3 dist/web-chat.json
```
