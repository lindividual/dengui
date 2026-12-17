# Hybrid CustomSlot + `view_slices` Guide

Dengui keeps shared application state, reducers, navigation, lists, forms, sliders, toasts, and shortcuts in MoonBit Core while letting each host render bespoke native surfaces inside the shared layout tree through `@ui.custom_slot` and auxiliary `view_slices`.

The complete multi-host example for this guide lives in [`demos/hybrid_wave/`](../demos/hybrid_wave/wave.mbt).

## When to stay semantic vs drop into `CustomSlot`

| Needs | Recommended path | Why |
| --- | --- | --- |
| Forms, settings, paged lists, charts, sliders, sheets, search, shortcuts, toasts | Semantic `@ui.ui_page` + `$values` patching | Zero host UI code; continuous controls (`Slider`, `Stepper`, `TextField`) patch changed values via `$values` without rebuilding layout. |
| Custom 60/120 Hz canvas, continuous direct-manipulation drag/scrubbing, audio/video/map/SDK views | `@ui.custom_slot` + auxiliary `@core.Slice` | Host renders native SwiftUI / Compose / DOM or `<canvas>` directly from a compact slice; dragging the custom surface leaves `"main"` completely untouched. |

## Architecture of `demos/hybrid_wave/`

[`demos/hybrid_wave/wave.mbt`](../demos/hybrid_wave/wave.mbt) splits one `Model` into two selectors with different update boundaries:

1. **Main UI slice (`"main"`)** uses `MainInput`, which includes `freq`, `amp`, `kind`, `playing`, `toast_seq`, and `toast_msg` — deliberately **omitting `phase`**:
   - Semantic widgets (`Slider`s for frequency and amplitude, `Selector` for `WaveKind`, `Toggle` for auto-sweep, `Button` / shortcut for `ResetPhase`) live in `main_layout(input : MainInput)` built with `@ui.app_with_selector`.
   - When `freq` or `amp` changes, Dengui diffs the layout or emits `$values` slot updates plus updates `"wave"`.
2. **Wave slice (`"wave"`)** uses `WaveKey`, which includes `freq`, `amp`, `phase`, `kind`, and `playing`:
   - `@core.Slice::select(..., wave_slice_json)` precomputes waveform `samples` and projects `{ freq, amp, phase, kind, playing, samples }` into `slices={ "wave": wave_slice }`.
   - Dragging horizontally in the native oscilloscope (`SetPhase`) or ticking the 33 ms `@core.sub_interval("wave-tick", 33, ...)` updates **only** `"wave"` because `MainInput` did not change — `"main"` never re-renders or diffs.

### 1. Emit `@ui.custom_slot` in MoonBit Core

Place `@ui.custom_slot` inside `@ui.composed_section` with a stable slot ID, slice name, accessible fallback label, and optional aspect ratio (`ratio~`):

```moonbit
@ui.custom_slot(
  "oscilloscope",
  "wave",
  Literal("Oscilloscope Canvas (drag horizontally in host to scrub phase)"),
  ratio=2.1,
)
```

- `id` (`"oscilloscope"`) identifies which native widget to mount.
- `slice` (`"wave"`) names the auxiliary slice in `view_slices` the native widget should subscribe to.
- `fallback` renders cleanly whenever a host does not register a custom renderer for `id` or returns `nil` / `null`.

### 2. Web host (`"web_slots"` + `dengui dev`)

Register a slot renderer module in [`demos/hybrid_wave/dengui.json`](../demos/hybrid_wave/dengui.json):

```json
{
  "name": "Hybrid Wave",
  "id": "org.dengui.hybridwave",
  "entry": "app",
  "slice": "main",
  "web_slots": "web/slots.js"
}
```

Export `renderCustomSlot(slot)` from [`demos/hybrid_wave/web/slots.js`](../demos/hybrid_wave/web/slots.js). Both `dengui build web` and `dengui dev` wire `"web_slots"` automatically:

- Subscribe to the auxiliary slice with `slot.core.subscribeSlice(slot.slice, (next) => { ... })`.
- Dispatch events back into MoonBit Core with `slot.core.dispatch({ event: ['SetPhase', phase] })`.
- Return `{ element, destroy() { ... } }` so unmounting the slot disconnects `ResizeObserver` and unsubscribes cleanly.

Start live preview from the SDK root:

```sh
moon run --target native scripts/cmd/dengui -- dev --project demos/hybrid_wave --open
```

Editing [`demos/hybrid_wave/web/slots.js`](../demos/hybrid_wave/web/slots.js) triggers a fast `SlotsOnly` copy and SSE reload without recompiling MoonBit.

### 3. Apple host (SwiftUI)

[`demos/hybrid_wave/apple/HybridWaveApp.swift`](../demos/hybrid_wave/apple/HybridWaveApp.swift) passes a `customSlot` closure to `DenguiView`:

- Match `slot.id == "oscilloscope"` (return `nil` for unknown IDs so Dengui falls back cleanly).
- Bind to the slice with `app.slice(slot.slice, initial: WaveSlice.empty)` and draw inside SwiftUI `Canvas` + `.aspectRatio(ratio, contentMode: .fit)`.
- Attach a `DragGesture(minimumDistance: 0)` that forwards horizontal phase updates with `app.dispatchJSON("{\"event\":[\"SetPhase\",\(phase)]}")`.

### 4. Android host (Jetpack Compose)

[`demos/hybrid_wave/android/HybridWaveActivity.kt`](../demos/hybrid_wave/android/HybridWaveActivity.kt) passes `customSlot` directly to `DenguiView`:

- Match `if (slot.id != "oscilloscope") return@DenguiView null`.
- Observe updates with `val wave by rememberDengSlice(core, slot.slice, WaveSlice.Empty, WaveSlice::fromJson)` inside a Compose `Canvas` (`Modifier.aspectRatio(slot.ratio)`).
- Forward horizontal drag gestures via `pointerInput` / `detectHorizontalDragGestures` and `core.dispatch(event)`.

## Headless testing & graceful fallback

Custom slots never block headless verification:

- **Unit & driver tests**: [`demos/hybrid_wave/wave_test.mbt`](../demos/hybrid_wave/wave_test.mbt) runs `@driver.Driver` against `runtime()` with zero native canvas, asserting both that `SetPhase` leaves `"main"` absent from emitted view patches (only `"wave"` updates) and that `SetFreq` emits `"$values"` along with `"wave"`.
- **CLI inspection**: `dengui inspect --project demos/hybrid_wave --width 390` renders the `fallback` description alongside the semantic controls.
- **Unmatched slot fallback**: If any host omits `customSlot` / `renderCustomSlot` or returns `nil` / `null`, Dengui automatically renders the accessible `fallback` text inside the slot bounds.
