# Platform capability matrix v0

This is the static truth table app authors and agents should consult before
depending on a protocol feature. It is deliberately conservative: a feature is
marked exact only when the host has a real implementation path, not merely when
it silently accepts the wire field.

Status:

- **exact** — implemented in the host adapter according to the contract
- **approximate** — implemented with meaningful platform or coverage caveats
- **absent** — currently absent or only a placeholder
- **unverified** — implementation exists but has not yet been compile/run
  validated on that platform in the current branch

## Backend classes

| backend | examples | ownership boundary |
|---|---|---|
| legacy whole-canvas reference | macOS/iOS canvas, web canvas | MoonBit owns layout, hit testing, scroll state and raster display list; host owns window/surface, text overlay, input devices; retained for reference/stress validation, not as the product backend direction |
| Apple semantic | macOS/iOS SwiftUI mirror | MoonBit owns model/tree/protocol; SwiftUI owns native control behavior, accessibility, IME, layout details |
| Android semantic | Compose mirror | same split, with Compose/Android owning native control behavior |
| web semantic | DOM mirror | same split, with browser/DOM owning native control behavior |

## Event capability

| event | canvas | Apple semantic | Android semantic | web semantic | notes |
|---|---|---|---|---|---|
| `click` | exact | exact | exact | exact | semantic test-id driving is intent-level and bypasses real hit testing |
| `input` | exact | exact | exact | exact | controlled text contract; composition text stays host-local until commit |
| `submit` | exact | exact | exact | exact | |
| `hover` | exact | exact | unverified | exact | enter/leave only; raw pointer coordinates do not enter app messages; macOS real-pointer validation passed, web DOM browser pointer validation passed, Android hover-capable input is still unverified |
| `scroll` position readback | approximate | exact | exact | exact | offset fact only; not a controlled prop or programmatic scroll command; Apple real wheel/touch-drag validation passed, Android native swipe and web DOM browser wheel validation passed; canvas still does not emit framework/anchor-initiated movement |
| `viewport` height readback | exact | approximate | exact | exact | layout-sensitive geometry fact for scroll containers; the payload is the visible box height on both scroll axes (horizontal scrollers report cross-axis height, never width). Android emulator validation checks vertical/horizontal facts against native frames plus real swipe readback; web DOM/canvas real-browser validation covers wheel/ResizeObserver geometry; macOS/iOS first-layout facts, iOS rotation resize, and iOS horizontal cross-axis height are validated by `host_validate`; macOS dynamic window-resize validation remains a coverage gap |
| drag/swipe | absent | absent | absent | absent | deliberate deferred; needs continuous gesture state machine and real-input validation |
| pinch | absent | absent | absent | absent | deliberate deferred; after drag |
| keyboard shortcuts/focus events | approximate | approximate | approximate | approximate | key names and focus requests exist; product-grade traversal does not |

## Kind capability

| kind | canvas | Apple semantic | Android semantic | web semantic | notes |
|---|---|---|---|---|---|
| `column` / `row` / `overlay` | exact | exact | exact | exact | exact layout details remain backend-owned |
| `scroll` | exact | exact | exact | exact | `anchor-bottom` is implemented for vertical scrollers in all four classes |
| `text` | exact | exact | exact | exact | semantic backends expose native/browser text behavior |
| `button` | exact | exact | exact | exact | canvas draws its own control-like hit area |
| `text-input` | approximate | exact | exact | exact | canvas uses host overlay rather than a fully retained native control tree |
| `shape` | exact | exact | exact | exact | all hosts apply square/rectangular authoring viewports with centered uniform aspect-fit |
| `raster` leaf | exact | approximate | approximate | exact | core/canvas unit-tested aspect-fit/clipping. macOS/iOS semantic snake raster identity, geometry, and pixels are validated by `host_validate`; Android Compose snake is validated against both the debug view capture and a real `adb screencap` by `android_evidence`; DOM is covered by deterministic vm tests plus real headless-Chrome rect/text/vector/clip pixel validation. v0 supports rect plus backend-specific subsets: Apple/DOM also text/clip/vector shape (Apple text supports explicit newlines but ignores word-wrap maxW), Compose rect/vector shape; Compose raster text and nested clip are absent |
| `spacer` | exact | exact | exact | exact | spacer is flexible by default; explicit `Width`/`Height(Px)` gives the fixed extent that fixed-pitch virtualization uses |
| `image` | placeholder | exact | placeholder | placeholder | Apple semantic resolves named bundle/asset resources; cross-host asset pipeline is not designed yet |
| `custom:<name>` | placeholder | fallback | fallback | fallback | no portable custom embedding contract yet |

