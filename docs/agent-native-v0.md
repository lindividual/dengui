# Agent-native debug protocol v0

Dengui's agent bridge is a development instrument for driving and inspecting a
real shell. It is newline-delimited JSON over a loopback TCP socket.

## Security and startup

The server is off unless the host process starts with `DENGUI_DEBUG_PORT`:

```sh
DENGUI_DEBUG_PORT=47123 ./dist/mac/todo-semantic
SIMCTL_CHILD_DENGUI_DEBUG_PORT=47124 xcrun simctl launch booted org.moonbit.dengui.demo
```

The socket binds only `127.0.0.1`. Anyone who can reach the port can mutate
the app, so release/distribution builds should not enable it.

Every request is one UTF-8 JSON object followed by `\n`; every response is one
JSON object followed by `\n`. Responses always include `ok` and a monotonic
process-local `command_seq`. If the request contains `request_id`, the response
echoes it unchanged; clients can use either strict per-connection ordering or
explicit correlation. Errors use:

```json
{"ok":false,"error":"missing test_id","command_seq":7}
```

## Ownership model

The socket transport never owns application logic. It marshals commands onto
the shell's owner thread:

- macOS semantic/canvas: the main thread
- iOS semantic: the MoonBit runtime thread
- iOS canvas: the main thread

MoonBit command handlers are synchronous and nonblocking. `wait_for` and
`wait_settle` are single checks inside MoonBit; the socket transport repeats
those checks until they match or time out. Waiting therefore never parks the
UI or runtime thread.

Debug input enters the same owner-thread ordering domain as real input. On
macOS both execute on main; on iOS semantic both are runtime-thread queue
commands. Semantic actions also write shell enter/exit marks into the `paint`
ordering timeline, so agents can inspect action → dirty → output pull → ack
ordering without guessing from wall-clock sleeps.

## Inspection commands

### `ping`

```json
{"cmd":"ping"}
```

Returns `{"ok":true,"pong":1}`.

### `platform`

```json
{"cmd":"platform"}
```

Returns host-owned platform facts, for example:

```json
{
  "ok": true,
  "platform": {
    "os": "macos",
    "backend": "semantic",
    "host": "swiftui-appkit",
    "viewport_width": 520,
    "viewport_height": 720,
    "scale": 2,
    "lifecycle": "active"
  }
}
```

iOS semantic hosts also report safe-area insets. Dynamic keyboard facts are a
roadmap item, not part of v0.

### `state`

```json
{"cmd":"state"}
```

Returns the app-registered model summary. This is intentionally application
policy: the framework cannot know which model fields are meaningful or safe
to expose.

### `ui_tree` / `ui_diff`

```json
{"cmd":"ui_tree"}
{"cmd":"ui_tree","test_id":"composer","depth":2}
{"cmd":"ui_diff"}
```

Returns the semantic automation projection. Nodes include `path`, `kind`,
`role`, `key`, `test_id`, `label`, `hint`, `state`, `text`, `focused`,
`events`, and `children`. The projection is backend-independent: semantic
hosts expose it directly, and native canvas shells can expose the same pure
node tree through `register_canvas_automation` (the macOS/iOS demo entries
do). Its `backend` field follows host-reported platform facts rather than
claiming that the projection itself was rasterized. Agents should address
stable `test_id`s, never screen coordinates, when a semantic target exists.

Repeated queries inside one output frame reuse a cached projection. The
cache key is the output frame sequence plus a never-reset invalidation
generation; the second component is necessary because a model can change
after one frame pull and before the next one. A query after invalidation
therefore never serves a stale tree, while repeated/scoped queries in an
unchanged frame do not re-render or re-serialize the same projection.

`ui_tree` accepts two optional scope parameters because interactive agents
should ask for the slice they need instead of paying tokens and
serialization for the whole tree on every query:

- `test_id`: project only the subtree rooted at that test id. The response
  tree is empty when the id does not exist.
- `depth`: maximum child levels to include. Nodes cut by the limit carry
  `truncated_children` with the hidden child count, so a depth cut never
  looks like a leaf.

`ui_diff` is the cheaper way to answer "what did my last action change".
Each call compares the current semantic tree against the tree the previous
`ui_diff` call saw and returns only the delta:

