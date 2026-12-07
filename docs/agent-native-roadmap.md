# Agent-native roadmap

This document is the iteration tracker for dengui's agent-native runtime and
debug surface. It is intentionally operational: every item should be small
enough to verify in one coding pass. `goals.md` tracks the higher-level
product goals and optimization backlog that this roadmap feeds.

## Architectural direction

Dengui is an embedder/engine framework, not a process-owning product shell.

```text
platform embedder (main thread)
  owns OS loop, windows/surfaces, input, IME, focus, accessibility, lifecycle

dengui runtime (owner/runtime thread)
  owns app model/update/effects, widget tree, reconciliation,
  scheduling, semantic actions, debug/trace/automation ordering

backend surface
  applies one committed batch as native semantic controls or canvas raster
```

The main UI thread should not make unbounded synchronous waits on app logic.
When the platform needs an immediate answer, the answer should already be
mounted as a fact or policy. This is the NSH-style threading constraint.
Exact contributes the agent-native direction: uniform inspection, deterministic
clock/settle semantics, trace, screenshots/layout/perf, and test-id-first driving.

## Milestones

### M0 — semantic shell foundation (done)

- [x] semantic protocol v0.1: keyed reconciliation, move, handler lifetime
- [x] shared Apple semantic mirror
- [x] macOS semantic todo/chat shell
- [x] iOS semantic todo/chat shell with main/runtime thread split
- [x] controlled text echo/ack/reset contract
- [x] semantic automation projection in `core/protocol.mbt`

### M1 — synchronous debug command core (done)

- [x] newline-JSON command dispatcher in `shell/debug.mbt`
- [x] `ping`, canvas `input/submit/key/tap/wheel/frame/paint`
- [x] provider registration for state/tree/action/settle
- [x] `ui_tree`, `ui_tap`, `ui_input`, `ui_submit`
- [x] nonblocking `settle` / `wait_for` checks
- [x] basic trace start/stop/replay
- [x] headless command-core tests for semantic actions and wait matching
- [x] command schema documented with examples and error behavior

### M2 — host transport and platform facts (done)

- [x] shared Apple loopback `DebugServer.swift` enabled by `DENGUI_DEBUG_PORT`
- [x] macOS semantic host marshals commands onto the main thread
- [x] iOS semantic host marshals commands onto the MoonBit runtime thread
- [x] transport implements bounded waiting by polling nonblocking checks
- [x] platform facts exported: OS, backend, viewport, scale, safe area, lifecycle
- [x] real macOS semantic app driven end to end through socket

### M3 — truthful settle and ordering

- [x] distinguish model dirty, real output pull, backend output acknowledgement, and explicitly untracked presentation
- [x] distinguish semantic mirror-apply, canvas raster draw, and compositor-presented as separate stages (`presented` is protocol-visible but not falsely claimed by current hosts)
- [x] `draw_ack` contributes to settle state instead of being only a protocol noop
- [x] debug actions enter the same ordering domain as real input
- [x] per-command sequence numbers and request-id correlation
- [x] trace records command ordering, original request, and dispatch outcome
- [x] define replay semantics: semantic intent replay only; canvas coordinate/raw input audit-only

### M4 — real input and platform validation

- [x] macOS agent-driven typing/submission regression script
- [x] iOS simulator socket-driven semantic regression
- [ ] iOS real-touch/software-keyboard validation through XCUITest or equivalent
- [ ] accessibility-tree inspection (`tree --ax` equivalent) for semantic controls
- [x] screenshot capture command where the host can truthfully provide one (`kind:"view"`, explicitly not compositor proof)
- [x] test-id-scoped native geometry probe on Apple semantic hosts (`native_layout`, settle-ordered through host-reported geometry flushes)

### M5 — runtime scheduler evolution

- [ ] one explicit runtime command queue shared by real input, debug input, effects
- [ ] frame scheduler driven by display link / vsync rather than polling alone
- [ ] effect queue and timer ownership in the runtime thread
- [ ] invalidation coalescing: one runtime turn produces one commit
- [ ] bounded host measurement callback contract without deadlocks

### M6 — performance and batch protocol

- [x] benchmark reconciliation + JSON serialization for large trees (`bench/`, `scripts/cmd/bench_core_report`, `scripts/cmd/bench_compare`)
- [ ] compact/binary batch encoding evaluation — streaming JSON encoders landed first (3.5-7x encode speedup); revisit only if payload size still dominates after incremental frames
- [x] only-changes-travel audit for props, text, and handler tables: reconciliation now diffs props/text/event sets and emits no ops for unchanged nodes; keyed matching is O(n) and single-element reordering is one move. Layout/dirty-subtree incrementality remains the deferred architectural item
- [x] frame health metrics: `perf` debug command reports pull duration, ack latency, payload bytes, output items, empty pulls
- [x] agent query ergonomics: scoped `ui_tree` (test-id subtree, depth caps with explicit truncation) and incremental `ui_diff` — agents can ask "what changed" instead of re-scanning whole trees

### M7 — product-grade accessibility

- [x] semantic roles/states map to platform accessibility traits/values (v0: button/header/selected)
- [x] clickable containers expose real button/action semantics
- [ ] no duplicate text exposure in the accessibility tree
- [ ] focus request/result and accessibility actions become platform channels

## Latest validation snapshot

- `moon test --target native`: 91/91 passing, no diagnostics.
- `moon check --target native`: clean.
- Build matrix passing: macOS semantic todo/chat/reminder, iOS semantic
  todo/chat, macOS canvas todo/chat/snake, iOS canvas todo/chat/snake,
  Android Compose todo/chat, web bundles.
- `scripts/cmd/agent_smoke` passing for macOS semantic/canvas and iOS
  simulator semantic/canvas todo/chat, plus macOS semantic reminder. Smoke now
  asserts structured settle v1, framework layout geometry, ordered screenshot
  capture, native geometry frames, structural Reminders geometry, and stable
  test-id interaction.
- `scripts/cmd/agent_smoke android-compose todo/chat` passing on the Android
  emulator; `scripts/cmd/agent_perf android-compose todo/chat` records ordered
  end-to-end baselines with `dirty_plus_output_ack_plus_native_geometry`.
- Live visual screenshots were inspected for the macOS semantic todo vertical
  slice and the wide macOS semantic Reminders mock
  (`docs/screenshots/reminder-macos.png`).


## Current iteration checklist

1. Keep the M1/M2 vertical slice green for macOS/iOS semantic and canvas builds.
2. M3 core ordering is now closed; next hardening is truthful presentation evidence, then M4 real-input/AX validation.
3. Continue v0.1 hardening in parallel: dynamic platform facts, keyboard facts,
   native geometry freshness/ordering, and command schema edge cases.
4. Do not start M5 scheduler restructuring until M3 ordering semantics are
   explicit.

## Non-goals for now

- copying wei-agent-v2's `wei_run` process ownership model
- making the debug socket a production feature
- coordinate-first automation when a semantic test id exists
- a second protocol for semantic and canvas automation; one command layer
  should expose backend-appropriate capabilities
