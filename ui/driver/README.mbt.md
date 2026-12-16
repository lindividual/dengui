# Headless semantic UI tests

Use `dengui/ui/driver` with a fresh runtime. The driver installs the screen,
checks the revision on each action, dispatches the action once, and applies
the resulting slice. The same core can still be inspected in the test.

```mbt check
///|
test "a viewport change and a real button press" {
  let app : @core.Core[Int32, Int32] = @ui.app(
    init=() => @core.pure(0),
    update=(amount, count) => @core.pure(count + amount),
    view=(count, _) => {
      let add = @ui.ui_button("add", Literal("Add"), @ui.ui_event(1))
      @ui.ui_page("home", Literal(count.to_string()), [
        @ui.stack([@ui.ui_section("actions", [Button(add)])]),
      ])
    },
  )
  let result = @driver.run(app, [
    { "cmd": "contrast", "expect": { "passed": true, "problems": [] } },
    {
      "cmd": "viewport",
      "width": 874,
      "height": 402,
      "safe_area": { "top": 0, "leading": 62, "bottom": 21, "trailing": 62 },
      "font_scale": 1.25,
      "reduce_motion": true,
      "rev": 1,
    },
    { "cmd": "activate", "id": "add", "rev": "current" },
    { "cmd": "content", "expect": { "title": { "text": "1" } } },
  ])
  assert_true(
    result
    is {
      "ok": true,
      "steps": [
        { "checked": 18, "rev": 1, .. },
        { "safe_width": 750, "safe_height": 381, .. },
        _,
        { "title": { "text": "1", .. }, .. },
      ],
      ..
    },
  )
  assert_eq(app.model(), 1)
}
```

Use `Driver::new` and `driver.command` for interactive calls. Send the
numeric revision from the most recent response. The shorthand
`"rev":"current"` is available only inside a synchronous batch.

## Advance time without sleeping

```mbt check
///|
test "reply before a deadline cancels its timer" {
  let app : @core.Core[String, String] = @ui.app(
    init=() => {
      @core.with_effect(
        "Loading",
        @core.effect_storage_get("draft", _ => Some("Restored")).with_timeout(
          500,
          () => Some("Timed out"),
        ),
      )
    },
    update=(event, _) => @core.pure(event),
    view=(title, _) => @ui.ui_page("draft", Literal(title), []),
  )
  let run = @driver.run(app, [
    { "cmd": "clock", "expect": { "next_ms": 500 } },
    { "cmd": "advance", "rev": "current", "ms": 499, "expect": { "fired": 0 } },
    {
      "cmd": "resolve",
      "rev": "current",
      "kind": "storage.get",
      "id": 1,
      "result": { "ok": true, "found": false },
    },
    {
      "cmd": "advance",
      "rev": "current",
      "ms": 1,
      "expect": { "scheduled": 0, "fired": 0 },
    },
    { "cmd": "content", "expect": { "title": { "text": "Restored" } } },
    { "cmd": "audit", "expect": { "passed": true, "settled": true } },
  ])
  assert_true(run is { "ok": true, .. }, msg=run.stringify())
}
```

