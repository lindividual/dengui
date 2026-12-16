# Dengui v0.8 (RC) Scale Benchmarks & FFI ASan Audit

- **Hardware / OS**: Apple Silicon `arm64`, `Darwin 27.0.0`
- **Toolchain**: `moon 0.1.20261126` / `moonc v1.0.0-rc1+3c0520448` (`--target native --release`)

## Streaming Wire, MeasuredRows & Chart Benchmarks (2026-12-16)

Release measurements on 2026-12-16 (`Darwin 27.0.0 arm64`, `moon 0.1.20261207` / `moonc v1.0.0-rc2+ca74ebe6d`, `--target native --release --no-parallelize`):

### Streaming wire encoding (`ui/bench_app_test.mbt`)

`Slice::select_with_wire` combined with `UiScreen::to_json_string` / `UiLayout::to_json_string` avoids constructing intermediate `Json` DOM trees when broadcasting step diffs:

| Workload | Mean ± σ | Range (min … max) | Runs |
| --- | :--- | :--- | :--- |
| `background_1_host` | `358.07 ns ± 2.15 ns` | `355.15 ns … 360.91 ns` | `10 × 100000` |
| `visible_1_host` | `1.79 µs ± 14.61 ns` | `1.78 µs … 1.83 µs` | `10 × 55712` |
| `background_32_host` | `359.22 ns ± 13.80 ns` | `351.78 ns … 398.05 ns` | `10 × 100000` |
| `visible_32_host` | `6.78 µs ± 14.83 ns` | `6.76 µs … 6.81 µs` | `10 × 14808` |
| `visible_32_detached` | `37.03 µs ± 138.36 ns` | `36.80 µs … 37.21 µs` | `10 × 2702` |

### Measured rows, charts, session audit & Reader live steps

| Fixture / Benchmark | Mean ± σ | Range (min … max) | Runs |
| --- | :--- | :--- | :--- |
| [MeasuredRows](../ui/measured_bench_test.mbt) `measure_10000_consecutive` | `896.38 µs ± 2.49 µs` | `892.20 µs … 899.49 µs` | `10 × 113` |
| [MeasuredRows](../ui/measured_bench_test.mbt) `seek_measured_million` | `571.44 ns ± 27.10 ns` | `559.56 ns … 646.53 ns` | `10 × 100000` |
| [Charts](../ui/chart_bench_test.mbt) `chart_monotone_256_2series` | `55.89 µs ± 131.36 ns` | `55.71 µs … 56.11 µs` | `10 × 1792` |
| [Charts](../ui/chart_bench_test.mbt) `chart_monotone_wire_256` | `215.70 µs ± 10.78 µs` | `210.61 µs … 245.57 µs` | `10 × 360` |
| [Semantic session](../ui/bench_test.mbt) `present_10` | `1.10 µs ± 31.05 ns` | `1.07 µs … 1.15 µs` | `10 × 86615` |
| [Semantic session](../ui/bench_test.mbt) `present_5000` | `610.19 µs ± 4.34 µs` | `606.15 µs … 618.91 µs` | `10 × 163` |
| [Reading live](../demos/reading/bench_test.mbt) `40 logs, 238116 UTF-16 units, peak 5971` (`select_with_wire`) | `1.36 ms ± 2.96 µs` | `1.36 ms … 1.36 ms` | `10 × 74` |

```sh
moon bench --target native --release ui/bench_app_test.mbt --no-parallelize
moon bench --target native --release ui/measured_bench_test.mbt --no-parallelize
moon bench --target native --release ui/chart_bench_test.mbt --no-parallelize
moon bench --target native --release ui/bench_test.mbt --no-parallelize
moon bench --target native --release demos/reading/bench_test.mbt --no-parallelize
```

## Semantic session lookup

Release means on 2026-12-12, Darwin 27 arm64, Node 24.21.0 for JS.
The [fixture](../ui/bench_test.mbt) constructs one section of uniquely named buttons.
Presentation includes validation and indexing. Both reads include JSON output
serialization. The single read targets the last button. Full inspection includes
every visible button. Activation includes building the command and checking that
it returned an event. It excludes the reducer, transport, layout and rendering.

| Target | Buttons | Present | Read one | Read all | Activate last |
| --- | ---: | ---: | ---: | ---: | ---: |
| Native | 10 | 0.89 µs | 0.91 µs | 5.61 µs | 0.32 µs |
| Native | 5,000 | 472.91 µs | 0.91 µs | 2.55 ms | 0.32 µs |
| JS | 10 | 0.69 µs | 0.96 µs | 6.24 µs | 0.28 µs |
| JS | 5,000 | 368.06 µs | 0.97 µs | 3.74 ms | 0.29 µs |

Use `control` when the target is known and `inspect` for discovery.
Each result averages ten timed groups. Reproduce with the following commands.

```sh
moon bench --target native --release ui
moon bench --target js --release ui
```

### Indexed text edits

On 2026-12-13 an additional case replaced the last button with a [controlled
field](../ui/README.mbt.md). Each iteration builds an `edit` command for
`月光🌙`, advances the session revision, checks the returned field and value,
and serializes the reply. The screen is indexed once outside the timed loop.
The measurement excludes dispatch to the core, rebuilding the screen, input
method processing, layout and rendering.

