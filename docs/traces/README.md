# Persistent trace evidence

This directory records the provenance contract for traces stored in
`fixtures/traces/`.

## Real web DOM capture evidence

`fixtures/traces/virtualprobe-web-dom-real-input.trace.json` is the v0.2
end-to-end evidence fixture. It was captured from a live headless Chromium
session running `dist/virtualprobe-dom`; it was not hand-written as a trace
format example.

The capture path is:

1. `scripts/trace-web-evidence.mjs` serves the already-built
   `dist/virtualprobe-dom` static app locally.
2. It starts Chrome/Chromium with an emulated 520x720 viewport at device scale
   factor 1 and installs capture-only listeners before the application loads.
3. It drives Chromium through `Input.dispatchMouseEvent`: a pointer move into
   `probe.hover`, a move into `probe.list`, and a 480px wheel input over the
   list. This enters Chromium's input pipeline; it is not a direct call to
   `deng_ui_event` or a synthesized application model update.
4. Capture-only DOM listeners record the real `mouseenter`, `mouseleave`,
   `wheel`, `scroll`, and viewport measurement observations. They never call
   `preventDefault` or `stopPropagation`, so the production DOM wiring still
   forwards the same events through the existing `deng_ui_event` host path.
5. The harness reads the app's exported `deng_state()` and DOM metrics. It
   requires the model to show hover enter/leave, the captured scroll count to
   equal `scroll_events`, the captured viewport count to equal
   `viewport_events`, final model scroll to equal both the last captured scroll
   event and DOM `scrollTop`, and final model viewport height to equal DOM
   `clientHeight`. If those correlations fail, no trace is written.
6. The observed events are translated explicitly:
   - `ResizeObserver` height on `probe.list` -> `ui_viewport`
   - `mouseenter`/`mouseleave` on `probe.hover` -> boolean `ui_hover`
   - scroll offset on `probe.list` -> `ui_scroll`
   - raw wheel data -> a `wheel` audit-only entry

Every persisted event carries `source_capture_index`, which points back into
`capture.observed_events` so the semantic/audit event can be audited against
the exact browser observation it was derived from.

Replay remains semantic-intent-only. The raw wheel entry is preserved for
audit and is skipped by `trace_replay`; coordinates are not replay truth. In
this captured fixture, event `ok:true` means the harness observed the
corresponding production model effect through `deng_state()`/DOM metrics; the
`ui_*` entries are explicit translations of host events, not literal debug
command responses captured during the browser session.

To recapture the fixture, build the DOM bundle and run:

```sh
./scripts/build-dom.sh
node scripts/trace-web-evidence.mjs capture --out fixtures/traces/virtualprobe-web-dom-real-input.trace.json
```

To validate a fresh capture end to end (real browser capture, persistent
trace, semantic-intent replay, final-state validation), run:

```sh
./scripts/build-dom.sh
node scripts/trace-web-evidence.mjs run
```

The `run` command writes the fresh capture to
`_build/trace-evidence/virtualprobe-web-dom-real-input.trace.json` by default,
then executes:

```sh
moon run -q --target native scripts/cmd/trace_tool check --file <trace>
moon run -q --target native scripts/cmd/trace_tool replay-headless --file <trace>
```

`replay-headless` mounts virtualprobe in-process behind the semantic shell,
dispatches only the persisted `ui_*` intents by test id, skips audit-only raw
input, and compares the resulting model with `headless_expect_state`.


## Relationship to existing validators

- `scripts/cmd/trace_tool capture` records commands that pass through the
  loopback debug command processor. It is useful for agent-driven semantic
  sessions, but host-native/browser input does not automatically pass through
  that processor, so this mode by itself is not real-input evidence.
- `scripts/cmd/web_real_input` is a live regression probe: it drives real
  Chromium input and validates DOM/canvas state, but it does not persist a
  trace or replay semantic intents.
- `scripts/cmd/android_real_input` is likewise live Android input evidence,
  not a persistent capture/replay chain.
- `fixtures/traces/virtualprobe-viewport-scroll.trace.json` exercises the
  persistent file format and headless semantic replay, but has no real-capture
  provenance.

The web DOM evidence fixture in this directory bridges that gap without
changing production host adapters: capture happens in the browser harness,
while replay uses the already existing semantic `trace_replay` implementation.

## Legacy unprovenanced fixture

`fixtures/traces/virtualprobe-viewport-scroll.trace.json` predates this
capture chain and has no capture provenance. CI may continue to use it as a
format/headless replay regression, but it must not be cited as evidence of
real input capture.

## Limitations

- Chromium CDP input is reproducible browser input, not human OS-level HID
  input. It does exercise Chromium's input pipeline and the production DOM
  event wiring rather than injecting dengui messages directly.
- Semantic replay is currently headless. The browser half of the evidence is
  capture/production-input validation; replay validates runtime semantic
  intent dispatch and final model state, not DOM repainting.
- The trace is not a deterministic virtual-clock recording. Timestamps in
  `capture.observed_events` are provenance only and are not replayed.
- Capture depends on a local Chrome/Chromium binary (`CHROME_BIN` may override
  discovery), matching the existing browser validation harnesses.
