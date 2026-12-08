# Platform capability matrix v0

This is the static truth table app authors and agents should consult before
depending on a protocol feature. It is deliberately conservative: a feature is
marked yes only when the host has a real implementation path, not merely when
it silently accepts the wire field.

Status:

- **yes** — implemented in the host adapter
- **partial** — implemented with meaningful platform or coverage caveats
- **no** — currently absent or only a placeholder
- **unverified** — implementation exists but has not yet been compile/run
  validated on that platform in the current branch

## Backend classes

| backend | examples | ownership boundary |
|---|---|---|
| canvas | macOS/iOS canvas, web canvas | MoonBit owns layout, hit testing, scroll state and raster display list; host owns window/surface, text overlay, input devices |
| Apple semantic | macOS/iOS SwiftUI mirror | MoonBit owns model/tree/protocol; SwiftUI owns native control behavior, accessibility, IME, layout details |
| Android semantic | Compose mirror | same split, with Compose/Android owning native control behavior |
| web semantic | DOM mirror | same split, with browser/DOM owning native control behavior |

## Event capability

| event | canvas | Apple semantic | Android semantic | web semantic | notes |
|---|---|---|---|---|---|
| `click` | yes | yes | yes | yes | semantic test-id driving is intent-level and bypasses real hit testing |
| `input` | yes | yes | yes | yes | controlled text contract; composition text stays host-local until commit |
| `submit` | yes | yes | yes | yes | |
| `hover` | yes | yes | unverified | unverified | enter/leave only; raw pointer coordinates do not enter app messages; macOS real-pointer validation passed, while Android/web browser validation is still missing |
| `scroll` position readback | partial | yes | unverified | unverified | offset fact only; not a controlled prop or programmatic scroll command; Apple real wheel/touch-drag validation passed, Android/web browser validation is still missing, and canvas does not yet emit framework/anchor-initiated movement |
| drag/swipe | no | no | no | no | deliberate deferred; needs continuous gesture state machine and real-input validation |
| pinch | no | no | no | no | deliberate deferred; after drag |
| keyboard shortcuts/focus events | partial | partial | partial | partial | key names and focus requests exist; product-grade traversal does not |

## Kind capability

| kind | canvas | Apple semantic | Android semantic | web semantic | notes |
|---|---|---|---|---|---|
| `column` / `row` / `overlay` | yes | yes | yes | yes | exact layout details remain backend-owned |
| `scroll` | yes | yes | yes | yes | `anchor-bottom` is implemented in all four classes |
| `text` | yes | yes | yes | yes | semantic backends expose native/browser text behavior |
| `button` | yes | yes | yes | yes | canvas draws its own control-like hit area |
| `text-input` | partial | yes | yes | yes | canvas uses host overlay rather than a fully retained native control tree |
| `shape` | yes | yes | yes | no | web DOM currently lacks SVG/path mirroring; deliberate parity gap |
| `spacer` | yes | yes | yes | yes | spacer is flexible by default; explicit `Width`/`Height(Px)` gives the fixed extent that fixed-pitch virtualization uses |
| `image` | placeholder | yes | placeholder | placeholder | Apple semantic resolves named bundle/asset resources; cross-host asset pipeline is not designed yet |
| `custom:<name>` | placeholder | fallback | fallback | fallback | no portable custom embedding contract yet |

## Performance capabilities

| capability | canvas | Apple semantic | Android semantic | web semantic | notes |
|---|---|---|---|---|---|
| fixed-pitch `virtual_list` | yes | unverified | unverified | unverified | pure MoonBit windowing over ordinary scroll/column/spacer/item nodes; headless layout, scroll-readback, reconciliation, and benchmark coverage pass. Semantic hosts need no new protocol, but real large-list host scrolling has not been validated yet |
| scroll viewport draw culling | yes | n/a | n/a | n/a | canvas display-list generation omits commands outside scroll clips; semantic hosts use their native control/layout pipeline instead |

## Semantic metadata and accessibility

