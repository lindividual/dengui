///|
/// The generic macOS shell bridge: framework-owned mechanism, app-owned policy.
///
/// The demo-era bridge hardwired one concrete app into the FFI exports.
/// That does not scale — exported symbols are process-global, but which
/// app they serve is a registration decision. This package owns:
///   - the FFI boundary (measure, frame protocol, exported entry points)
///   - dirty tracking (when the shell needs to pull a fresh frame)
/// The app owns: everything semantic — what a tap means, what a key does.
///
/// One app per process is not a limitation but a fact of the platform:
/// a desktop binary hosts one UI. The registry exists exactly once.

///|
/// Implemented by the concrete application. Every method mutates state
/// and nothing more — frame production is pull-based, so the shell's
/// event loop stays trivially correct no matter which entry mutated
/// the model (including async callbacks with no shell-visible entry).
pub(open) trait ShellApp {
  fn tap(Self, Double, Double) -> Unit
  fn wheel(Self, Double, Double, Double, Double) -> Unit
  /// Move the pointer without a button press. Returns true when a hover
  /// transition dispatched an app message; dead-space motion must not
  /// invalidate a frame at pointer frequency.
  fn pointer_move(Self, Double, Double) -> Bool
  fn input(Self, String) -> Unit
  fn submit(Self) -> Unit
  /// Semantic key events: "enter", "shift+enter", "cmd+enter", "escape".
  /// The shell decides what is intercepted; the app decides what it means.
  fn key(Self, String) -> Unit
  /// The native input overlay became first responder. Apps use this
  /// to activate composer-centered interactions (AskDock expansion).
  fn input_focused(Self) -> Unit
  /// Produce the frame. Measure is injected per-call because it is an
  /// FFI import of this package — apps must not need to know it exists.
  fn render(
    Self,
    Double,
    Double,
    (String, Double, Bool, Double) -> (Double, Double),
  ) -> @core.Frame
}

///|
let current : Ref[&ShellApp?] = { val: None, }

///|
let dirty : Ref[Bool] = { val: true, }

///|
/// Registration happens once at startup, before the shell loop runs.
pub fn register(app : &ShellApp) -> Unit {
  current.val = Some(app)
}

///|
/// Mark the frame stale. Public because async event sources (streaming
/// replies, timers) mutate the model without any shell-visible entry —
/// the shell's only correct design is pulling when dirty.
pub fn invalidate() -> Unit {
  let was_dirty = dirty.val
  dirty.val = true
  note_invalidate(was_dirty)
}

///|
/// Render a CanvasApp and apply any geometry facts queued by that render.
/// Native entries share this wrapper so viewport readback cannot depend on
/// each demo remembering to invalidate after the drain.
pub fn[Model, Msg] render_canvas_frame(
  canvas : @core.CanvasApp[Model, Msg],
  width : Double,
  height : Double,
  measure : (String, Double, Bool, Double) -> (Double, Double),
) -> @core.Frame {
  if observing_frame.val {
    return canvas.render_observation(width, measure, height~)
  }
  let frame = canvas.render(width, measure, height~)
  if canvas.drain_viewport_events() {
    invalidate()
  }
  frame
}

///|
// The shell measures text through CoreText. Fixed-point packing:
// width×64 in the high 32 bits, height×64 in the low 32 bits.
#borrow(text)
extern "C" fn measure_raw(
  text : String,
  size : Double,
  bold : Int32,
  max_w : Double,
) -> Int64 = "deng_measure_text"

///|
fn measure(
  text : String,
  size : Double,
  bold : Bool,
  max_w : Double,
) -> (Double, Double) {
  let b = if bold { 1 } else { 0 }
  let packed = measure_raw(text, size, b, max_w)
  let w64 = (packed >> 32).to_int()
  let h64 = (packed & 0xffffffffL).to_int()
  (w64.to_double() / 64.0, h64.to_double() / 64.0)
}

///|
fn with_app(name : String, f : (&ShellApp) -> Unit) -> Unit {
  note_shell_enter(name)
  match current.val {
    Some(app) => {
      f(app)
      // Every shell-visible event is a potential mutation. Route through
      // invalidate rather than assigning the flag directly so the probe
      // sees the same dirty-transition contract as async invalidations.
      invalidate()
    }
    None => ()
  }
  note_shell_exit(name)
}

///|
/// The shell knows the window size; the debug bridge does not. Cache
/// the most recent frame size so frame queries render what the window
/// actually shows.
let last_size : Ref[(Double, Double)] = { val: (520.0, 680.0), }

