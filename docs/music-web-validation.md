# Music web DOM validation

`demos/music` now has a web DOM-backend entry at `demos/music/dom`. The
focused validation command builds that bundle, serves it with the real
`webdom/dengui-dom.js` mirror, drives headless Chrome through the browser input
pipeline, and records geometry/materialization evidence.

Run from the repository root:

```sh
moon run -q --target native scripts/cmd/music_web_validate
```

Dependencies are a Chrome/Chromium binary and `python3` for the local static
file server. The command auto-detects common Chrome paths; override detection
with `CHROME_BIN=/path/to/chrome` or `--chrome /path/to/chrome`. Override the
artifact location with `--artifact-dir <path>`. No pre-existing browser,
server, emulator, or manually prepared `dist/` tree is required.

## What the command validates

The harness uses CDP `Input.dispatchMouseEvent` for click and wheel input. It
reads geometry from the live browser DOM (`clientHeight`, `scrollTop`,
`scrollHeight`, and `getBoundingClientRect()`), never from a fake DOM or by
dispatching application messages directly. In order, it checks:

1. the 120-track playlist is initially bounded instead of fully materialized;
2. the playlist preserves the full fixed-pitch extent (`120 * 50 = 6000` CSS
   pixels) through virtual spacers;
3. every materialized row slot has height 50 px and row `N` is positioned at
   `N * 50` px in playlist content coordinates;
4. the first model viewport estimate (480 px) is corrected to the real DOM
   scroller `clientHeight`;
5. the product automation surface remains present in the real DOM:
   `music.root`, `music.sidebar`, `music.library.title`, `music.playlist`,
   `music.playlist.scroll`, `music.main`, `music.title`, `music.artist`,
   `music.controls`, and `music.playpause`;
6. a real click on `music.track.2` selects stable track id 3 and starts
   playback;
7. a CDP browser viewport resize from the initial 900x700 launch size to
   760x500 produces a new DOM viewport fact, shrinks the playlist
   `clientHeight`, and shrinks the materialized row window;
8. a real wheel event over `music.playlist.scroll` changes the browser's
   native `scrollTop`, the model scroll readback converges to that value within
   one CSS pixel, the keyed row window moves away from `music.track.0`, and row
   materialization remains bounded;
9. an overlapping row/slot marked before resize and scrolling keeps the same
   DOM element identity afterwards, which is browser-level evidence that keyed
   reconciliation reused the row instead of repainting positional row content;
10. the automation ids still exist after resize and scrolling.

The typical successful run ends with a line like:

```text
music web DOM validation passed: viewport=412 offset=320 rows=13 evidence=/path/to/_build/music-web-validation/evidence.json
```

Exact numbers are recorded in the evidence artifact; small browser-dependent
viewport differences are acceptable because assertions compare model state to
live DOM geometry rather than hardcoding every intermediate fact.

## Artifacts

By default the command writes `_build/music-web-validation/`:

- `evidence.json` — structured model state, DOM metrics, row ids, row indexes,
  slot tops/heights, automation-id presence, keyed-reuse markers, browser/input
  method, and artifact names for initial, resized, and scrolled phases;
- `music-dom-after-scroll.png` — real browser screenshot after the wheel
  scroll;
- `python-http.log` — local static-server access log;
- `chrome.log` — Chrome launch/DevTools log;
- `site/` — the exact static site served to Chrome (`index.html`,
  `dengui-dom.js`, and the freshly built music `bundle.js`).

The Chrome profile is a temporary directory and is removed after a successful
run. `_build/` is intentionally untracked; copy the artifact directory
elsewhere if a release-evidence bundle needs to be retained.

## Evidence classification and CI note

This is real browser evidence for DOM geometry, native scroll behavior,
browser-dispatched click/wheel input, bounded materialization, and product test
ids. The viewport resize uses CDP `Emulation.setDeviceMetricsOverride`: it is
real browser layout/ResizeObserver behavior, but not evidence about an OS
window manager. The keyed-reuse check is a low-cost browser reinforcement of
the keyed reconciliation contract; reorder/insert/remove semantics remain
primarily covered by the deterministic unit tests in `demos/music/music_test.mbt`.

The command is deliberately not wired into the default CI workflow yet. It
needs a system Chrome/Chromium binary and spawns real browser/server processes,
so it belongs in a dedicated browser-evidence job with pinned dependencies
rather than the flaky-sensitive primary gate. The exact local command above is
the repeatable validation path.
