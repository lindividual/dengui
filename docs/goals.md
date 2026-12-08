# Dengui goals and optimization backlog

This is the goal-level companion to `agent-native-roadmap.md`. The roadmap
tracks milestone-sized correctness/architecture items; this document tracks
the four product goals, what is done under each, and what optimization
opportunities remain. Items are re-prioritized by evidence: benchmarks,
profiles, and whatever real apps actually hit.

## Goal 1 — performance

Done so far:

- diff-aware reconciliation: unchanged frames emit zero ops
  (1.35MB → 30 bytes at 8201 nodes; one-text-change → 156 bytes)
- keyed child matching is O(n), no longer O(n²)
- single-element reorder costs one Move; arbitrary permutations converge
  through the positional sweep (mirror-simulation property tests)
- streaming wire encoders for frame/ops/automation JSON (3.5–7x encode),
  byte-equality pinned against the tree encoders
- benchmark harness: `bench/`, `scripts/cmd/bench_core_report`, `scripts/cmd/bench_compare`,
  `scripts/cmd/agent_perf`; scaling is linear everywhere at 1000→2000 rows
- CI regression gate: native `moon check`/`moon test`, command-package builds,
  and same-runner base-vs-candidate core benchmark comparison
- fixed-pitch large-list virtualization primitives: `virtual_window` and
  `virtual_list` materialize only the visible keyed row window plus overscan,
  while leading/trailing spacers preserve the full scroll extent as ordinary
  backend-independent nodes; canvas rendering also culls draw commands outside
  scroll viewport clips. In the current Linux benchmark at 2000 rows, virtual
  cases scale flat at 1000→2000 rows; canvas scroll pipeline is about 1.9ms
  unvirtualized vs 0.023ms virtualized, semantic initial reconcile about 1.7ms
  vs 0.011ms, and one-row virtual window movement emits a bounded 7-op batch

Remaining, in rough priority order:

| item | value | cost | notes |
|---|---|---|---|
| P2 frame incrementality (dirty subtree / persistent layout) | medium | **high** | the one true architectural item. canvas is still O(tree) per frame. Deliberately deferred until a real workload hits the frame budget — even 8201-node stress is ~2.5ms |
| P4 re-profile allocation after streaming encoders | medium | low | tree building itself may now dominate allocation; measure before acting |
| P5 binary/compact batch encoding | low | high | **deliberate deferred**: payload is no longer the bottleneck; only revisit if IPC bandwidth becomes one |
| P6 general LIS-minimal moves | low | medium | sweep is correct but not minimal for complex shuffles; naive skip-LIS is provably wrong with exact-index Move semantics |

## Goal 2 — agent-friendliness

Done:

- structured `perf` endpoint: pull/ack latency percentiles, payload bytes,
  output cardinality, empty pulls — low-token by design
- settle truthfulness layers: dirty / output ack / native geometry,
  explicitly not compositor proof
- scoped `ui_tree` (test-id subtree, depth caps with `truncated_children`)
- `ui_diff`: incremental semantic deltas instead of whole-tree rescans,
  with unique test-id/key sibling matching across mid-list insertions
- automation projection caching keyed by frame sequence plus invalidation
  generation; repeated queries in an unchanged frame do not re-render
- native canvas automation providers for `ui_tree`/`ui_diff`, projecting
  the same backend-independent semantic tree as semantic hosts
- test-id-first driving, screenshots, `native_layout`, trace, smoke/perf
  scripts; macOS semantic/canvas smoke matrix green
- persistent semantic-intent trace substrate: captures can be saved as
  `dengui-trace-v1` files, replayed through the runtime with explicit events,
  and validated offline in CI; raw coordinate/key input remains audit-only

Remaining:

| item | value | cost | notes |
|---|---|---|---|
| A5 compositor presentation truth | medium | high | nothing proves a frame actually presented; needs platform-specific presentation callbacks |
| A6 accessibility-tree inspection | medium | medium | second channel for agents to understand screen state (roadmap M4 leftover) |

## Goal 3 — expressiveness

Current widget set: column/row/hstack/vstack/zstack/overlay/scroll/text/
button/text_input/spacer/image/raster/custom — demo-grade, not product-grade.
`raster` is now the preferred custom-visual primitive: bounded custom painting
inside a semantic tree, rather than a parallel whole-canvas product backend.

| item | value | cost | notes |
|---|---|---|---|
| E1 basic controls: toggle/slider/checkbox/picker/tabs | high | medium | cost is in the host matrix, not any single control |
| E2 layout: grid/wrap, uniform weights, line-limit/truncation | high | medium | music/reminder-style UIs already press the boundary |
| E3 rich text spans / font families | medium | medium | synced-lyrics highlighting in music already wants this |
| E4 gestures & scroll: position readback, drag/swipe, wheel unification | medium | medium | typed hover and scroll-position readback exist; Android native-swipe and web browser wheel validation now pass. Drag/pinch remain **deliberate deferred**; deeper wheel unification remains |
| E5 declarative animation | medium | high | needs a host-driven vs framework-driven architectural stance, same family as host-owned services |
| E6 focus traversal / keyboard shortcuts | medium | medium | required for desktop-grade products |
| E7 image/asset pipeline | low-medium | medium | Image kind exists and Apple semantic resolves named bundle assets; cross-host asset loading has no unified story |
| E8 raster leaf hardening | high | medium | vertical slice exists; needs visual host validation, command parity, input policy decisions, and migration of custom visuals away from whole-canvas apps |

