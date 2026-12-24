# Road to Dengui 1.0

The current release candidate is [0.9.0-rc.1](../moon.mod). It supports
one MoonBit application across Web, iOS, Android and macOS. The
[v1.0 compatibility contract](./api-freeze-v1.md) (extending [v0.8 RC](./api-freeze-v0.8.md))
covers the shared ABI, wire format, core/UI/navigation/motion/driver packages, and `dengui` CLI.

## What works now

| Area | Evidence |
| --- | --- |
| Shared pages | [Reading Journal](./semantic-ui.md#run-one-screen-on-four-platforms), [Pulse showcase](../demos/pulse/pulse.mbt) (verified on Web, macOS, iOS Simulator & Android Emulator), [adaptive navigation](./semantic-ui.md#adaptive-navigation), [sheet and split layouts](./semantic-ui.md#open-details-from-any-row) |
| Native interaction | [Forms (`$dengui_input`: text, slider, date picker), menus, row actions & pull-to-refresh](./semantic-ui.md#controlled-text-fields), [large text and motion preferences](./projects.md#text-size-motion-and-safe-areas), [translations](./i18n.md#typed-messages-in-one-shared-view) |
| Application state | [Incremental slices](../core/README.mbt.md), [typed local storage](../core/README.mbt.md#store-part-of-a-model), [reconnect logic](../realtime/), [checkpoint replay](./agent-native-v2.md#commands) |
| Agent workflows | [Discover actions](./projects.md#discover-available-actions), [advance virtual time](./agent-native-v2.md#virtual-time), [test a restart](./agent-native-v2.md#cold-restart) |
| Delivery | [Project builds](./projects.md#build-outputs), [rendered windows](./projects.md#verify-several-windows), [coverage gates](../.github/workflows/ci.yml), [FFI ownership audit](../scripts/verify_ffi_asan.sh) |

## Remaining release checks

- Keep the audited v1.0 public UI, driver, motion, navigation and CLI
  contracts ([v1.0 freeze & v0.8 migration](./api-freeze-v1.md)) aligned as
  real application upgrades exercise them.
- Exercise input methods, hardware keyboards, screen readers, rotation,
  backgrounding and process termination on physical devices. Emulator and
  simulator results apply to their own environments.
- Validate signed distribution and upgrades for Apple and Android packages,
  plus published Web assets in an existing application.
- Run the application-level checks below. Keep the 80% package coverage
  gates and extend them as new stable packages are added.

## Design boundaries

Applications own the model, events and responsive decisions. The hosts
provide platform controls, text editing, accessibility and scrolling.
A new shared capability should be usable in an independent
[single-file application](./projects.md#single-file-apps) and testable
through the same [inspection commands](./projects.md#inspect-or-replay-a-flow).
Production builds keep the local debug server disabled.

## Scope of performance comparisons

Use [NSH](https://nsh.dev/docs/platforms/) as the sole external performance
baseline. The orders workload has results for [Web](./gui-bench.md#web-orders),
[Android](./gui-bench.md#android-orders) and [iOS](./gui-bench.md#ios-orders).
Each result applies to its stated backend, device and workload. Use
[Exact](https://github.com/expo/exact), [Rune](https://github.com/anomalyco/rune)
and [NitroUI](https://nitro-ui.com/docs) for API and design ideas.

## Longer-term product checks

| Question | Workload | Evidence & current status |
| --- | --- | --- |
| How quickly can the user see an edit? | Seed 5,000 messages in 100 conversations. Edit a draft, switch conversations and append a 100-message burst. | **Core-only verified** ([`bench_test.mbt`](../demos/chat_realtime/bench_test.mbt), `moon bench demos/chat_realtime --target native --release --no-parallelize`): `chat_5k_switch_conv` `36.76 µs ± 1.83 µs`, `chat_5k_burst_100_seq` `3.69 ms ± 6.07 µs`, `chat_5k_burst_100_batch` `1.72 ms ± 3.75 µs`, `chat_wire_selected` `8.92 µs ± 150.84 ns`, plus seq-vs-batch parity test. **Web end-to-end verified** ([`benchmarks/web-chat`](../benchmarks/web-chat/README.md), 3 fresh Chrome Headless launches, 48 samples/action): cold ready p50 `110.6 ms` (p95 `118.9 ms`), edit draft p50 `3.0 ms` / p95 `4.2 ms` / p99 `4.8 ms`, send p50 `5.4 ms` / p95 `7.3 ms` / p99 `7.5 ms`, switch conv p50 `3.3 ms` / p95 `4.9 ms` / p99 `5.0 ms`, burst +100 p50 `3.6 ms` / p95 `4.4 ms` / p99 `4.5 ms`, scroll interval p50/p95/p99 `16.7/16.7/16.8 ms`, `0` dropped frames (`>20ms`), peak JS heap `12.71 MB`. **Open:** physical-device iOS/Android runs and compositor presentation traces. |
| Does state remain correct? | Reorder replies, replace a timed request, background and reconnect, then replay a checkpoint. | **Verified** ([`chat_realtime_test.mbt`](../demos/chat_realtime/chat_realtime_test.mbt), `moon test demos/chat_realtime --target native --deny-warn`, 7/7 passed): out-of-order ACKs, `"chat.banner"` 2500ms keyed debounce replacement, background stale-frame drop and reconnect, and deterministic replay parity (`view_model()`, message count, active subscription count, banner state). |
| Can an agent diagnose and fix a regression? | Start from a clean checkout, find a broken composer state, patch it and prove the fix headlessly. | **Headless fixture verified** ([`roadmap_checks_test.mbt`](../ui/driver/roadmap_checks_test.mbt), `moon test ui/driver --target native --deny-warn`, 35/35 passed): reproduces broken composer failure (`failed_step: 2`) and proves the patched build with `audit` and multi-width `explore` (`390`/`1024`). **Open:** repeated multi-trial agent completion rate, tool-call counts and elapsed timings. |
| What can the application express? | Implement chat, a localized settings form and a modal confirmation with screen-reader support and large text. | **Headless reference verified** ([`roadmap_checks_test.mbt`](../ui/driver/roadmap_checks_test.mbt), `moon test ui/driver --target native --deny-warn`, 35/35 passed): single shared `@ui.app` combining chat, `en`/`zh-Hans` localized settings form (`TextField`, `Toggle`, `Slider`), destructive modal confirmation, `.accessibility(..., role=Header)`, `font_scale: 1.6`, `reduce_motion`, WCAG `contrast` (>= 4.5), `audit` and `explore`. **Open:** physical-device screen-reader pass and hand-authored platform-code line counts. |

Keep fixture generation outside timed sections. Publish the exact revisions,
warmup policy, sample counts, raw timings and correctness assertions alongside
each result. Record missing capabilities explicitly. Physical-device
measurements and compositor presentation timing remain open.
