# Dengui v0.8 (RC) Scale Benchmarks & FFI ASan Audit

- **Hardware / OS**: Apple Silicon `arm64`, `Darwin 27.0.0`
- **Toolchain**: `moon 0.1.20261126` / `moonc v1.0.0-rc1+3c0520448` (`--target native --release`)

## 1. Core Scale Benchmarks (`moon bench --target native --release core`)

Measured from [bench_test.mbt](file:///Users/haolin/Documents/dengui/core/bench_test.mbt) and [bench_scale_test.mbt](file:///Users/haolin/Documents/dengui/core/bench_scale_test.mbt):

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
