# Host events v0

Host events carry asynchronous platform facts into the same MoonBit state
machine as semantic UI events: HTTP responses, authorization results, restored
sessions, and other application-defined service callbacks.

They are not debug commands. The channel is available in release builds, does
not require `DENGUI_DEBUG_PORT`, and does not interpret the payload.

## Contract

- The payload is an opaque string. JSON is expected in practice, but schema,
  versioning, and error handling belong to the application.
- Hosts enqueue events on the same owner-thread queue as UI events. Within one
  process, events cross into MoonBit in enqueue order.
- Delivery is in-process and at-most-once. This is not a durable queue; an app
  that needs persistence must model that in its own service protocol.
- Events that arrive before handler registration are buffered in MoonBit and
  flushed in FIFO order when registration occurs.
- After a handler runs, the shell invalidates exactly as it does for semantic
  UI events, so the next pull/render observes the new model.

## MoonBit application API

```moonbit
@shell.register_host_event_handler(fn(payload) {
  // decode payload, then dispatch typed application messages
})
```

The production FFI export is:

```c
void deng_host_event(const uint16_t *payload);
```

MoonBit currently requires `#export_name` functions to live in the foreign-library entry package. The iOS packaging scaffold generates this forwarding
shim automatically when the application entry does not already export it:

```moonbit
#export_name("deng_host_event")
pub fn deng_host_event(payload : String) -> Unit {
  @shell.host_event(payload)
}
```

## Host API

iOS semantic host:

```swift
sendHostEvent(json) // safe from any thread; marshalled through MoonbitRuntime
```

macOS semantic host:

```swift
sendHostEvent(json) // marshalled to the main-thread owner of MoonBit FFI
```

Android Compose host:

```kotlin
dengCore.postHostEvent(json) // FIFO with UI events on the core thread
```

Hosts own thread marshalling. Applications and service bridges must not call
MoonBit FFI directly from arbitrary callback threads.

## Validation example

`demos/todo` registers a host-event handler that appends the payload as a todo item. The iOS semantic shell has an explicitly configured smoke hook for
simulator validation:

```bash
./hosts/ios/build.sh todo semantic
xcrun simctl install booted dist/ios/todo-semantic/dengui-demo.app
SIMCTL_CHILD_DENGUI_DEBUG_PORT=47654 \
SIMCTL_CHILD_DENGUI_HOST_EVENT_SMOKE='host event works' \
  xcrun simctl launch booted org.moonbit.dengui.demo
```

The event is delivered through the production host-event path. The debug port
is used only to observe the resulting `ui_tree`/state during the smoke test.
