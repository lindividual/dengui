# Web regions

Use `project(screen, slots=[...])` for locally compiled MoonBit screens with
native DOM content. A region accepts literal buttons with an event matching
the button id. It does not authorize arbitrary event payloads or server input.
Use the semantic host for confirmation, sheets, rows and editable controls
requiring UiSession validation.

Create one `createRegions()` instance per independently mounted page or dialog.
Call `present(projection)` before resolving labels, section items and content.
Supply exactly one entry per slot to `compose`, using null for absent optional
content. Mount the result with `mount(parent, ...children)`. Reuse element
objects for identity. Mixed text and element lists use native replacement.

Bind a button with `bind(id, node, paint)`. Paint receives the initial label
and subsequent label changes. Call `present(next, true)` only for value changes
on the same screen with the same commands and slot order. A full presentation
drops old bindings. The application owns the event handlers and must wait
for its authoritative state before projecting a successful change.

Run `moon test --target js hosts/web/regions` and
`node --test hosts/web/deng-regions.test.mjs` from the SDK root.
