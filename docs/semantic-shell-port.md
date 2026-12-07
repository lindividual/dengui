# Porting the semantic SwiftUI shell into dengui

Handoff document. Context: dengui's macOS/iOS hosts are currently **canvas
shells** (they paint the display list). wei-agent-v2 later developed a
**semantic backend**: MoonBit emits widget-tree ops, the SwiftUI host mirrors
them as native controls. This document is the execution plan for bringing
that architecture into dengui.

## Source of truth (wei-agent-v2, github.com/lindividual/wei-agent-v2)

- PR #5 MERGED — macOS SwiftUI semantic shell:
  - `wei/shell/macos/swiftui/main.swift` (522 lines — mirror tree, renderer, echo-synced TextField)
  - `wei/shell/macos/build.sh` (links shellmain.a + SwiftUI shell)
  - `wei/shell/macos/bridge.h` (FFI surface — copy verbatim, drop the `wei_run` app entry)
  - `wei/app/semantic_shell.mbt` (202 lines — the MoonBit glue, coupled to WeiApp: generalize it)
- PR #7 OPEN — iOS semantic shell spike:
  - branch `devin/1796487600-moonbit-ios-shell`, files `wei/shell/ios/{main.swift,build.sh,Info.plist}`
  - CRITICAL architecture difference: on iOS SwiftUI/UIKit must own the main
    thread; MoonBit runs on a dedicated runtime thread, shell events cross a
    command queue, op JSON is copied to the main thread before application.
  - The mirror renderer is a copy of the macOS one — the PR author notes a
    shared Apple mirror layer should be extracted. Do that in dengui from the start.
  - Ignore the OpenSSL/TLS repackaging parts — those are wei-agent networking
    concerns, irrelevant for dengui demos.

## Architecture already in place here

- `core/op.mbt` + `core/reconcile.mbt` — the op protocol (`Op`, `Reconciler`,
  `ops_document_json`) already exists and is tested. It was extracted with
  the framework but no backend consumes it yet.
- `core/framejson.mbt` + canvas pipeline — the canvas path. KEEP IT: snake's
  grid is custom-drawn and belongs on canvas. The end state is dual-backend:
  - canvas backend: snake (all platforms), anything pixel-custom
  - semantic backend: todo, chat — native controls, free IME/accessibility/text-selection

## Work plan

1. **Generalize the glue** — new file `shell/semantic.mbt` in dengui:
   port `wei/app/semantic_shell.mbt` but parameterized over the app:
   `SemanticShell` should work with any `ShellApp`-like object exposing
   `view() -> Array[Node]` + `dispatch(Msg)`. Drop the
   automation/test-id surface for now (it is wei-agent specific) — keep only
   `ops_json` / `event(handler_id, payload)` / key / input-focus routing.
   Note `Ref` + global singleton pattern is how wei does it; simplest correct
   thing is fine.

2. **FFI surface per demo entry** — mirror what canvas entries do today
   (`demos/<x>/mac/entry.mbt` exports deng_frame/deng_tap/…): semantic entries
   export `deng_ops`, `deng_ui_event`, `deng_key`, `deng_input_focused`,
   `deng_dirty`. Per PR #5's bridge.h.

3. **macOS host** — copy `wei/shell/macos/swiftui/main.swift` into
   `hosts/macos/swiftui-main.swift` nearly verbatim; it is app-agnostic already.
   New `hosts/macos/build-semantic.sh <demo>` parallel to the canvas build.sh.
   Watch: wei links `shellmain.a` whole because wei_run never returns;
   dengui demos use the ShellApp pull model instead — the shell owns the
   event loop and polls `deng_dirty`/`deng_ops` on a timer/cadence like the
   current canvas host does. Read the existing `hosts/macos/main.swift` poll
   loop and keep that structure, swapping frame-painting for op-mirroring.

4. **iOS host** — copy PR #7's `wei/shell/ios/main.swift` into
   `hosts/ios/swiftui-main.swift`, keeping the runtime-thread + command-queue
   bridge EXACTLY (it is the hard-won correct part). Extract the shared mirror
   code (MirrorNode/MirrorStore/MirrorNodeView/SemanticTextField) into
   `hosts/apple/Mirror.swift` shared by both platforms — use `#if os(macOS)`
   only where the two genuinely differ. Build script: extend the existing
   `hosts/ios/build.sh` runtime cross-compile machinery (rtstubs, system
   malloc) — that part is already production-shaped here, unlike wei's spike.

5. **Demo wiring** — todo first (simplest): verify mirror rendering in the
   macOS app, then chat (scroll anchor-bottom + text input echo are the risky
   parts), then iOS both. Snake stays canvas-only.

6. **Verification** — same as before: build all, launch in simulator,
   screenshot, drive input events, confirm echo sync (type fast, no
   flicker/dropped chars), `moon test` stays green.

## Gotchas learned from the wei PRs

- TextField echo sync: local typing is echo only until MoonBit accepts it;
  the `pendingEchoes` machinery in SemanticTextField is load-bearing, port it
  exactly.
- Handler ids must describe the tree the backend is about to see — ops are
  re-rendered at pull time deliberately, don't cache.
- `deng_dirty` pull model: semantic backend uses the same dirty-pull as
  canvas; the shell never gets pushed frames.
- MoonBit strings are refcounted UTF-16 with header — always use
  makeMoonbitString/takeMoonbitString helpers, never raw buffers.
- iOS: never touch MoonBit FFI from the main thread there — command queue only.
