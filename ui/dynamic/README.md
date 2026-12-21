# Dynamic surfaces for Dengui

Experimental package. The [wallet demo](../../demos/wallet) renders an untrusted UI description as ordinary Dengui nodes, with no generated code or network dependency. Applications opt in by importing `dengui/ui/dynamic`. Nothing changes for existing screens.

## Wire contract

This is a strict subset of [A2UI 1.0 messages](https://a2ui.org/specification/v1_0/agent_to_renderer.json) with an application-defined [catalog](https://a2ui.org/concepts/catalogs/). It does not implement the full Basic Catalog. Pin a catalog ID to a single set of rules.

```json
{
  "version": "1.0",
  "createSurface": {
    "surfaceId": "home",
    "catalogId": "urn:dengui:wallet:v1",
    "components": [
      {"id":"root","component":"Column","children":["balance","receive"]},
      {"id":"balance","component":"Text","text":{"@path":"/balances/USDT"},"variant":"display"},
      {"id":"receive","component":"Button","action":{"event":{"name":"receive"}}}
    ]
  }
}
```

1. Call `@dynamic.apply(catalog, None, message)` to create a fully populated surface. A surface has one root named `root`. IDs contain 1–48 ASCII letters, digits, hyphens or underscores.
2. Call `surface.render(read~, action~)` with trusted local resolvers. An unavailable value displays a dash. An unavailable command rejects rendering. The application owns permissions, label policy and the mapping to actual UI actions. Reserve the generated control ID prefix `dynamic-<surfaceId>-` for this surface.
3. Pass `Some(surface)` and a single `updateComponents` message to `apply` to produce a candidate. Each supplied ID replaces the whole component. Parents may reorder existing children or detach a subtree. Unreachable old nodes are discarded. Reject duplicate IDs, missing references, multiple parents, cycles and disconnected new nodes. A rejected edit leaves the original intact.
4. Use `snapshot()` to store a complete create message after approval. Revalidate on restore. A matching `deleteSurface` returns `None`. Callers control which operations are exposed. Revisions and persistence belong to the host.

```json
{"version":"1.0","updateComponents":{"surfaceId":"home","components":[{"id":"root","component":"Row","children":["receive","balance"]}]}}
```

| Component | Properties |
| --- | --- |
| Column, Row | Nonempty list of IDs in `children`. A row gives equal weight to its children and collapses at narrow widths. |
| Card | One `child` ID and optional `tone` of paper, mist or brand |
| Text | Literal approved by the host, or a single allowlisted absolute `@path`. Optional `variant` of body, caption, title or display. |
| Button | `action.event.name` from the allowlist. The host supplies the label and handler. Optional `variant` of primary or secondary. |

Limits are 64 components, depth 9 and 32,768 UTF-16 code units per message and snapshot. The parser accepts one JSON object at a time. No agent-writable data model, renderer RPC, arbitrary event payloads, external assets, script, cross-surface composition, or streamed partial trees. A component edit can cause a complete layout emission. Unchanged bindings still read the current application model.

## Run the example

From the Dengui checkout with MoonBit installed:

```sh
moon test ui ui/dynamic demos/wallet
moon test --target js ui/dynamic demos/wallet
moon build --target native --release scripts/cmd/dengui
_build/native/release/build/scripts/cmd/dengui/dengui.exe build web --project demos/wallet
_build/native/release/build/scripts/cmd/dengui/dengui.exe capture ios --project demos/wallet --taps '["daily","replay"]' --out dist/wallet-ios.png
```

The iOS capture requires a booted simulator. Choose the daily account and explicit replay to inspect the recorded example. Save it, simulate a credit, preview a revision and restore the previous layout. Live pairing is provided only by the optional development host in Deng’s Wallet. The demo also accepts pasted messages without that host.