```json
{
  "ok": true,
  "diff": {
    "version": 1,
    "changes": [
      {"change":"modified","path":"/0/1","kind":"text-input","test_id":"composer","label":"draft","fields":{"text":["","hello"]}},
      {"change":"added","path":"/0/3","kind":"text","test_id":"","label":"new item"}
    ]
  }
}
```

Entries are `added`, `removed`, or `modified`. Sibling matching first
uses unique `test_id`s, then unique keys; anonymous or ambiguous nodes
fall back to index-wise pairing. Mid-list insertion therefore does not
rewrite every later keyed/test-id sibling as a modification. Subtree
insertions and removals are reported at the subtree root only; query that
subtree with a scoped `ui_tree` for detail. A kind replacement is a
`removed`+`added` pair, never a `modified`. Added/modified paths name the
new tree, while removed paths name the old tree. Ordering-only moves are
matched rather than rewritten as remove+add, but are not separately
reported yet. The first `ui_diff` after app start diffs against empty, so
everything reports as added; an empty `changes` array means nothing
observable changed. The baseline is per-process state: it answers
incremental questions and is not a cursor for concurrent agents.

### `layout`

```json
{"cmd":"layout","width":980,"height":680}
```

Returns the framework-computed semantic layout projection:

```json
{
  "ok": true,
  "layout": {
    "version": 1,
    "backend": "semantic",
    "coordinate_space": "logical",
    "measurement": "host_when_linked_or_stub_in_headless_tests",
    "viewport": {"width": 980, "height": 680},
    "tree": [
      {
        "path": "/0",
        "kind": "row",
        "test_id": "reminder.root",
        "x": 0,
        "y": 0,
        "w": 980,
        "h": 680,
        "children": []
      }
    ]
  }
}
```

This is **framework/estimated geometry**, not proof of native SwiftUI/UIKit
geometry. The semantic backend asks native controls to perform their own real
layout; `layout` runs dengui's shared pure layout engine over the same semantic
tree so agents can reason about ordering, approximate bounds, overflow, and
source-mapped structure. Hosts linked with CoreText measurement use platform
text metrics; headless native tests use the weak monospace measurement stub.
Use it as a useful approximation and debugging aid, not as pixel truth.

### `native_layout`

```json
{"cmd":"native_layout","request_id":"geom-1"}
```

On Apple semantic hosts, returns real SwiftUI-measured frames for nodes that
carry stable `test_id`s:

```json
{
  "ok": true,
  "native_layout": {
    "coordinate_space": "root_view_logical_points",
    "revision": 3,
    "staleness": "possible_until_preference_flush_tracked",
    "frames": [
      {"test_id":"reminder.item.1.toggle","x":262,"y":99,"w":22,"h":22}
    ]
  },
  "command_seq": 8,
  "request_id": "geom-1"
}
```

This is closer to platform truth than `layout`, but it is intentionally scoped
to test ids instead of every internal view. SwiftUI produces these frames
asynchronously through a preference flush. Apple semantic hosts report each
completed flush back into MoonBit (`deng_geometry_flush`), tagging it with
the output sequence it belongs to, so geometry freshness is part of
`wait_settle` ordering: settle does not report true until the native layout
pass for the latest pulled output has flushed. The response carries
`output_seq` (the output commit these frames belong to) and `view_revision`
(the SwiftUI mirror revision) alongside the monotonically increasing
preference `revision`.

Canvas hosts do not need this command: their framework layout is already the
geometry used for raster hit-testing and painting.

### `frame` / `frame_pull` (canvas)

```json
{"cmd":"frame"}
{"cmd":"frame_pull","width":520,"height":720}
```

`frame` observes the current canvas display list at the last known size
without consuming dirty state. `frame_pull` renders and consumes dirty state
like a real shell pull.

### `perf` / `paint` / `paint_reset` (output pipeline diagnostics)

```json
{"cmd":"perf"}
{"cmd":"paint"}
{"cmd":"paint_reset"}
```

`perf` is the low-token performance interface agents should poll first. It
contains no raw event tail; it reports counters plus derived frame health:

