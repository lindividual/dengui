# Dengui v0.8 (RC) Scale Benchmarks & FFI ASan Audit

- **Hardware / OS**: Apple Silicon `arm64`, `Darwin 27.0.0`
- **Toolchain**: `moon 0.1.20261126` / `moonc v1.0.0-rc1+3c0520448` (`--target native --release`)

## Streaming Wire, MeasuredRows & Chart Benchmarks (2026-12-16)

Release measurements on 2026-12-16 (`Darwin 27.0.0 arm64`, `moon 0.1.20261207` / `moonc v1.0.0-rc2+ca74ebe6d`, `--target native --release --no-parallelize`):

### Streaming wire encoding (`ui/bench_app_test.mbt`)

`Slice::select_with_wire` combined with `UiScreen::to_json_string` / `UiLayout::to_json_string` avoids constructing intermediate `Json` DOM trees when broadcasting step diffs:

| Workload | Mean ± σ | Range (min … max) | Runs |
| --- | :--- | :--- | :--- |
| `background_1_host` | `335.36 ns ± 1.63 ns` | `333.53 ns … 338.70 ns` | `10 × 100000` |
| `visible_1_host` | `1.73 µs ± 46.16 ns` | `1.71 µs … 1.86 µs` | `10 × 58565` |
| `background_32_host` | `335.28 ns ± 1.16 ns` | `333.79 ns … 336.96 ns` | `10 × 100000` |
| `visible_32_host` | `7.35 µs ± 44.85 ns` | `7.28 µs … 7.41 µs` | `10 × 13456` |
| `visible_32_detached` | `45.55 µs ± 84.97 ns` | `45.43 µs … 45.69 µs` | `10 × 2198` |

### Incremental `$values` slot patching (`ui/bench_app_test.mbt`)

Comparing full `UiLayout` wire emission (`Slice::select_with_wire`) against automatic `{"$values": {...}}` slot patching (`Slice::select_with_patch` + `diff_layout_patch`) on a composed slider screen (`hero`, `metric_strip`, `slider`, `text_field`) during slider updates (`moon bench --target native --release ui/bench_app_test.mbt --no-parallelize`):

| Workload | Mean ± σ | Range (min … max) | Runs | Speedup |
| --- | :--- | :--- | :--- | ---: |
| `slider_composed_full_host` | `17.85 µs ± 50.94 ns` | `17.80 µs … 17.94 µs` | `10 × 5603` | `1.00×` |
| `slider_composed_patch_host` | `3.08 µs ± 5.24 ns` | `3.07 µs … 3.09 µs` | `10 × 32444` | `5.80×` |

### Measured rows, charts, session audit & Reader live steps

| Fixture / Benchmark | Mean ± σ | Range (min … max) | Runs |
| --- | :--- | :--- | :--- |
| [MeasuredRows](../ui/measured_bench_test.mbt) `measure_10000_consecutive` | `1.10 ms ± 81.46 µs` | `1.03 ms … 1.27 ms` | `10 × 97` |
| [MeasuredRows](../ui/measured_bench_test.mbt) `seek_measured_million` | `573.12 ns ± 12.88 ns` | `557.56 ns … 596.20 ns` | `10 × 100000` |
| [Charts](../ui/chart_bench_test.mbt) `chart_monotone_256_2series` | `56.18 µs ± 449.57 ns` | `55.61 µs … 56.84 µs` | `10 × 1785` |
| [Charts](../ui/chart_bench_test.mbt) `chart_monotone_wire_256` | `224.11 µs ± 25.74 µs` | `207.90 µs … 279.72 µs` | `10 × 483` |
| [Semantic session](../ui/bench_test.mbt) `present_10` | `1.10 µs ± 2.33 ns` | `1.09 µs … 1.10 µs` | `10 × 80651` |
| [Semantic session](../ui/bench_test.mbt) `present_5000` | `595.32 µs ± 18.72 µs` | `583.57 µs … 631.98 µs` | `10 × 167` |
| [Paged rows](../ui/rows/rows_test.mbt) `lookup_last_1000000` | `2.56 µs ± 6.47 ns` | `2.55 µs … 2.57 µs` | `10 × 39207` |
| [Paged rows](../ui/rows/rows_test.mbt) `activate_and_confirm_1000000` | `9.47 µs ± 15.98 ns` | `9.45 µs … 9.50 µs` | `10 × 10537` |
| [Reading live](../demos/reading/bench_test.mbt) `40 logs, 498117 UTF-16 units, peak 12475` (`select_with_wire`) | `3.38 ms ± 402.56 µs` | `3.09 ms … 4.20 ms` | `10 × 32` |

```sh
moon bench --target native --release ui/bench_app_test.mbt --no-parallelize
moon bench --target native --release ui/measured_bench_test.mbt --no-parallelize
moon bench --target native --release ui/chart_bench_test.mbt --no-parallelize
moon bench --target native --release ui/bench_test.mbt --no-parallelize
moon bench --target native --release ui/rows/rows_test.mbt --no-parallelize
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
| Native | 10 | 1.10 µs | 0.86 µs | 5.23 µs | 0.33 µs |
| Native | 5,000 | 595.32 µs | 0.89 µs | 2.34 ms | 0.34 µs |
| JS | 10 | 0.67 µs | 0.89 µs | 5.83 µs | 0.25 µs |
| JS | 5,000 | 382.22 µs | 0.91 µs | 3.65 ms | 0.25 µs |

Use `control` when the target is known and `inspect` for discovery.
Each result averages ten timed groups. Reproduce with the following commands (`--no-parallelize`).

```sh
moon bench --target native --release ui/bench_test.mbt --no-parallelize
moon bench --target js --release ui/bench_test.mbt --no-parallelize
```

### Indexed `$dengui_input` edits

On 2026-12-16 the text edit benchmark uses unified `$dengui_input` (`kind: "text"`). Each iteration builds an `edit` command for
`月光🌙`, advances the session revision, checks the returned `$dengui_input` envelope and value,
and serializes the reply. The screen is indexed once outside the timed loop.
The measurement excludes dispatch to the core, rebuilding the screen, input
method processing, layout and rendering.

| Release target | 10 controls | 5,000 controls |
| --- | ---: | ---: |
| Native | 876.26 ± 60.74 ns | 905.69 ± 72.30 ns |
| JS | 869.89 ± 17.43 ns | 876.19 ± 2.17 ns |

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
