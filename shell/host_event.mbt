///|
/// Host-originated asynchronous events.
///
/// UI events describe user interaction with the semantic tree. Host events are
/// deliberately different: the payload is opaque to the framework because only
/// the application knows whether it is an HTTP response, an authorization
/// result, a restored session, or another platform fact. The shell guarantees
/// transport ordering and invalidation; the application owns decoding.
let host_event_handler : Ref[((String) -> Unit)?] = { val: None, }

///|
/// Low-frequency host events are expected to be rare before application
/// registration, but dropping them would make startup ordering a hidden
/// requirement. Keep them until the handler appears, then flush in FIFO order.
let pending_host_events : Ref[Array[String]] = { val: [], }

///|
fn dispatch_host_event(payload : String) -> Unit {
  match host_event_handler.val {
    Some(handler) => {
      note_shell_enter("host_event")
      handler(payload)
      invalidate()
      note_shell_exit("host_event")
    }
    None => pending_host_events.val.push(payload)
  }
}

///|
/// Register the application decoder/dispatcher. Registration flushes events
/// that arrived before the application composition root finished initializing.
pub fn register_host_event_handler(handler : (String) -> Unit) -> Unit {
  host_event_handler.val = Some(handler)
  let pending = pending_host_events.val
  pending_host_events.val = []
  for payload in pending {
    dispatch_host_event(payload)
  }
}

///|
/// MoonBit-side entry used by host FFI wrappers and by tests. The payload is
/// passed through unchanged; JSON parsing and schema validation belong to the
/// application so this channel does not become a debug-command dialect.
pub fn host_event(payload : String) -> Unit {
  dispatch_host_event(payload)
}