## Goal 4 — multi-platform support

Current: macOS/iOS (canvas + semantic), web (canvas + DOM), Android
Compose; host-owned audio v0 landing across all four.

Done (2026-12-07): Android Compose agent smoke covers todo/chat/reminder and
agent perf records emulator baselines through the same semantic test-id, settle,
geometry, and capture path as the other native-mirror hosts. The platform
capability truth table lives in `capability-matrix-v0.md`; reminder smoke also
validates accessibility labels/hints in Android's real `uiautomator` tree.

| item | value | cost | notes |
|---|---|---|---|
| M2 web DOM mirror parity with native semantic | medium | medium | drift risk grows as the protocol evolves |
| M4 XCUITest real-touch validation | medium | medium | simulator socket driving works; the real input pipeline is unvalidated (roadmap M4 leftover) |
| M5 window resize / multi-window | low-medium | medium | desktop productization |
| M6 host-owned service pattern generalization | medium | medium | audio is the first instance (intent export + host pushback); video/haptics/clipboard/notifications can share the shape |

## Goal 5 — MoonBit-native core and toolchain

Dengui's default implementation location should be shared MoonBit code.
Hosts stay thin platform adapters: windows/surfaces, OS input/IME/focus,
accessibility lifecycle, rendering/controls, and platform service primitives.
Whenever a decision can be represented in pure MoonBit, it should live there
exactly once so it is portable, testable with `moon test --target native`,
benchmarkable with the native toolchain, and inspectable by agents.

This is not a purge of host code: OS integration and platform-native controls
remain host-owned. The goal is that portable policy and semantics live in
MoonBit rather than being duplicated across shell implementations.

| item | value | cost | notes |
|---|---|---|---|
| MB1 move platform-neutral policy/state machines from shells into shared MoonBit | high | medium-high | input/gesture/effect ordering, layout, protocol validation; hosts own only OS facts and capabilities |
| MB2 make native `moon test` the canonical correctness gate | high | low-medium | prefer headless pure tests; use property tests where ordering/reconciliation invariants matter |
| MB3 use MoonBit types to make protocol states explicit | medium-high | medium | reduce stringly-typed JSON/state inside core; serialize only at the host boundary |
| MB4 native benchmark/profiling workflow as first-class evidence | medium | low | extend the existing bench harness; measure before optimization |
| MB5 document MoonBit feature/toolchain constraints and patterns | medium | low | FFI ownership/refcounting, target capabilities, packaging; prevents host-specific workarounds becoming architecture |

## Deliberate deferred

These items are consciously deferred rather than forgotten:

- P2 frame incrementality: wait for a real workload that misses frame budget;
  current even-8201-node stress is still fast enough that the architecture cost
  is not justified.
- P5 binary/compact encoding: streaming JSON removed the measured bottleneck;
  revisit only if IPC bandwidth becomes the limiting factor.
- drag/pinch gestures: hover and scroll readback landed first; continuous
  gestures need explicit cancellation, scroll-competition policy, and real
  pointer/touch validation before they become protocol surface.
- cross-host accessibility-tree inspection: Android's real tree is validated in
  smoke through `uiautomator`, but a portable `tree --ax` channel needs host
  AX APIs and should not be approximated by re-exporting dengui's own
  automation projection.
- scroll-readback hardening: semantic hosts may emit per-frame positions, and
  canvas cannot yet report framework/bottom-anchor initiated movement. The
  first warm Android virtualprobe measurement (`scroll_probe`, two native
  swipes) saw about 50 scroll events/s with one output pull per event, but
  core pull p95 was only about 0.010ms and platform gfxinfo stayed in the
  low-single-digit to roughly 10% janky range rather than sustained deadline
  failure. Throttling/coalescing is therefore still deliberate
  deferred; revisit when controlled measurements show sustained frame-deadline
  misses rather than merely high event frequency or ack queueing.
- variable-height virtualization: fixed pitch is deliberate v0. Dynamic
  viewport-height readback now exists as a typed geometry fact, but variable-height
  measurement caching remains architecture work that should be pulled by a real
  large-list app rather than guessed now.
- M5 scheduler restructuring: the M3 ordering prerequisite is now explicit, but
  the queue/vsync rewrite should still wait for a concrete ordering or frame
  scheduling pain rather than happening as speculative architecture.

## Prioritization logic

1. Evidence over intuition: benchmark/profile first, optimize what the
   data indicts. The benchmark harness and `perf` endpoint exist so every
   optimization decision can be verified rather than guessed.
2. Cheap compounding wins first: agent query ergonomics and CI wiring
   accelerate everything after them.
3. Defer architecture-scale work until measured pain: frame incrementality
   (P2) stays deferred while even stress workloads fit the frame budget.
4. Real apps pull features: what the music/reminder demos actually need
   outranks abstract completeness.