## Performance capabilities

| capability | canvas | Apple semantic | Android semantic | web semantic | notes |
|---|---|---|---|---|---|
| fixed-pitch `virtual_list` | exact | unverified | exact | exact | pure MoonBit windowing over ordinary scroll/column/spacer/item nodes; headless layout/reconciliation/benchmark coverage passes. The `virtualprobe` fixture validates real fill-viewport scrolling on Android Compose and web DOM; the music playlist validates product-shaped fixed-pitch virtualization through real browser/CDP input and Android emulator swipes, including bounded materialization, window movement, and native frame agreement. Apple first-layout viewport geometry is validated but real-input row-window behavior still needs runtime validation |
| scroll viewport draw culling | exact | n/a | n/a | n/a | canvas display-list generation omits commands outside scroll clips; semantic hosts use their native control/layout pipeline instead |

## Platform environment facts

| fact group | canvas native shell | Apple semantic | Android semantic | web semantic | notes |
|---|---|---|---|---|---|
| viewport / scale / safe area | approximate | exact | exact | absent | viewport means host window before safe-area subtraction; Apple semantic measures a full-window UIKit probe because iOS 26+ scene window enumeration is unreliable; web DOM does not yet push typed facts |
| keyboard visibility / bottom inset | approximate | exact | exact | absent | inset means additional obstruction beyond bottom safe-area inset; macOS canvas has no portable keyboard inset fact yet |
| lifecycle / scene phase | approximate | exact | exact | absent | host shell dependent |
| reduce motion / size class / font scale | approximate | exact | exact | absent | iOS emits reduce-motion, trait size classes, content category; Android emits animator scale, width/height class, font scale |

## Semantic metadata and accessibility

| capability | canvas | Apple semantic | Android semantic | web semantic | notes |
|---|---|---|---|---|---|
| `test-id` automation identity | exact | exact | exact | exact | canvas exposes it through automation projection, not platform accessibility |
| platform accessibility tree | absent | exact | exact | exact | canvas is a raster surface; it cannot be product-accessible without a separate AX tree |
| `accessibility-label` / `hint` | absent | exact | exact | exact | Apple uses label/hint; Android joins them into content description; DOM uses aria attributes |
| `semantic-role` | absent | approximate | absent | exact | Apple currently maps only selected roles such as button/header through inference/traits |
| `semantic-state` | absent | approximate | absent | absent | Apple maps `selected`; generic state tokens are not yet portable AX values |
| platform AX inspection for agents | absent | absent | approximate | absent | Android smoke validates the real tree through `uiautomator dump`; a cross-host `tree --ax` channel remains deliberate deferred |

## Text-input props

| prop group | canvas | Apple semantic | Android semantic | web semantic | notes |
|---|---|---|---|---|---|
| authoritative value / echo reconciliation | exact | exact | exact | exact | causal `input_seq` echo reconciliation is implemented in all semantic input paths; Android/Apple runtime validation remains platform-specific |
| placeholder | exact | exact | exact | exact | |
| focus request | exact | exact | exact | exact | focus result is not yet a separate typed event |
| IME composition protection | approximate | exact | exact | exact | canvas depends on the host overlay implementation; web DOM composition protection is regression-tested at the mirror boundary |
| `input-mode` / autocomplete / correction / capitalization | approximate | approximate | absent | absent | iOS has the strongest mapping; macOS has fewer equivalent concepts; Android/DOM parity is deliberate deferred |

## Presentation props

| prop group | canvas | Apple semantic | Android semantic | web semantic | notes |
|---|---|---|---|---|---|
| size, gap, uniform/edge padding, alignment subset | exact | exact | exact | exact | exact measurement remains host/browser layout truth on semantic backends |
| min/max size constraints | exact | exact | exact | exact | compile-validated on Apple/Android; browser maps to CSS min/max; flexible minimum/maximum redistribution is exact in shared canvas layout |
| fraction sizing | exact | approximate | approximate | approximate | canvas resolves against definite parent/stage constraints; Apple uses `containerRelativeFrame` quantized to 1/1000 and its nearest container, Compose uses fractional fill constraints, DOM percentage heights depend on a definite CSS parent |
| `LayoutWeight` | exact | approximate | exact | exact | canvas/Compose/DOM are proportional; Apple semantic keeps implicit flexible behavior but does not yet map arbitrary ratios |
| `Offset` | exact | exact | exact | exact | post-layout translation; does not reserve sibling space |
| `scroll-axis=horizontal` | exact | exact | exact | exact | canvas uses shared x content extent/clip/hit/scrollbar geometry and consumes x deltas; `anchor-bottom` is vertical-only |
| color/background/corner radius | exact | exact | exact | exact | |
| font size/bold/strikethrough | exact | exact | exact | exact | canvas text measurement is approximate compared with native text shaping |
| `backdrop-blur` | absent | exact | absent | exact | Apple maps to materials/overlay blur; DOM uses `backdrop-filter` |
| `fade-transition` | absent | exact | absent | approximate | DOM currently has a transition hint but not full insertion/removal orchestration |
| `anchor-bottom` | exact | exact | exact | exact | bottom-stick behavior is validated in canvas and used by chat |