| Release target | 10 controls | 5,000 controls |
| --- | ---: | ---: |
| Native | 805.91 ± 4.89 ns | 827.97 ± 4.99 ns |
| JS | 870.97 ± 22.60 ns | 878.15 ± 12.59 ns |

Values are mean and standard deviation over ten groups of 100,000 iterations
on Darwin 27 arm64 with Moon 0.1.20261207, moonc v1.0.0-rc2+ca74ebe6d and
Node 24.21.0. Run the commands above with `ui/bench_test.mbt` as the path.

## Incremental slice comparison

Paired release runs on 2026-12-12, Darwin 27 arm64. Each pair compares the eager
and dependency-tracked paths in the same executable. Both dispatch a typed draft
edit and serialize the v2 step. There are 5,000 messages with 50 in the active
conversation. Each value is the mean of ten timed groups. The ratio divides
eager time by selected time.

| Workload | Target | Eager | Selected | Ratio |
| --- | --- | ---: | ---: | ---: |
| [Compact root, 100 conversations](../core/bench_scale_test.mbt) | Native | 14.39 µs | 1.78 µs | 8.08× |
| Compact root, 100 conversations | JS | 25.47 µs | 2.05 µs | 12.42× |
| [Chat demo, full root](../demos/chat_realtime/bench_test.mbt) | Native | 46.09 µs | 8.64 µs | 5.33× |
| Chat demo, full root | JS | 113.46 µs | 15.09 µs | 7.52× |

The compact root contains counts and draft metadata. The chat demo still sends
the entire active thread inside the changed ViewModel. Both avoid scanning the
message history on each keystroke. Tests compare decoded step objects, including
the delta and revision, after edits and conversation switches. These timings
exclude input decoding, foreign calls, host JSON parsing, layout and painting.
They measure two dengui implementations on this machine.

```sh
moon bench --target native --release core/bench_scale_test.mbt --no-parallelize
moon bench --target js --release core/bench_scale_test.mbt --no-parallelize
moon bench --target native --release demos/chat_realtime --no-parallelize
moon bench --target js --release demos/chat_realtime --no-parallelize
```

The historical append benchmark below grew its message array during sampling
and reused it for switching. The replacement `scale_5k_start_append_1_msg`
starts each sample from the same immutable seed and includes Core creation
and snapshot. Switching now has an independent 5,000-message fixture. Measure
both anew before making comparisons.

## 1. Core Scale Benchmarks (`moon bench --target native --release core`)

Measured from [bench_test.mbt](../core/bench_test.mbt) and [bench_scale_test.mbt](../core/bench_scale_test.mbt):

### 200-Item List Benchmarks
| Benchmark | Mean ± σ | Range (min … max) | Runs |
| :--- | :--- | :--- | :--- |
| `sequential_100` (100 sequential `dispatch` calls) | `820.91 µs ± 10.34 µs` | `813.41 µs … 844.75 µs` | `10 × 124` |
| `batch_100` (100 events via `dispatch_batch`) | `68.28 µs ± 114.83 ns` | `68.09 µs … 68.48 µs` | `10 × 1463` |
| `slice_toast_delta` (single-slice delta + wire JSON) | `9.41 µs ± 369.01 ns` | `9.23 µs … 10.34 µs` | `10 × 10824` |
| `noop_wire_omits_vm` (no-op omitting `view_model`) | `7.30 µs ± 9.11 ns` | `7.29 µs … 7.31 µs` | `10 × 13690` |
| `debounce_100` (100 keyed debounce replacements) | `275.94 µs ± 9.68 µs` | `269.67 µs … 299.32 µs` | `10 × 371` |

### 5,000-Message Chat + 100-Conversation Inbox Benchmarks
| Benchmark | Mean ± σ | Range (min … max) | Runs |
| :--- | :--- | :--- | :--- |
| `scale_5k_composer_slice` (composer draft edit + slice delta wire) | `14.26 µs ± 18.74 ns` | `14.23 µs … 14.29 µs` | `10 × 7029` |
| `scale_100_switch_conv` (switch active conversation + wire) | `35.30 µs ± 287.48 ns` | `35.01 µs … 35.82 µs` | `10 × 2837` |
| `scale_5k_append_1_msg` (append message + slice diff) | `684.90 µs ± 174.33 µs` | `435.42 µs … 925.82 µs` | `10 × 347` |
| `scale_5k_seq_100_sync` (100 sequential sync messages) | `2.36 ms ± 5.64 µs` | `2.35 ms … 2.37 ms` | `10 × 43` |
| `scale_5k_batch_100_sync` (100 sync messages via `dispatch_batch`) | `969.78 µs ± 24.48 µs` | `956.35 µs … 1.02 ms` | `10 × 105` |

## 2. C-FFI UTF-16 & AddressSanitizer Audit (`./scripts/verify_ffi_asan.sh`)

- **Workload**: 2,500 iterations × 7 UTF-16 FFI operations = **17,500 ABI calls** (`deng_dispatch` ASCII, CJK + emoji surrogate pairs, batch arrays, invalid JSON errors, stale `deng_resolve`, alternating `deng_set_env`, and `deng_debug` diffs) compiled with `-fsanitize=address`.
- **Result**: `ffi asan audit ok: 17500 calls across 2500 iterations, rss_start_kb=17056 rss_end_kb=21056 delta_kb=4000` (exit 0, 0 ASan findings).