See [virtual time](../../docs/agent-native-v2.md#virtual-time) for
intervals, callback limits and database checks. In reducer tests,
`@testing.TestApp::start(spec, intervals=true)` enables the same interval
schedule. By default `TestApp` leaves subscriptions under manual control.
Use `try_advance_ms` for a checked callback budget and `elapsed_ms` for
64-bit elapsed time. The legacy `now_ms` saturates at 2,147,483,647.

## Restart with in-memory records

Pass a factory that constructs a fresh core on each call. The first
`flush_storage` below completes the initial read and saves a pending
edit. A second edit is interrupted. The restarted screen recovers the
first edit when the final flush completes.

```mbt check
///|
fn notes() -> @core.Core[
  @core.Stored[String, String],
  @core.StoredEvent[String],
] {
  @ui.stored_app(
    @core.local_state("notes"),
    init=() => @core.pure(""),
    update=(text, _) => @core.pure(text),
    view=(text, _, _) => {
      @ui.ui_page("edit", Literal("Notes"), [
        @ui.stack([
          @ui.ui_section("form", [@ui.text_area("note", Literal("Draft"), text)]),
        ]),
      ])
    },
    on_input=(_, input) => {
      match input {
        Text(text) => Ok(text)
        _ => Err("expected text")
      }
    },
  )
}

///|
test "restore only acknowledged edits" {
  let result = @driver.run(
    notes(),
    [
      { "cmd": "edit", "id": "note", "value": "saved", "rev": "current" },
      { "cmd": "flush_storage", "rev": "current", "expect": { "processed": 2 } },
      { "cmd": "edit", "id": "note", "value": "pending", "rev": "current" },
      { "cmd": "restart", "rev": "current" },
      { "cmd": "flush_storage", "rev": "current", "expect": { "processed": 1 } },
      { "cmd": "control", "id": "note", "expect": { "value": "saved" } },
    ],
    restart=notes,
  )
  assert_true(result is { "ok": true, "pending_effects": 0, .. })
}
```

## Discover a command

An agent can request only the controls it can use. A button command
includes its revision. Sending the same command twice fails even if
the button looks identical after the first press.

```mbt check
///|
test "discover a command and reject an accidental repeat" {
  let app : @core.Core[Int32, Int32] = @ui.app(
    init=() => @core.pure(0),
    update=(amount, count) => @core.pure(count + amount),
    view=(count, _) => {
      let add = @ui.ui_button("add", Literal("Add"), @ui.ui_event(1))
      @ui.ui_page("home", Literal(count.to_string()), [
        @ui.stack([@ui.ui_section("buttons", [Button(add)])]),
      ])
    },
  )
  guard @driver.Driver::new(app) is Ok(driver) else { fail("missing screen") }
  let actions = driver.command({ "cmd": "actions", "role": "button" })
  guard actions is { "items": [{ "command": add, .. }], .. } else {
    fail("expected one available button")
  }
  assert_true(driver.command(add) is { "ok": true, .. })
  assert_true(driver.command(add) is { "ok": false, .. })
  assert_eq(app.model(), 1)
}
```

## Check the viewport

`viewport` sets full window dimensions in logical units. The driver
subtracts safe insets once before laying out controls. Width is required.
Omitting `safe_area` retains the previous insets. Pass an empty object to
clear them. The read-only `layout` command accepts an optional content
width for comparing breakpoints without changing the app environment.

Send `{"cmd":"viewport","width":390,"locale":"zh_Hans_CN","color_scheme":"dark"}`
to exercise [localized text](../../docs/i18n.md) and theme-dependent content.
The driver normalizes underscores to hyphens and preserves omitted settings
between steps. Its response includes `font_scale`, `reduce_motion` and
size classes computed from the remaining content area. Use
`capture web --locale ar-EG --rtl` to check the direction of rendered controls.

## Checking a shared theme

Use `contrast` on a styled screen to check the light and dark palettes
without mounting any rows. The default threshold is 4.5 for normal text
([W3C guidance](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html)).
An optional `minimum` accepts a number from 1 through 21. The driver
compares the full ratio and reports `checked`, `passed`, `worst` and
`problems`. Each finding contains the mode, the foreground and background
roles, the effective hex colors and the ratio. For a CI gate include
`"expect":{"passed":true}`. A failure keeps the color findings in the
report. An unstyled screen returns an error because the host picks its
own colors.

The [checks](./contrast.mbt) use 8-bit sRGB compositing for the shared
text, tinted list selections, hero subtitle, button and optional ring
backgrounds. They cover possible combinations regardless of the current
content. System colors, custom views, antialiasing, artwork and actual
screen-reader behavior still need host-level checks. The command adds no
validation or color calculations to normal UI updates.

Use `viewport` to change the presentation of an [adaptive detail](./fixtures/detail.mbt).
In a split layout `state` returns `split: true`. Both panes are interactive.
The default `rows` reads the detail. Use the `page_row_source` as the
explicit `key` for page rows. `content` accepts `pane` set to `page` or
`detail`. On a compact screen a modal hides all page controls and
selection metadata. See the [runnable script](./fixtures/detail.steps.json)
for an example of reselecting and closing across a resize.

Use `expect` to check fields in the response. Objects match the supplied
keys recursively. Arrays must match in length and order. For example, a
failed check for `{"groups":[{"columns":2}]}` can return the JSON Pointer
`/groups/0/columns`. A missing key differs from a key with a null value.
The check runs after the command and never repeats or rolls back an action.
An invalid non-object `expect` fails before executing the command.

Each batch stops at its first error and includes the zero-based
`failed_step` in its report. The driver reports pending effects and
active subscriptions without running host services. Read `requests` (optionally
filtered by `type` and `kind`) to obtain operation IDs, kinds, `next_offset`,
and safe correlation metadata (`timeout_id`, `parent_id`, `ms`, HTTP `method`)
without their payloads or keys. Supply synthetic results to one live handler
with `resolve`. Pass `strings` to `Driver::new` or `run` to resolve
`UiText::Key` values into `"text"`, and run `{"cmd":"explore"}` for a
read-only bounded state-graph audit. See the
[service simulation](../../docs/agent-native-v2.md#simulating-a-service)
and the [project guide](../../docs/projects.md) for CLI commands.