## Verification status

| host/backend | current local verification |
|---|---|
| pure MoonBit core/canvas | `moon test --target native --deny-warn`; layout/scroll/hover/reconciliation tests |
| web canvas/DOM | `moon test --target js --deny-warn`; JS syntax checks; browser horizontal-scroll runtime validation passed for canvas wheel geometry and DOM native `scrollLeft` clipping/readback; `web_real_input` uses Chrome DevTools Protocol input events to validate real pointer hover, wheel scroll readback, viewport geometry, and bounded virtual-list materialization in web DOM plus web canvas; the DOM raster painter is covered by deterministic vm tests plus real headless-Chrome rect/text/vector/clip pixel validation; `music_web_validate` validates product playlist virtualization through real browser input and live DOM geometry |
| Android Compose | APK compilation plus emulator `agent_smoke`; reminder smoke validates test tags and accessibility labels/hints in the real `uiautomator` tree; `android_real_input` validates native swipe scroll readback, viewport geometry, virtualized row exposure, and probe test tags in the real tree; `android_evidence` validates snake raster identity/geometry/pixels against both debug view capture and real `adb screencap`, vertical/horizontal viewport facts with real swipes, and bounded music playlist virtualization/native frame agreement; `scroll_probe` measures scroll-event frequency/output cost plus platform `gfxinfo` frame health as evidence rather than a fixed hardware pass/fail gate; Compose raster text and nested clip remain absent |
| Apple semantic/canvas | macOS/iOS child-session validation: macOS semantic+canvas and iOS semantic+canvas chat builds compile; all four `agent_smoke` targets pass; macOS real-pointer hover passed; macOS wheel and iOS touch-drag scroll readback passed. iOS semantic todo smoke validates real safe-area facts plus centered/offset overlay geometry through `native_layout`. `host_validate` validates macOS/iOS semantic snake raster identity/geometry/pixels, virtualprobe first-layout facts, iOS rotation resize, and iOS horizontal cross-axis viewport semantics, preserving artifacts under `dist/host-validation/`; macOS dynamic window-resize validation remains a coverage gap. iOS canvas hover/drag remains unverified because the simulator had no pointer drive |

## Deliberate deferred items

These are not accidental omissions:

- drag/swipe and pinch gestures: require continuous gesture state machines,
  scroll-competition policy, and real-input validation.
- cross-host accessibility-tree inspection (`tree --ax` equivalent): Android
  can be inspected externally today, but there is no platform-neutral channel.
- product-grade whole-canvas accessibility: requires a separate accessibility tree;
  raster pixels are not enough. Raster leaves avoid this by being opaque
  accessibility elements whose interactive controls live outside the leaf.
- cross-host image/asset pipeline and portable host-native custom embedding.
  MoonBit raster leaves are now the preferred custom-visual direction.
- full Android/DOM parity for text input modes, semantic state mapping,
  backdrop blur, insertion/removal animation, and web DOM vector shapes.
- scroll-readback hardening: semantic hosts currently emit continuous,
  potentially per-frame positions without a portable throttle/coalescing
  policy. Android measurement shows this is not yet the frame bottleneck in
  the warm virtualprobe workload, so the policy remains deliberate deferred;
  canvas also needs framework/bottom-anchor initiated movement readback
  before those moves are truthful app facts.
- variable-height virtualization: current `virtual_list` is fixed pitch.
  Dynamic viewport height is now a typed geometry fact, but callers still
  provide a pre-layout estimate and variable-height measurement caching is
  not designed. Fixed-pitch virtualization is also not compatible with
  `anchor-bottom` until framework/bottom-anchor initiated movement is
  reported consistently.
