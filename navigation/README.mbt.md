# Typed navigation

Use `dengui/navigation` inside your MoonBit model. Choose your own tab,
route and presentation types. Each tab has a permanent root. A visit has
an identity even when the same destination occurs twice.

```mbt check
///|
test "a sheet closes before a detail pops" {
  let home : @navigation.Navigation[String, String, String] = @navigation.Navigation::new(
    "explore", "stories",
  ).add_tab("saved", "library")
  let reading = home.push("detail")
  let covered = reading.push("settings").present("ask")
  let returned = covered.back(expected=covered.version).back()
  assert_eq(returned.current(), reading.current())
  let both = returned.select("saved").push("notes")
  assert_eq(both.select("explore").path(), reading.path())
}
```

## Reducer contract

- Treat tab values, routes and presentations as immutable. Paths include the
  root. `depth()` counts destinations above it. `update` changes content at
  a stable ID. `replace` gives a non-root destination a new ID.
- `select` resumes the destination tab. Reselecting it is a no-op unless your
  app calls `reset()` to return to that tab's root. Presentations block tab
  and stack changes until dismissed. Root Back is application policy.
- Bind the rendered version to Back and `pop_to`. Keep a separate content
  revision for edits and asynchronous work. `update` does not change the
  navigation version. After erasure use a fresh `seed` above the last version.
- For restoration, links and agent proposals, decode a small public vocabulary.
  Call `open_path` with routes **above** the requested root, an expected
  version and a guard for each parent-child edge. Check root access before
  calling, including an empty path. Unknown tabs, blocked or stale requests,
  a denied edge and paths over 64 entries return `None` atomically.
  Persist only explicitly approved public route keys. Revalidate on load.
- Keep credentials, drafts, checkpoints, work and effects outside the path.
  A route cannot grant access or authorize an operation.

## Motion theme

Export one theme beside the route projection. Hosts can reuse it across tabs
and sheets. Keep the card source ID on the child visit so that Back can
resolve the parent card after layout. IDs are local to one viewport.

```mbt check
///|
test "one theme for both native hosts" {
  let motion = @navigation.MotionTheme::new(card_ms=460, parallax_percent=24)
  assert_eq(motion.card_ms, 460)
  assert_eq(motion.route_ms, 340)
}
```

See [card and artwork matching](../docs/semantic-ui.md#card-transitions-and-shared-elements)
for placement, privacy and fallback rules.

## Host bindings

See [embedded native motion](../docs/semantic-ui.md#motion-in-embedded-native-screens)
for a single scrolling viewport with coordinated insertion and removal. Keep
the tab strip outside the viewport. A platform navigation stack already
animates its own destinations and needs no extra transition.

Publish `projection()` as JSON. It carries only the selected tab index,
path IDs, IDs retained across all tabs, presentation flag and version.
Discard cached viewport state for IDs missing from `retained`.

- SwiftUI can decode `DengRoutePath` and use
  `NavigationStack(path: path.binding(onPop: popTo))`. The binding excludes
  the root and only accepts shorter prefixes. Dispatch the ancestor ID and
  original version to MoonBit. Inline hosts rendering just the latest page
  can use `current`, `presentation(onDismiss:)` and `dengEdgeBack` instead.
  Use one Back gesture per stack.
- Compose reads `DengRoutePath.read(node)`. Use `DengRouteBackHandler`
  and `rememberDengVisit(path) { ScrollState(0) }` at a stable call site.
- Web apps can import [connectNavigation](../hosts/web/deng-navigation.mjs).
  Call `write(projection)` for a new browser entry or pass `true` to replace.
  On Back and Forward the synchronous callback receives an opaque visit and
  the current version. Resolve the visit in memory, check policy and return
  the accepted projection or null. Do not call `write` within this callback.
  Call `dispose()` on teardown. Browser state contains a random session key
  and counter. Secure-context Web Crypto is required.

Run `moon test navigation --target native`, `moon test navigation --target js`
and `node --test hosts/web/deng-navigation.test.mjs` from the SDK root.