```json
{
  "ok": true,
  "perf": {
    "counters": {
      "invalidationRequests": 3,
      "dirtyMarks": 2,
      "framePulls": 2,
      "drawAcks": 2,
      "pendingOutputs": 0,
      "dirty": false
    },
    "performance": {
      "frame_pull_duration": {"count": 2, "mean_ms": 1.8, "p50_ms": 1.7, "p95_ms": 2.1, "max_ms": 2.1},
      "output_ack_latency": {"count": 2, "mean_ms": 4.2, "p50_ms": 4.0, "p95_ms": 4.8, "max_ms": 4.8},
      "empty_output_pulls": 0,
      "payload_bytes": {"last": 1024, "max": 2048},
      "output_items": {"last": 12, "max": 20},
      "last_frame": {"seq": 9, "pull_duration_ms": 1.7, "ack_latency_ms": 4.0, "payload_bytes": 1024, "output_items": 12}
    }
  }
}
```

`frame_pull_duration` measures framework output production, including wire
serialization. `output_ack_latency` measures pull-begin to the first backend
acknowledgement for that output commit, so it includes host scheduling plus
apply/draw time as observed by the backend. `output_items` means canvas draw commands on canvas
hosts and semantic ops on semantic hosts. Payload sizes are UTF-8 bytes.

`paint` returns the same counters/summary plus the bounded raw event timeline.
Events carry both `t` (epoch milliseconds, compatibility) and `t_ns`
(monotonic nanoseconds, measurement). Use `paint` when ordering is unclear;
prefer `perf` for routine latency/regression checks because it is much smaller.
`paint_reset` clears counters and history without resetting live output
sequence correlation.

## Agent performance workflow

Use two complementary measurements before optimizing:

```sh
# Pure core pipeline: tree/layout/display-list/reconcile/serialization.
./scripts/bench-core.sh --rows 1000 --iterations 25 --inner 3

# Size-scaling report with raw JSONL and a machine-readable summary.
moon run -q --target native scripts/cmd/bench_core_report --rows 100 500 1000 2000

# Regression check against a saved baseline summary (exit 1 on regression).
moon run -q --target native scripts/cmd/bench_compare dist/bench/baseline-summary.json \
  dist/bench/core-<stamp>-summary.json

# Real host path through the agent bridge. Non-burst mode waits for
# settle after every intent; burst mode verifies invalidation coalescing.
moon run -q --target native scripts/cmd/agent_perf mac-canvas todo --actions 20
moon run -q --target native scripts/cmd/agent_perf mac-semantic todo --actions 20
moon run -q --target native scripts/cmd/agent_perf mac-canvas todo --actions 100 --burst
moon run -q --target native scripts/cmd/agent_perf android-compose todo --actions 20

# Real Android scroll-stream frequency, output cost, and gfxinfo frame health.
# Requires the virtualprobe APK and a running emulator.
moon run -q --target native scripts/cmd/scroll_probe --swipes 2
```

The GitHub Actions native gate uses the same two core benchmark commands in CI:
it benchmarks the PR/merge result and its comparison base on the same runner,
then fails if any benchmark regresses beyond a coarse 2.0x threshold. This is
not a stable absolute-performance dashboard; it is a regression tripwire that
avoids depending on fixed runner hardware.

`scripts/cmd/agent_perf` prints one JSON object and can append it to a JSONL file with
`--out`. The current macOS host build scripts link debug MoonBit artifacts, so
treat host numbers as end-to-end/ordering evidence rather than release-quality
absolute performance; `bench-core.sh` itself runs a release native build. The
important distinction is:

- `frame_pull_duration`: framework-side output production cost
- `output_ack_latency`: pull-begin to backend ack, including host scheduling
  and apply/draw time; it is not compositor presentation proof
- `invalidationRequests` vs `dirtyMarks` vs `framePulls`: invalidation
  coalescing and wasted-pull behavior
- `payload_bytes` and `output_items`: wire size and command/op fan-out
- Android scroll decisions additionally need platform frame health (`gfxinfo`
  jank/deadline counters in `scroll_probe`); ack latency alone includes input
  queue ordering and is not proof of a user-visible bottleneck

### `screenshot`

```json
{"cmd":"screenshot","path":"/tmp/reminder.png","request_id":"shot-1"}
```

The host captures its current top-level view and writes a PNG. `path` is
optional; omitting it writes a temporary `dengui-capture.png`. The response is
a normal ordered debug response because native-mirror hosts translate capture
into a host fact and send that fact back through the MoonBit command channel:

```json
{
  "ok": true,
  "capture": {
    "path": "/tmp/reminder.png",
    "width": 980,
    "height": 680,
    "scale": 2,
    "kind": "view",
    "presentation": "not_compositor_proof"
  },
  "command_seq": 9,
  "request_id": "shot-1"
}
```

