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

### `ui_tree`

```json
{"cmd":"ui_tree"}
```

Returns the semantic automation projection. Nodes include `path`, `kind`,
`role`, `key`, `test_id`, `label`, `hint`, `state`, `text`, `focused`,
`events`, and `children`. Agents should address stable `test_id`s, never
screen coordinates, when a semantic target exists.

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

### `paint` / `paint_reset` (canvas diagnostics)

Returns or resets the canvas paint probe counters.

### `screenshot`

```json
{"cmd":"screenshot","path":"/tmp/reminder.png","request_id":"shot-1"}
```

The host captures its current top-level view and writes a PNG. `path` is
optional; omitting it writes a temporary `dengui-capture.png`. The response is
a normal ordered debug response because Apple hosts translate capture into a
host fact and send that fact back through the MoonBit command channel:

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

### Canvas input

```json
{"cmd":"input","text":"abc"}
{"cmd":"submit"}
{"cmd":"key","key":"escape"}
{"cmd":"tap","x":100,"y":200}
{"cmd":"wheel","x":100,"y":200,"dy":-40}
{"cmd":"input_focused"}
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

Apple semantic hosts extend the scope to
`dirty_plus_output_ack_plus_native_geometry`, adding:

3. the SwiftUI layout preference flush for the latest output commit has
   completed, so `native_layout` frames are fresh when settle is true.

The `native_geometry` field of the settle response reports `tracked`,
`latest_output_seq`, `flushed_output_seq` and the geometry `revision`, so a
caller can see exactly which output commit the native geometry belongs to.
Canvas and headless hosts do not track native geometry (their framework
layout already is the raster truth), so their scope stays at the baseline.

Canvas frames and semantic op batches share one process-wide output `seq`.
Acknowledgements carry a truthful stage: current Apple semantic hosts report
`mirror_applied`; current Apple canvas hosts report `raster_draw`. The stage
`presented` exists in the protocol for a host that can prove compositor
presentation, but current hosts do not claim it. Neither `mirror_applied` nor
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
`ui_input`, `ui_submit`) is replayed. Raw canvas coordinate/key/text commands
are preserved for audit but skipped, because coordinate replay is not stable
across layout, viewport, or backend changes. The response is explicit:

```json
{"ok":true,"mode":"semantic_intent_only","replayed":2,"skipped":1}
```

This is still not a deterministic virtual-clock trace: effects, timers,
platform facts, frame clocks, and presentation are future runtime work.

## Demo test ids

Current stable demo ids include:

- todo: `todo.composer.input`, `todo.composer.add`, `todo.filter.all`,
  `todo.filter.active`, `todo.filter.done`, `todo.item.<id>.toggle`,
  `todo.item.<id>.delete`
- chat: `chat.composer.input`, `chat.composer.send`
- reminder: `reminder.sidebar.today`, `reminder.sidebar.scheduled`,
  `reminder.sidebar.all`, `reminder.sidebar.flagged`,
  `reminder.sidebar.list.<name>`, `reminder.composer.input`,
  `reminder.composer.add`, `reminder.item.<id>.toggle`,
  `reminder.item.<id>.flag`, `reminder.item.<id>.title`

Treat these as automation contracts. Rename them only deliberately.
