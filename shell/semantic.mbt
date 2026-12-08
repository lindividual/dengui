///|
/// Semantic shell bridge: the native-control counterpart to the canvas
/// display-list path.
///
/// The app remains the owner of the model and all effects. This bridge
/// reconciles the app's pure view tree into ops at pull time, resolves
/// backend handler ids back into typed messages, and routes those messages
/// through the app-supplied dispatcher. It deliberately knows nothing about
/// widgets beyond the core protocol.
pub struct SemanticShell[Msg] {
  view : () -> Array[@core.Node[Msg]]
  dispatch : (Msg) -> Unit
  key_handler : (String) -> Unit
  input_focus_handler : () -> Unit
  reconciler : @core.Reconciler[Msg]
  priv mut input_seq : Int64
  priv mut automation_cache_generation : Int64
  priv mut automation_cache_frame_seq : Int64
  priv mut automation_cache_nodes : Array[@core.Node[Msg]]?
  priv mut automation_cache_full_json : String?
  priv mut automation_cache_scoped_key : String
  priv mut automation_cache_scoped_json : String?
}

///|
pub fn[Msg] SemanticShell::new(
  view : () -> Array[@core.Node[Msg]],
  dispatch : (Msg) -> Unit,
  key~ : (String) -> Unit = fn(_name) { () },
  input_focused~ : () -> Unit = fn() { () },
) -> SemanticShell[Msg] {
  {
    view,
    dispatch,
    key_handler: key,
    input_focus_handler: input_focused,
    reconciler: @core.Reconciler::new(),
    input_seq: 0L,
    automation_cache_generation: -1L,
    automation_cache_frame_seq: -1L,
    automation_cache_nodes: None,
    automation_cache_full_json: None,
    automation_cache_scoped_key: "",
    automation_cache_scoped_json: None,
  }
}

///|
/// Type-erased registration. Apps differ in their message type, but one
/// process still exports one C ABI surface; the registration stores only
/// the operations that surface needs.
priv struct SemanticRegistration {
  ops_json : () -> String
  event : (Int32, String) -> Unit
  key : (String) -> Unit
  input_focused : () -> Unit
  automation_tree_json : () -> String
  automation_tree_scoped_json : (String, Int32) -> String
  automation_diff_json : () -> String
  layout_json : (Double, Double) -> String
  action : (String, String, String) -> Bool
}

///|
let semantic_current : Ref[SemanticRegistration?] = { val: None, }

///|
/// Register one semantic app for the process. Registration is always a
/// dirty event: the backend has not mirrored this tree yet, even if the
/// canvas shell already consumed the process's initial dirty bit.
pub fn[Msg] register_semantic(shell : SemanticShell[Msg]) -> Unit {
  semantic_current.val = Some({
    ops_json: fn() { shell.ops_json() },
    event: fn(handler_id, payload) { shell.event(handler_id, payload) },
    key: fn(name) { shell.key(name) },
    input_focused: fn() { shell.input_focused() },
    automation_tree_json: fn() { shell.automation_tree_json() },
    automation_tree_scoped_json: fn(test_id, depth) {
      shell.automation_tree_scoped_json(test_id, depth)
    },
    automation_diff_json: {
      // Stateful baseline: each diff compares against the tree the
      // previous diff query saw, then advances. The first query after
      // registration diffs against empty — everything is "added".
      let last_tree : Ref[Array[@core.Node[Msg]]?] = { val: None, }
      fn() {
        let nodes = shell.automation_nodes()
        let old = match last_tree.val {
          Some(tree) => tree
          None => []
        }
        let diff = @core.automation_diff_json(old, nodes)
        last_tree.val = Some(nodes)
        diff
      }
    },
    layout_json: fn(width, height) { shell.layout_json(width, height) },
    action: fn(test_id, event, payload) {
      shell.action(test_id, event, payload)
    },
  })
  register_ui_tree_provider(fn(test_id, depth) {
    semantic_automation_tree_scoped_json(test_id, depth)
  })
  register_ui_diff_provider(fn() { semantic_automation_diff_json() })
  register_ui_layout_provider(fn(width, height) {
    semantic_layout_json(width, height)
  })
  register_ui_action_handler(fn(test_id, event, payload) {
    semantic_action(test_id, event, payload)
  })
  invalidate()
}

///|
/// Convenience composition root helper. Returns the typed shell so tests
/// and embedders can still inspect it after registration.
pub fn[Msg] register_semantic_app(
  view : () -> Array[@core.Node[Msg]],
  dispatch : (Msg) -> Unit,
  key~ : (String) -> Unit = fn(_name) { () },
  input_focused~ : () -> Unit = fn() { () },
) -> SemanticShell[Msg] {
  let shell = SemanticShell::new(view, dispatch, key~, input_focused~)
  register_semantic(shell)
  shell
}

///|
/// Re-render the current pure tree and diff it against the retained mirror
/// instances. Re-rendering at pull time is deliberate: handler ids must
/// describe the tree the backend is about to see.
pub fn[Msg] SemanticShell::ops(self : SemanticShell[Msg]) -> Array[@core.Op] {
  let ops : Array[@core.Op] = []
  self.reconciler.render((self.view)(), 0, ops)
  ops
}