`kind:"view"` is deliberate. This is a truthful host view capture, suitable for
visual iteration, but it is not window-chrome capture and not proof that the
compositor presented a particular frame. If no capturable view exists or PNG
encoding/writing fails, the response is `ok:false` with a host error.

macOS hosts accept `DENGUI_WIDTH` / `DENGUI_HEIGHT` at startup so agents can
choose a deterministic logical window size for visual iteration.

## Input commands

### Semantic intent

```json
{"cmd":"ui_tap","test_id":"todo.composer.add"}
{"cmd":"ui_input","test_id":"todo.composer.input","text":"write the roadmap"}
{"cmd":"ui_submit","test_id":"todo.composer.input"}
{"cmd":"ui_hover","test_id":"todo.composer.add","hovered":true}
{"cmd":"ui_scroll","test_id":"chat.messages","offset":120}
```

These resolve `test_id + event` against the current pure semantic tree and
dispatch the resulting typed app message. They do not hit-test native pixels.
That is deliberate: automation expresses intent and remains valid across
layout, localization, platform, and backend changes.

Current event mapping:

| command | semantic event | payload |
|---|---|---|
| `ui_tap` | `click` | none |
| `ui_input` | `input` | `text` |
| `ui_submit` | `submit` | none |
| `ui_hover` | `hover` | optional `hovered` bool, default true |
| `ui_scroll` | `scroll` | required numeric `offset` |

### Canvas input

```json
{"cmd":"input","text":"abc"}
{"cmd":"submit"}
{"cmd":"key","key":"escape"}
{"cmd":"tap","x":100,"y":200}
{"cmd":"wheel","x":100,"y":200,"dx":0,"dy":-40}
```

`dx`/`dy` are independent logical wheel deltas. The dominant delta chooses
scroll-axis ownership; omitting either field means zero.

```{"cmd":"input_focused"}
```

These are the canvas backend's lower-level input commands. Coordinates are
available because canvas is a raster backend, but semantic commands are
preferred whenever the widget exposes them.

## Waiting

### `settle`

```json
{"cmd":"settle"}
```

Performs one nonblocking settle check:

```json
{
  "ok": true,
  "settled": false,
  "dirty": false,
  "pending_output": 1,
  "scope": "dirty_plus_output_ack",
  "presentation": "not_tracked",
  "native_animation": "not_tracked",
  "effects": "not_tracked",
  "output": {
    "seq": 4,
    "pulled": 3,
    "acknowledged": 2,
    "duplicate_acknowledged": 0,
    "unknown_acknowledged": 0,
    "pending": 1,
    "pending_outputs": [{"seq": 4, "age_ms": 18}]
  }
}
```

Settle v1 means exactly what its `scope` field says. On every host the
baseline is `dirty_plus_output_ack`:

1. the app model/tree is not dirty;
2. every real output pull has been acknowledged by its backend.

Apple and Android Compose semantic hosts extend the scope to
`dirty_plus_output_ack_plus_native_geometry`, adding:

3. the native layout flush for the latest output commit has completed
   (SwiftUI preferences on Apple, Compose `onGloballyPositioned` on Android),
   so `native_layout` frames are fresh when settle is true.

The `native_geometry` field of the settle response reports `tracked`,
`latest_output_seq`, `flushed_output_seq` and the geometry `revision`, so a
caller can see exactly which output commit the native geometry belongs to.
Canvas and headless hosts do not track native geometry (their framework
layout already is the raster truth), so their scope stays at the baseline.

Canvas frames and semantic op batches share one process-wide output `seq`.
Acknowledgements carry a truthful stage: current Apple and Android semantic
hosts report `mirror_applied`; current Apple canvas hosts report
`raster_draw`. The stage `presented` exists in the protocol for a host that
can prove compositor presentation, but current hosts do not claim it. Neither `mirror_applied` nor
`raster_draw` means compositor presentation is visible, native animation has
finished, or application effects are quiescent; those remain explicit
`not_tracked` fields rather than implied facts. `output.last_ack_stage`
reports the most recent acknowledged stage.

Observation is side-effect-free: `frame` renders with `seq:0` and does not
consume dirty state. `frame_pull` is a real pull: it consumes dirty state and
creates a pending output commit that must later be acknowledged.

### `wait_settle`