| capability | canvas | Apple semantic | Android semantic | web semantic | notes |
|---|---|---|---|---|---|
| `test-id` automation identity | yes | yes | yes | yes | canvas exposes it through automation projection, not platform accessibility |
| platform accessibility tree | no | yes | yes | yes | canvas is a raster surface; it cannot be product-accessible without a separate AX tree |
| `accessibility-label` / `hint` | no | yes | yes | yes | Apple uses label/hint; Android joins them into content description; DOM uses aria attributes |
| `semantic-role` | no | partial | no | yes | Apple currently maps only selected roles such as button/header through inference/traits |
| `semantic-state` | no | partial | no | no | Apple maps `selected`; generic state tokens are not yet portable AX values |
| platform AX inspection for agents | no | no | partial | no | Android smoke validates the real tree through `uiautomator dump`; a cross-host `tree --ax` channel remains deliberate deferred |

## Text-input props

| prop group | canvas | Apple semantic | Android semantic | web semantic | notes |
|---|---|---|---|---|---|
| authoritative value / echo reconciliation | yes | yes | yes | yes | core contract is implemented in all input paths |
| placeholder | yes | yes | yes | yes | |
| focus request | yes | yes | yes | yes | focus result is not yet a separate typed event |
| IME composition protection | partial | yes | yes | yes | canvas depends on the host overlay implementation |
| `input-mode` / autocomplete / correction / capitalization | partial | partial | no | no | iOS has the strongest mapping; macOS has fewer equivalent concepts; Android/DOM parity is deliberate deferred |

## Presentation props

| prop group | canvas | Apple semantic | Android semantic | web semantic | notes |
|---|---|---|---|---|---|
| size, gap, padding, alignment subset | yes | yes | yes | yes | exact measurement remains host/browser layout truth on semantic backends |
| color/background/corner radius | yes | yes | yes | yes | |
| font size/bold/strikethrough | yes | yes | yes | yes | canvas text measurement is approximate compared with native text shaping |
| `backdrop-blur` | no | yes | no | yes | Apple maps to materials/overlay blur; DOM uses `backdrop-filter` |
| `fade-transition` | no | yes | no | partial | DOM currently has a transition hint but not full insertion/removal orchestration |
| `anchor-bottom` | yes | yes | yes | yes | bottom-stick behavior is validated in canvas and used by chat |

## Verification status

| host/backend | current local verification |
|---|---|
| pure MoonBit core/canvas | `moon test --target native --deny-warn`; layout/scroll/hover/reconciliation tests |
| web canvas/DOM | `moon test --target js --deny-warn`; JS syntax checks; browser runtime verification is not part of CI yet |
| Android Compose | APK compilation plus emulator `agent_smoke`; reminder smoke validates test tags and accessibility labels/hints in the real `uiautomator` tree; chat smoke validates typed `ui_scroll` intent injection/readback state, while native scroller-generated events still need real-scroll validation |
| Apple semantic/canvas | macOS/iOS child-session validation: macOS semantic+canvas and iOS semantic+canvas chat builds compile; all four `agent_smoke` targets pass; macOS real-pointer hover passed; macOS wheel and iOS touch-drag scroll readback passed. iOS canvas hover/drag remains unverified because the simulator had no pointer drive |

## Deliberate deferred items

These are not accidental omissions:

- drag/swipe and pinch gestures: require continuous gesture state machines,
  scroll-competition policy, and real-input validation.
- cross-host accessibility-tree inspection (`tree --ax` equivalent): Android
  can be inspected externally today, but there is no platform-neutral channel.
- product-grade canvas accessibility: requires a separate accessibility tree;
  raster pixels are not enough.
- cross-host image/asset pipeline and portable custom embedding.
- full Android/DOM parity for text input modes, semantic state mapping,
  backdrop blur, insertion/removal animation, and web DOM vector shapes.
- scroll-readback hardening: semantic hosts currently emit continuous,
  potentially per-frame positions without a portable throttle/coalescing
  policy; canvas also needs a render-side-effect queue before framework or
  bottom-anchor initiated movement can be reported consistently.
- variable-height and dynamic-viewport virtualization: current `virtual_list`
  is fixed pitch and requires callers to supply a positive viewport height.
  It is also not compatible with `anchor-bottom` until framework/bottom-anchor
  initiated movement is reported consistently.
