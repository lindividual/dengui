# Agent-Native Debugging v2

All inspection, diffing, settle truthfulness, and deterministic trace replay live in pure MoonBit (`core/debug.mbt`) and work identically across headless tests, macOS `DebugServer` TCP (`DENGUI_DEBUG_PORT`), and Web DevTools (`window.__denguiDebug`).

## Commands

Every request and response is a single JSON object. Errors return `{"ok": false, "error": "..."}`.

- `{"cmd": "ping"}`
  Returns `{"ok": true, "pong": true, "version": 2}`.
- `{"cmd": "view_model"}`
  Returns `{"ok": true, "rev": N, "view_model": ...}`.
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
  Returns `rev`, `dispatches`, `resolves`, `effects_emitted`, and `pending_effects`.
- `{"cmd": "trace_start"}` / `{"cmd": "trace_stop"}` / `{"cmd": "trace_export"}`
  Records `dispatch`, `resolve`, and `set_env` inputs in exact order.
- `{"cmd": "trace_replay"}` (optional `"entries": [...]`)
  Replays the recorded (or supplied) trace from a fresh `Core::new(spec)` + `snapshot()` and returns `{"ok": true, "replayed": N, "final_rev": R, "view_model": ..., "pending_effects": P, "errors": []}`.