```json
{"cmd":"wait_settle","timeout_ms":1500}
```

The transport polls `settle` every 20 ms until it returns `settled:true` or
the timeout expires. `interval_ms` may override the polling interval.

### `wait_for`

```json
{"cmd":"wait_for","test_id":"todo.item.4.toggle","timeout_ms":1500}
```

Optional matchers:

```json
{
  "cmd":"wait_for",
  "test_id":"todo.composer.input",
  "text":"partial text",
  "state":"busy",
  "focused":true,
  "timeout_ms":1500
}
```

`text` is a substring match against the node's semantic text. The final
timeout response preserves the last nonmatching result and adds
`timeout:true` plus `elapsed_ms`.

## Trace v0

```json
{"cmd":"trace_start"}
{"cmd":"ui_input","test_id":"todo.composer.input","text":"hello"}
{"cmd":"trace_stop"}
{"cmd":"trace_replay"}
```

Trace v1 records audit entries for input commands: original request,
process `command_seq`, command name, and boolean dispatch outcome. Replay is
intentionally narrower than recording: only semantic intent (`ui_tap`,
`ui_input`, `ui_submit`, `ui_hover`, `ui_scroll`, `ui_viewport`) is replayed. Raw canvas coordinate/key/text commands
are preserved for audit but skipped, because coordinate replay is not stable
across layout, viewport, or backend changes. The response is explicit:

```json
{"ok":true,"mode":"semantic_intent_only","replayed":2,"failed":0,"skipped":1}
```

`trace_replay` normally uses the in-memory capture. For a persistent
regression substrate it also accepts an explicit `events` array, so a MoonBit
command can save a capture once and replay exactly those semantic intents in a
later process without requiring filesystem access inside the synchronous
shell. `scripts/cmd/trace_tool` implements the file boundary: `capture` writes
`dengui-trace-v1`, `check` validates a fixture offline, `replay` sends the
saved events to a running app, and `replay-headless` mounts the fixture's app
in-process behind the semantic shell and replays it through the same
`trace_replay` command.

`fixtures/traces/virtualprobe-web-dom-real-input.trace.json` is the v0.2
end-to-end evidence fixture. Its `capture` object records a real headless
Chromium input session: CDP pointer/wheel input entered the production DOM
event path, capture-only listeners observed the resulting viewport, hover,
wheel, and scroll events, the live model/DOM state was cross-checked, and the
observed DOM semantics were translated into `ui_viewport`, `ui_hover`, and
`ui_scroll` intents. The raw wheel event remains audit-only. CI recaptures
this chain in a fresh browser with `node scripts/trace-web-evidence.mjs run`
and validates both the persistent fixture and the fresh capture with
`trace_tool check` plus `trace_tool replay-headless`; replay must dispatch
every semantic intent, skip raw input, and match `headless_expect_state`.
Fixture provenance and recapture instructions live in `docs/traces/README.md`.

`fixtures/traces/virtualprobe-viewport-scroll.trace.json` is an older
unprovenanced fixture. It remains useful as a format/headless replay
regression, but it is not evidence of real input capture. That headless
expectation is separate from `expect_state` because no host facts overwrite
the injected intents there. Optional `expect_state` exact matches are
supported by the tool, but use them only when host facts cannot overwrite the
injected intent; they are not a deterministic virtual clock.

This is still not a deterministic virtual-clock trace: effects, timers,
platform facts, frame clocks, and presentation are future runtime work.

## Demo test ids

Current stable demo ids include:

- todo: `todo.composer.input`, `todo.composer.add`, `todo.filter.all`,
  `todo.filter.active`, `todo.filter.done`, `todo.item.<id>.toggle`,
  `todo.item.<id>.delete`, `todo.items`
- chat: `chat.composer.input`, `chat.composer.send`, `chat.messages`
- virtualprobe: `probe.status`, `probe.hover`, `probe.list`
- reminder: `reminder.sidebar.today`, `reminder.sidebar.scheduled`,
  `reminder.sidebar.all`, `reminder.sidebar.flagged`,
  `reminder.sidebar.list.<name>`, `reminder.composer.input`,
  `reminder.composer.add`, `reminder.item.<id>.toggle`,
  `reminder.item.<id>.flag`, `reminder.item.<id>.title`,
  `reminder.items`

Treat these as automation contracts. Rename them only deliberately.