///|
pub fn[Msg] SemanticShell::ops_json(self : SemanticShell[Msg]) -> String {
  let ops = self.ops()
  let seq = note_frame_pull_begin()
  let json = @core.ops_document_json_with_input_seq(ops, seq, self.input_seq)
  note_frame_pull_end(seq, payload=json, output_items=ops.length())
  json
}

///|
/// Pull the current semantic op batch. Like the canvas frame pull, this
/// consumes the shared dirty bit; observation/debugging should not call it.
pub fn semantic_ops_json() -> String {
  dirty.val = false
  match semantic_current.val {
    Some(current) => (current.ops_json)()
    None => "{\"version\":1,\"seq\":0,\"ops\":[]}"
  }
}

///|
/// Versioned, agent-facing semantic tree. Unlike the canvas frame query,
/// this is independent of pixels, layout and backend rasterization.
fn[Msg] SemanticShell::automation_nodes(
  self : SemanticShell[Msg],
) -> Array[@core.Node[Msg]] {
  if self.automation_cache_generation != paint_probe.view_generation ||
    self.automation_cache_frame_seq != paint_probe.frame_seq {
    self.automation_cache_nodes = Some((self.view)())
    self.automation_cache_generation = paint_probe.view_generation
    self.automation_cache_frame_seq = paint_probe.frame_seq
    self.automation_cache_full_json = None
    self.automation_cache_scoped_key = ""
    self.automation_cache_scoped_json = None
  }
  match self.automation_cache_nodes {
    Some(nodes) => nodes
    None => []
  }
}

///|
pub fn[Msg] SemanticShell::automation_tree_json(
  self : SemanticShell[Msg],
) -> String {
  let nodes = self.automation_nodes()
  match self.automation_cache_full_json {
    Some(json) => json
    None => {
      let json = @core.automation_tree_json(
        nodes,
        backend=platform_backend_or("semantic"),
      )
      self.automation_cache_full_json = Some(json)
      json
    }
  }
}

///|
pub fn[Msg] SemanticShell::automation_tree_scoped_json(
  self : SemanticShell[Msg],
  test_id : String,
  depth : Int32,
) -> String {
  let nodes = self.automation_nodes()
  let cache_key = test_id + "\u0000" + depth.to_string()
  if self.automation_cache_scoped_key == cache_key {
    match self.automation_cache_scoped_json {
      Some(json) => return json
      None => ()
    }
  }
  let json = @core.automation_tree_scoped_json(
    nodes,
    test_id~,
    depth~,
    backend=platform_backend_or("semantic"),
  )
  self.automation_cache_scoped_key = cache_key
  self.automation_cache_scoped_json = Some(json)
  json
}

///|
pub fn semantic_automation_tree_json() -> String {
  match semantic_current.val {
    Some(current) => (current.automation_tree_json)()
    None => "{\"version\":1,\"backend\":\"semantic\",\"tree\":[]}"
  }
}

///|
pub fn semantic_automation_tree_scoped_json(
  test_id : String,
  depth : Int32,
) -> String {
  match semantic_current.val {
    Some(current) => (current.automation_tree_scoped_json)(test_id, depth)
    None => "{\"version\":1,\"backend\":\"semantic\",\"tree\":[]}"
  }
}

///|
pub fn semantic_automation_diff_json() -> String {
  match semantic_current.val {
    Some(current) => (current.automation_diff_json)()
    None => "{\"version\":1,\"changes\":[]}"
  }
}

///|
fn[Msg] layout_box_json(box : @core.Box[Msg], path : String) -> Json {
  let children : Array[Json] = []
  for i, child in box.children {
    children.push(layout_box_json(child, path + "/" + i.to_string()))
  }
  {
    "path": path,
    "kind": @core.kind_name(box.node.kind),
    "key": box.node.key,
    "test_id": @core.node_test_id(box.node),
    "text": box.node.text,
    "x": box.x,
    "y": box.y,
    "w": box.w,
    "h": box.h,
    "content_h": box.content_h,
    "scrolled_by": box.scrolled_by,
    "children": Json::array(children),
  }
}

///|
/// Layout is a framework-level semantic geometry projection, computed by
/// the same pure layout engine used by canvas. It is not a native SwiftUI
/// measurement probe; the docs call this out so agents do not confuse it
/// with platform truth. It is still the right stable contract for layout
/// regression assertions.
pub fn[Msg] SemanticShell::layout_json(
  self : SemanticShell[Msg],
  width : Double,
  height : Double,
) -> String {
  let nodes = (self.view)()
  let roots : Array[Json] = []
  let mut y = 0.0
  for i, node in nodes {
    let wants_fill = {
      let mut found = false
      for p in node.props {
        if p is @core.Prop::Height(@core.Size::Fill) {
          found = true
        }
      }
      found
    }
    let box = if wants_fill && height > 0.0 {
      @core.layout(
        node,
        0.0,
        y,
        width,
        measure,
        height_override=height,
        height_basis=height,
      )
    } else {
      @core.layout(node, 0.0, y, width, measure, height_basis=height)
    }
    roots.push(layout_box_json(box, "/" + i.to_string()))
    y = y + box.h
  }
  Json::object({
    "version": 1,
    "backend": "semantic",
    "coordinate_space": "logical",
    "measurement": "host_when_linked_or_stub_in_headless_tests",
    "viewport": { "width": width, "height": height },
    "tree": Json::array(roots),
  }).stringify()
}