///|
pub fn handle_frame(width : Double, height : Double) -> String {
  match current.val {
    Some(app) => {
      let seq = note_frame_pull_begin()
      dirty.val = false
      last_size.val = (width, height)
      let frame = app.render(width, height, measure)
      let json = @core.frame_json(frame, seq~)
      note_frame_pull_end(
        seq,
        payload=json,
        output_items=frame.commands.length(),
      )
      json
    }
    None => "{\"seq\":0,\"commands\":[],\"input\":null}"
  }
}

///|
/// Frame queries are synchronous observation, not presentation. While one is
/// rendering, canvas wrappers suppress geometry-fact generation so querying
/// pixels cannot overwrite host geometry or mutate the model as a side effect.
let observing_frame : Ref[Bool] = { val: false, }

///|
/// Render at the cached size WITHOUT clearing the dirty flag: a debug
/// frame query is observation, not consumption — the shell must still
/// repaint real changes on its own schedule.
pub fn render_frame_cached() -> String {
  let (w, h) = last_size.val
  observing_frame.val = true
  let json = match current.val {
    Some(app) => @core.frame_json(app.render(w, h, measure), seq=0L)
    None => "{\"seq\":0,\"commands\":[],\"input\":null}"
  }
  observing_frame.val = false
  json
}

///|
/// Whether the model changed since the last frame pull. The shell
/// checks this after every event-loop wake — cheap, and correct for
/// updates that arrive with no shell-visible cause (async streaming).
pub fn is_dirty() -> Int32 {
  if dirty.val {
    1
  } else {
    0
  }
}

///|
pub fn handle_tap(x : Double, y : Double) -> Unit {
  with_app("tap", fn(app) { app.tap(x, y) })
}

///|
pub fn handle_pointer_move(x : Double, y : Double) -> Bool {
  note_shell_enter("pointer_move")
  let consumed = match current.val {
    Some(app) => app.pointer_move(x, y)
    None => false
  }
  if consumed {
    invalidate()
  }
  note_shell_exit("pointer_move")
  consumed
}

///|
pub fn handle_wheel(
  x : Double,
  y : Double,
  delta_x : Double,
  delta_y : Double,
) -> Unit {
  with_app("wheel", fn(app) { app.wheel(x, y, delta_x, delta_y) })
}

///|
pub fn handle_input(text : String) -> Unit {
  with_app("input", fn(app) { app.input(text) })
}

///|
pub fn handle_submit() -> Unit {
  with_app("submit", fn(app) { app.submit() })
}

///|
pub fn handle_key(name : String) -> Unit {
  with_app("key", fn(app) { app.key(name) })
}

///|
pub fn handle_input_focused() -> Unit {
  with_app("input_focused", fn(app) { app.input_focused() })
}

///|
/// Register the backend-independent automation projection for a canvas app.
/// The projection still comes from the same pure semantic node tree; the
/// backend field is resolved from host-reported platform facts at query time.
/// Registration is explicit because the type-erased ShellApp trait cannot
/// recover the app's concrete message type.
pub fn[Model, Msg] register_canvas_automation(
  canvas : @core.CanvasApp[Model, Msg],
) -> Unit {
  let cache_generation : Ref[Int64] = { val: -1L, }
  let cache_frame_seq : Ref[Int64] = { val: -1L, }
  let cache_nodes : Ref[Array[@core.Node[Msg]]?] = { val: None, }
  let cache_scoped_key : Ref[String] = { val: "", }
  let cache_scoped_json : Ref[String?] = { val: None, }
  fn current_nodes() -> Array[@core.Node[Msg]] {
    if cache_generation.val != paint_probe.view_generation ||
      cache_frame_seq.val != paint_probe.frame_seq {
      cache_nodes.val = Some((canvas.view)(canvas.model))
      cache_generation.val = paint_probe.view_generation
      cache_frame_seq.val = paint_probe.frame_seq
      cache_scoped_key.val = ""
      cache_scoped_json.val = None
    }
    match cache_nodes.val {
      Some(nodes) => nodes
      None => []
    }
  }

  register_ui_tree_provider(fn(test_id, depth) {
    let nodes = current_nodes()
    let cache_key = test_id + "\u0000" + depth.to_string()
    if cache_scoped_key.val == cache_key {
      match cache_scoped_json.val {
        Some(json) => return json
        None => ()
      }
    }
    let json = @core.automation_tree_scoped_json(
      nodes,
      test_id~,
      depth~,
      backend=platform_backend_or("canvas"),
    )
    cache_scoped_key.val = cache_key
    cache_scoped_json.val = Some(json)
    json
  })
  let last_tree : Ref[Array[@core.Node[Msg]]?] = { val: None, }
  register_ui_diff_provider(fn() {
    let nodes = current_nodes()
    let old = match last_tree.val {
      Some(tree) => tree
      None => []
    }
    let diff = @core.automation_diff_json(old, nodes)
    last_tree.val = Some(nodes)
    diff
  })
}
