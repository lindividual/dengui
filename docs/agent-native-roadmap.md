# Agent-native roadmap

This document is the iteration tracker for dengui's agent-native runtime and
debug surface. It is intentionally operational: every item should be small
enough to verify in one coding pass. `goals.md` tracks the higher-level
product goals and optimization backlog that this roadmap feeds. `v0.2-plan.md`
records the next release scope and release gate derived from the current
validation gaps.

## Architectural direction

Dengui is an embedder/engine framework, not a process-owning product shell.

```text
platform embedder (main thread)
  owns OS loop, windows/surfaces, input, IME, focus, accessibility, lifecycle

dengui runtime (owner/runtime thread)
  owns app model/update/effects, widget tree, reconciliation,
  scheduling, semantic actions, debug/trace/automation ordering

backend surface
  applies one committed batch as native semantic controls; bounded raster
  leaves may paint custom visuals inside that semantic mirror. Whole-canvas
  raster shells are legacy/reference surfaces rather than the product direction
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
- [ ] accessibility-tree inspection (`tree --ax` equivalent) for semantic controls — Android smoke now validates the real tree externally through `uiautomator`; the cross-host agent channel is deliberate deferred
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
- [ ] compact/binary batch encoding evaluation — **deliberate deferred**: streaming JSON encoders landed first (3.5-7x encode speedup); revisit only if payload size still dominates after incremental frames
- [x] only-changes-travel audit for props, text, and handler tables: reconciliation now diffs props/text/event sets and emits no ops for unchanged nodes; keyed matching is O(n) and single-element reordering is one move. Layout/dirty-subtree incrementality remains the deferred architectural item
- [x] frame health metrics: `perf` debug command reports pull duration, ack latency, payload bytes, output items, empty pulls
- [x] agent query ergonomics: scoped `ui_tree` (test-id subtree, depth caps with explicit truncation) and incremental `ui_diff` — agents can ask "what changed" instead of re-scanning whole trees

### M7 — product-grade accessibility

- [x] semantic roles/states map to platform accessibility traits/values (v0: button/header/selected)
- [x] clickable containers expose real button/action semantics
- [ ] no duplicate text exposure in the accessibility tree
- [ ] focus request/result and accessibility actions become platform channels

## Latest validation snapshot

- Validation snapshots age quickly; use the commands themselves as the truth.
  Current raster-leaf, fixed-pitch virtualization, and dynamic viewport branch
  validation: `moon test --target native --deny-warn` 136/136 passing and
  `moon test --target js --deny-warn` 109/109 passing.
- Android Compose todo/reminder APK compilation passes on this VM;
  `scripts/cmd/agent_smoke android-compose reminder` passes on the emulator and
  validates test tags plus accessibility labels/hints in the real `uiautomator`
  tree. `scripts/cmd/android_real_input` now validates a native Android swipe,
  scroll-position readback, viewport-height geometry, virtualized row exposure,
  and probe test tags in the real accessibility tree. `scripts/cmd/web_real_input`
  validates real Chrome pointer hover/wheel input, DOM/canvas scroll readback,
  viewport geometry, and bounded virtual-list materialization through CDP
  input events.
- Apple viewport validation completed in the macOS child session: macOS and
  iOS semantic virtualprobe builds compile, launch, and replace the model's
  480px estimate with first-layout host viewport facts (657 and 715.67
  logical units respectively). Resize updates and real-input row-window
  validation on Apple remain open.
- Apple validation completed in a macOS child session: macOS/iOS semantic
  and canvas chat builds compile; all four corresponding `agent_smoke` runs
  pass; real macOS pointer input validates hover enter/leave; real macOS wheel
  and iOS touch-drag input validate native scroll-position readback. iOS
  canvas hover/drag remains unverified because the simulator had no pointer
  drive.
- Live visual screenshots were inspected for the macOS semantic todo vertical
  slice and the wide macOS semantic Reminders mock
  (`docs/screenshots/reminder-macos.png`).


## Current iteration checklist

1. Keep the M1/M2 vertical slice green for semantic hosts; whole-canvas builds
   only need to remain useful as legacy/reference surfaces.
2. Raster-leaf vertical slice exists: next hardening is browser/Compose visual
   validation, command parity decisions, and migration of remaining custom
   visuals away from whole-canvas apps.
3. M3 core ordering is closed. Apple compile plus real hover/scroll input
   validation is green; Android/web real-input scroll validation is now green
   on the virtualprobe fixture. Next hardening is truthful presentation evidence
   and broader cross-host accessibility inspection.
4. P1 fixed-pitch large-list virtualization primitives are implemented with
   benchmark coverage, dynamic viewport-height facts, and Android/web
   fill-viewport probe validation. Scroll-event coalescing has now been
   measured on Android and is deliberately not implemented yet: warm native
   swipe streams reached roughly 50 events/s with only low-single-digit to
   roughly 10% gfxinfo jank, not sustained deadline failure.
   Next hardening is real product-app adoption and variable-height rows,
   pulled by measured workload rather than speculative API.
5. M5 scheduler restructuring is deliberate deferred: the M3 prerequisite is
   explicit now, but the rewrite should wait for concrete ordering or frame
   scheduling pain rather than happen speculatively.

## Non-goals for now

- copying wei-agent-v2's `wei_run` process ownership model
- making the debug socket a production feature
- coordinate-first automation when a semantic test id exists
- a parallel whole-canvas product backend or second application runtime;
  canvas automation remains only for the legacy/reference renderer while
  raster leaves use the semantic protocol