///|
pub fn semantic_layout_json(width : Double, height : Double) -> String {
  match semantic_current.val {
    Some(current) => (current.layout_json)(width, height)
    None =>
      "{\"version\":1,\"backend\":\"semantic\",\"viewport\":{\"width\":0,\"height\":0},\"tree\":[]}"
  }
}

///|
fn event_from_name(name : String) -> @core.Event? {
  match name {
    "click" => Some(@core.Event::Click)
    "input" => Some(@core.Event::Input)
    "submit" => Some(@core.Event::Submit)
    "hover" => Some(@core.Event::Hover)
    "scroll" => Some(@core.Event::Scroll)
    "viewport" => Some(@core.Event::Viewport)
    _ => None
  }
}

///|
/// Resolve and perform one semantic action against the current pure tree.
/// Agents address stable intent (`test_id` + event), never coordinates.
pub fn[Msg] SemanticShell::action(
  self : SemanticShell[Msg],
  test_id : String,
  event_name : String,
  payload : String,
) -> Bool {
  let event = match event_from_name(event_name) {
    Some(event) => event
    None => return false
  }
  let nodes = self.automation_nodes()
  let handler = @core.handler_for_test_id(nodes, test_id, event)
  let msg = match handler {
    Some(@core.Handler::Simple(msg)) => Some(msg)
    Some(@core.Handler::Text(f)) => Some(f(payload))
    Some(@core.Handler::Bool(f)) =>
      Some(f(payload == "true" || payload == "1" || payload == ""))
    Some(@core.Handler::Number(f)) =>
      Some(f(@core.event_number_payload(payload)))
    None => None
  }
  match msg {
    Some(m) => {
      note_shell_enter("ui_action:" + event_name)
      (self.dispatch)(m)
      invalidate()
      note_shell_exit("ui_action:" + event_name)
      true
    }
    None => false
  }
}

///|
pub fn semantic_action(
  test_id : String,
  event_name : String,
  payload : String,
) -> Bool {
  match semantic_current.val {
    Some(current) => (current.action)(test_id, event_name, payload)
    None => false
  }
}

///|
/// Resolve one backend event to its typed message and commit it through
/// the app's dispatcher. Stale handler ids are ignored, matching Runtime's
/// event-round-trip contract.
pub fn[Msg] SemanticShell::event(
  self : SemanticShell[Msg],
  handler_id : Int32,
  payload : String,
) -> Unit {
  let is_input = match self.reconciler.handler_event(handler_id) {
    Some(@core.Event::Input) => true
    _ => false
  }
  let msg = match self.reconciler.handler(handler_id) {
    Some(@core.Handler::Simple(msg)) => Some(msg)
    Some(@core.Handler::Text(f)) => Some(f(payload))
    Some(@core.Handler::Bool(f)) =>
      Some(f(payload == "true" || payload == "1"))
    Some(@core.Handler::Number(f)) =>
      Some(f(@core.event_number_payload(payload)))
    None => None
  }
  match msg {
    Some(m) => {
      if is_input {
        self.input_seq = self.input_seq + 1L
      }
      note_shell_enter("semantic_event")
      (self.dispatch)(m)
      invalidate()
      note_shell_exit("semantic_event")
    }
    None => ()
  }
}

///|
pub fn semantic_event(handler_id : Int32, payload : String) -> Unit {
  match semantic_current.val {
    Some(current) => (current.event)(handler_id, payload)
    None => ()
  }
}

///|
/// High-level keys are application policy, not widget events. The app
/// supplies the mapping when it has one; demos with no semantic keybinding
/// simply leave the default no-op handler.
pub fn[Msg] SemanticShell::key(
  self : SemanticShell[Msg],
  name : String,
) -> Unit {
  note_shell_enter("semantic_key")
  (self.key_handler)(name)
  invalidate()
  note_shell_exit("semantic_key")
}

///|
pub fn semantic_key(name : String) -> Unit {
  match semantic_current.val {
    Some(current) => (current.key)(name)
    None => ()
  }
}

///|
pub fn[Msg] SemanticShell::input_focused(self : SemanticShell[Msg]) -> Unit {
  note_shell_enter("semantic_input_focus")
  (self.input_focus_handler)()
  invalidate()
  note_shell_exit("semantic_input_focus")
}

///|
pub fn semantic_input_focused() -> Unit {
  match semantic_current.val {
    Some(current) => (current.input_focused)()
    None => ()
  }
}
