# Testing and debugging with agents

| Interface | When to use it | Revision |
| --- | --- | --- |
| [`dengui inspect`](./projects.md#inspect-or-replay-a-flow) | Run a batch or an interactive session without a display. Simulate time and host replies. | UI revision |
| [`UiSession` or a Web mount](./semantic-ui.md#headless-and-web-commands) | Inspect controls, activate a row or follow a confirmation flow. | UI revision |
| [Core debug commands](#commands) | Examine slices, resolve effects, record and replay traces. | Core revision |

A modal or confirmation can change the UI revision without a reducer
update. Always read the revision from the interface you are using.

## Headless checks

The headless driver supports executable checks on a command's response.
For example, from the SDK checkout, after building the native CLI, this
checks both the breakpoint and the effect of increased text size.

```sh
"$DENGUI" inspect --source demos/gui_bench/catalog/catalog.mbt --commands '[
  {"cmd":"layout","width":772,"expect":{"groups":[{"columns":2}]}},
  {"cmd":"layout","width":772,"font_scale":1.2,"expect":{"groups":[{"columns":1}]}}
]'
```

A failed expectation stops the replay. Read `failed_step` and the last
step's `mismatch` path. The diagnostic omits the expected and actual field
values. A successful explicit `control` read can still include a text value.
See the [driver contract](../ui/driver/README.mbt.md).

For a [generated UI project](./projects.md), run `dengui inspect --width 390`
from its directory. This starts a fresh MoonBit core locally and reports
the layout, the first 20 items and reachable controls as JSON. Replay a JSON
array of guarded UI commands with `dengui inspect --script steps.json`.
The [headless driver](../ui/driver/README.mbt.md) dispatches events and
can supply results to real pending callbacks. Host services stay inactive.

For interactive agents use `dengui inspect --stdio` and request
`{"cmd":"actions"}`. The session supplies a bounded page of revision-checked
commands, including explicit confirmation choices. See [action discovery](./projects.md#discover-available-actions)
for field templates and paged row addressing.

### Simulating a service

Run the [network fixture](../ui/driver/fixtures/network/network.mbt)
offline. The [script](../ui/driver/fixtures/network/network.steps.json)
checks the subscription, delivers offline and online states and then
stops it through a visible button.

```sh
"$DENGUI" inspect --source ui/driver/fixtures/network/network.mbt \
  --script ui/driver/fixtures/network/network.steps.json
```

- `{"cmd":"requests","offset":0,"limit":20}` lists active operations by
  ascending ID. Optional `"type"` (`"effect"` or `"subscription"`) and
  `"kind"` filter the stream before pagination; `"next_offset"` continues
  the page. Each item has `type`, `kind`, `id`, and safe disambiguation
  metadata when present (`timeout_id`, `parent_id`, `ms` for timers/intervals,
  and whitelisted HTTP `method` for HTTP requests). Request bodies, URLs,
  headers, SQL and subscription keys remain omitted. Use generic kinds in your app.
- `{"cmd":"explore"}` performs a read-only bounded BFS from the current state
  (`max_states` 1–100, `max_depth` 0–12, optional `widths`, `include_rows`,
  `include_destructive`, `contrast`) and checks contrast, database audit
  conflicts, and multi-width layout columns without mutating the live session.
- Pass `strings` to `Driver::new` / `Driver::run` (or `--strings path/to/strings.json`
  to `dengui inspect`) to enrich `UiText::Key` nodes with resolved `"text"` in the
  active locale while keeping `"kind"` and `"key"` intact.
- `{"cmd":"resolve","rev":"current","id":1,"kind":"network","result":{"online":false}}`
  invokes the matching result handler and applies its UI update. Supply
  the numeric revision when driving an interactive session. Use synthetic
  data since the application may show the result or record it in a trace.
- A one-shot reply consumes the ID. For a timed effect, resolving the timer
  also cancels the original operation and vice versa. A stream can receive
  multiple replies until stopped or replaced. The driver rejects a stale
  revision, wrong kind or inactive ID before invoking any callback.

The same test can run against Android's default network callback.
On an **online, disposable emulator** with airplane mode off and
`ANDROID_SERIAL` set, the following probe toggles its airplane mode, checks
loss and recovery, taps Stop watching, verifies the stopped state and
restores airplane mode on exit.

```sh
"$DENGUI" build android --source ui/driver/fixtures/network/network.mbt
"$ANDROID_HOME/platform-tools/adb" -s "$ANDROID_SERIAL" install -r \
  dist/org.dengui.preview.pnetwork/android/org.dengui.preview.pnetwork.apk
moon run hosts/android/test-reading.mbtx network
```

### Layout and motion

To check adaptive layout without a simulator, pass
`{"cmd":"layout","width":1024,"font_scale":1.5,"reduce_motion":true}`
to a session after `present_layout` or `present_json`. Inspect the returned
`groups` for section order, column counts and motion durations. This read
leaves the UI revision unchanged. It predicts the shared layout rules without
measuring text, native controls or actual pixels.

Add `"elapsed_ms":110` for the [predicted frame](./semantic-ui.md#inspecting-a-motion-frame)
of each group's reveal, including progress, opacity, vertical offset and scale.
Use `"since_previous_ms":100` alongside it to model a repeated value change.
The interval is specific to the value being tested. An unrelated screen
update leaves that value's animation alone.

### Virtual time

The inspection driver starts at zero. Timer effects and interval
subscriptions move only on an explicit `advance` or `resolve`. A clock
step uses the actual reducer and processes each resulting screen in order.
The [countdown](../ui/driver/fixtures/timing/timing.mbt) restarts at
1,250 ms. Its [test](../ui/driver/fixtures/timing/timing.steps.json)
crosses the cancelled deadline at 3,000 ms and finishes at 4,250 ms.

```sh
T=ui/driver/fixtures/timing/timing
"$DENGUI" inspect --source "$T.mbt" --script "$T.steps.json"
```

| Command | Meaning |
| --- | --- |
| `{"cmd":"clock"}` | Read `now_ms`, the absolute `next_ms` or null and the number of `scheduled` callbacks. Each recurring interval occupies one slot. |
| `{"cmd":"advance","rev":3,"from_ms":0,"ms":1250}` | Move forward 1,250 ms and return the updated clock, UI revision and `fired` count. Use the latest revision. The optional `from_ms` rejects a duplicate time step even when the screen stayed the same. |
| `{"cmd":"audit","expect":{"passed":true,"settled":true}}` | Check for database operations overlapping a schema migration and for pending one-shot effects. Add `"active_subscriptions":0` to the expectation if all streams should have stopped too. |

Timers with the same deadline fire by ascending request ID. An interval
starts with tick 1 after the first period (minimum 10 ms). Replacing the
subscription resets its cadence. Manually delivering a subscription event
does not move the clock. Resolving a timer consumes it immediately.
No command alters `Environment.now_ms` or waits for elapsed wall time.

Each `advance` accepts integer `ms` from 0 through 2,147,483,647.
`max_steps` defaults to 1,000 callbacks and accepts 1 through 10,000.
Exhausting the budget leaves earlier callbacks applied, returns `ok:false`
and stops at the last delivered time. Inspect `next_ms` before resuming.
An advance of zero drains work already due, including zero-delay timers.

`audit` stores the first 32 conflicts plus a running count for the session.
`passed` stays false after a conflict even if `settled` later becomes true.
Each record has the core revision, migration and operation IDs and operation
kind. A new `db.migrate` conflicts with tracked `db.query`, `db.exec` and
`db.batch` work already in progress, and the reverse order is also checked.
Operations without completion handlers can be checked only in the step
that emits them. Chain work with `Effect::then_effect` when it depends on
the migration. The clock and audit commands are local to the inspection
driver and require no debug server.

### Cold restart

Each `dengui inspect` process has its own in-memory store. Storage
requests wait for a command, just like timers. No device or user files
are accessed by these commands.

| Command | Result |
| --- | --- |
| `{"cmd":"flush_storage","rev":3}` | Apply queued `storage.get`, `storage.set` and `storage.remove` effects in request order. The response includes `processed` and the current UI revision. |
| `{"cmd":"restart","rev":4}` | Launch a fresh core at the same viewport and locale. Use the new revision and flush its initial read to finish restoration. |

`flush_storage` includes untracked writes and removals. The command
leaves other effects alone. `max_steps` accepts 1 through 10,000 and
defaults to 1,000. On exhaustion, earlier operations remain committed
and another flush resumes delivery. A session which exceeds 10,000
outstanding storage operations needs a restart. Use `resolve` to inject
an error into a specific tracked request. A manual response consumes
that request without changing the in-memory store.

`restart` keeps committed records and audit history. It drops pending
writes, running timers, streams and local dialogs. The UI revision keeps
increasing, even when the same screen and request numbers return. Older
generated projects can enable the command by passing
`restart=@client.runtime` to `@cli.run`. Batch scripts may use
`"rev":"current"`. Interactive sessions require the latest numeric revision.

The [editor script](../ui/driver/fixtures/storage/storage.steps.json)
exercises both a clean save and an interrupted write. The [MoonBit test
host](../testing/storage_test.mbt) accepts a shared `MemoryStorage` for
the same scenario. Storage command responses omit keys and payloads.
UI queries may still expose any values the application displays.

## Core debug commands

The [MoonBit debugger](../core/debug.mbt) implements inspection, diffs,
pending work and trace replay. Call `core.debug_command` in a MoonBit test
or `core.debug` on a Web host. The Todo and Chat examples expose a
`window.__denguiDebug` helper. The optional native debug server accepts
core commands only.

Raw debug responses and exported traces may include application state,
effect payloads and typed text. Use synthetic data when sharing reports.

## Commands

Every request and response is a single JSON object. Errors return `{"ok": false, "error": "..."}`.

- `{"cmd": "ping"}`
  Returns `{"ok": true, "pong": true, "version": 2}`.
- `{"cmd": "view_model"}`
  Returns `{"ok": true, "rev": N, "view_model": ...}`.
- `{"cmd":"slices"}`
  Lists cached slice names in lexical order with `tracked` and `utf16_units`
  (length of the encoded JSON in UTF-16 code units). Call after startup.
- `{"cmd":"slice","key":"messages","path":"items.0.body"}`
  Returns `rev`, `found` and `value`. Omit `path` to read the whole slice.
  A missing path has `found=false`. A present JSON null has `found=true`.
  Neither command triggers a render or advances the diff cursor.
- `{"cmd":"slice_page","key":"catalog","offset":0,"limit":20}`
  Reads a page from an array slice. For nested arrays pass a dot-separated
  `path`. The result includes `items`, `total`, `offset`, `next_offset` and
  `rev`. A null next offset means the end. Offset defaults to zero. Limit
  defaults to 20 and must be an integer from 1 to 100. Each item may contain
  arbitrary JSON. The engine parses the cached slice locally and limits the
  number of items sent to the agent. A session retains at most one decoded
  array between pages. Reading a final page or changing or removing that
  slice releases it. Reading a different array replaces it. Unrelated updates
  leave the decoded data reusable.
  Both `slice` and `slice_page` accept `if_rev`. Supply the previous core
  revision to reject stale reads, including changes to unrelated live data.
  Restart at offset zero after a revision mismatch.
- `{"cmd":"slice_page","key":"feed","offset":100,"limit":10,"generation":2}`
  For a [row source](../core/rows.mbt), `slice` returns a descriptor with
  `count` and `generation`. Read the root with `slice_page` to materialize
  only the requested rows. Omit `generation` for the first read and echo
  the returned value on later reads. An unrelated model revision can leave
  the list valid. A changed source rejects the old generation even when
  the count is unchanged. Read the new descriptor and restart at zero.
  Values are scoped to one named source in one running application.
  Use `if_rev` as well when other state must stay consistent.
  Neither reading rows nor scrolling creates an application event.
  For interactive [semantic pages and sheets](./semantic-ui.md#headless-and-web-commands),
  send `{"cmd":"rows","limit":5}` to the mounted session to discover the
  active source and the first five items. Follow `next_offset` with the
  returned generation and UI revision to keep a consistent page sequence.
  Use `row_control` for one offscreen action or pass the observed item ID
  and index to `activate_row` with `key` set to `row_source`, `generation` and
  `rev`. The session checks the current modal state and UI revision.
  In a [split layout](./semantic-ui.md#open-details-from-any-row), `row_source`
  refers to the detail. To work on the page, supply `page_row_source` as
  `key` when reading and activating its rows. A `rows` response in split mode
  includes the actual `key` it read. Selection is identified by `selected_row`
  when present. A modal hides the page again when the window narrows.
  For a row with `requires_confirmation: true`, activation stages a dialog.
  Inspect the returned `confirm` and `confirm_row` before deciding. Pass the
  new UI revision to `confirm` or `cancel`. The [confirmation handler](./semantic-ui.md#confirming-a-paged-action)
  rereads the staged row before releasing its event. A rejected confirmation
  cannot activate a replacement row.
  The core reserves the top-level `$dengui_row` event key for an individual
  row reference. It resolves the application event from the current source,
  matching generation, index and ID. Atomic batches reject these references.
  Replay resolves the same reference at its recorded position in the trace.
  For a [text field](./semantic-ui.md#controlled-text-fields), use the mounted
  UI session. Send `{"cmd":"control","id":"query"}` to read the presented
  value and UI revision. Then send `{"cmd":"edit","id":"query","value":"月光","rev":1}`
  with that revision. After the reducer publishes the new slice, read
  `control` again to verify the result. The Web host dispatches automatically.
  A headless session returns `event_json` for the caller to dispatch once.
- `{"cmd": "view_model_diff"}`
  Returns structural changes (`added` / `removed` / `changed` with dot-paths such as `items.1` or `counts.done`) since the previous `view_model_diff` call.
- `{"cmd": "dispatch", "event": {...}}`
  Dispatches an application event JSON object and returns `{"ok": true, "step": <StepResult>}`. On native/web shells, the host applies `step` immediately so the live UI updates.
- `{"cmd": "resolve", "id": 1, "result": ...}`
  Resolves a pending effect by ID and returns `{"ok": true, "step": <StepResult>}`.
- `{"cmd": "set_env", "env": {...}}`
  Updates host `Environment` facts and returns `{"ok": true, "step": <StepResult>}`.
- `{"cmd": "pending_effects"}`
  Lists all in-flight effects awaiting `resolve`.
- `{"cmd": "settle"}` / `{"cmd": "wait_settle"}`
  Returns `{"ok": true, "settled": pending == 0, "rev": N, "pending_effects": M}`. Truthful by construction: `settled` is `true` only when every effect expecting a result has completed. `DebugServer.swift` polls `wait_settle` until `settled == true` or `timeout_ms` expires.
- `{"cmd": "wait_for", "path": "items", "contains": "Smoke"}`
  Supports `"equals": <Json>`, `"contains": "<substr>"`, or `"exists": true|false` against dot-paths (including array indices like `"items.0.title"`).
- `{"cmd": "env"}`
  Returns the current typed `Environment` including derived `compact`.
- `{"cmd": "stats"}`
  Includes cumulative `slice_hits` and `slice_misses` for tracked projections.
  A miss counts a renderer invocation even when the encoded value is unchanged.
  Dynamic slices do not contribute to these counters.
- `{"cmd": "trace_start"}` / `{"cmd": "trace_stop"}` / `{"cmd": "trace_export"}`
  Records the first snapshot if it occurs during recording, dispatches,
  accepted resolves and environment updates in order. Typed MoonBit events
  and batches support local replay. Export reports the first nonportable
  sequence number when typed events lack a JSON encoding. Use `dispatch_json`
  for portable recordings. Only export from the initial state for fresh replay.
- `{"cmd": "trace_replay"}` (optional `"entries": [...]`)
  With no entries, replay starts from the local checkpoint captured at
  `trace_start`. It compares the final revision, ViewModel, encoded slices,
  environment, pending effects, active subscriptions and next correlation ID
  with the state at `trace_stop` (or the live state during recording).
  Supplied entries replay from a fresh runtime. When recording starts
  before the first mount, the first exported entry carries `"cold_start":true`.
  Replay applies it directly so the initial environment or batch can
  determine the first subscriptions. Older traces and captures from an
  already mounted app begin with an implicit snapshot.
  The verifier checks supplied one-based sequence numbers, revisions and
  effect IDs. It has no reference final state for imported entries.

Check `ok` for command validity and `verified` for replay success. Require
`compared_final_state=true` for local state equivalence. The response also
contains `errors`, `replayed`, `final_rev`, `view_model` and `pending_effects`.
Replay cannot verify hidden model fields or external I/O.
