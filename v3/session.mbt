///|
/// Configurable policy severity for strong-AI headless auditing.
#derive(Eq, Debug)
pub(all) enum PolicyLevel {
  Off
  Warning
  Error
}

///|
/// Configurable structural, UX, and accessibility audit policy.
#derive(Eq, Debug)
pub(all) struct AuditPolicy {
  max_depth : Int32
  max_nodes : Int32
  depth_level : PolicyLevel
  nodes_level : PolicyLevel
  a11y_level : PolicyLevel
}

///|
pub fn AuditPolicy::default() -> AuditPolicy {
  {
    max_depth: 24,
    max_nodes: 2000,
    depth_level: PolicyLevel::Warning,
    nodes_level: PolicyLevel::Warning,
    a11y_level: PolicyLevel::Error,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct AuditFinding {
  code : String
  severity : PolicyLevel
  message : String
  path : String
}

///|
pub fn AuditFinding::to_json(self : AuditFinding) -> @json.Json {
  let sev = match self.severity {
    Off => "off"
    Warning => "warning"
    Error => "error"
  }
  @json.Json::object({
    "code": @json.Json::string(self.code),
    "severity": @json.Json::string(sev),
    "message": @json.Json::string(self.message),
    "path": @json.Json::string(self.path),
  })
}

///|
#derive(Eq, Debug)
pub(all) struct AuditReport {
  findings : Array[AuditFinding]
  node_count : Int32
  max_depth : Int32
}

///|
pub fn AuditReport::error_count(self : AuditReport) -> Int32 {
  let mut count = 0
  for f in self.findings {
    if f.severity == PolicyLevel::Error {
      count += 1
    }
  }
  count
}

///|
pub fn AuditReport::warning_count(self : AuditReport) -> Int32 {
  let mut count = 0
  for f in self.findings {
    if f.severity == PolicyLevel::Warning {
      count += 1
    }
  }
  count
}

///|
pub fn AuditReport::ok(self : AuditReport) -> Bool {
  self.error_count() == 0
}

///|
pub fn AuditReport::to_json(self : AuditReport) -> @json.Json {
  @json.Json::object({
    "ok": @json.Json::boolean(self.ok()),
    "node_count": @json.Json::number(self.node_count.to_double()),
    "max_depth": @json.Json::number(self.max_depth.to_double()),
    "findings": @json.Json::array(self.findings.map(AuditFinding::to_json)),
  })
}

///|
fn has_a11y_label(modifiers : Array[@wire_v3.Modifier]) -> Bool {
  for m in modifiers {
    match m {
      @wire_v3.Modifier::A11y(sem) =>
        match sem.label {
          Some(s) if s != "" => return true
          _ => ()
        }
      _ => ()
    }
  }
  false
}

///|
fn audit_walk(
  node : @wire_v3.Node,
  depth : Int32,
  path : String,
  policy : AuditPolicy,
  findings : Array[AuditFinding],
  counts : (Ref[Int32], Ref[Int32]),
) -> Unit {
  let (total_ref, max_depth_ref) = counts
  total_ref.val += 1
  if depth > max_depth_ref.val {
    max_depth_ref.val = depth
  }
  // Accessibility checks
  if policy.a11y_level != PolicyLevel::Off {
    match node.kind {
      @wire_v3.NodeKind::Button(label, _, _) =>
        if label == "" && !has_a11y_label(node.modifiers) {
          findings.push({
            code: "a11y.button_missing_label",
            severity: policy.a11y_level,
            message: "Button has empty label and no A11y semantics label",
            path,
          })
        }
      @wire_v3.NodeKind::Image(_, alt) =>
        if alt == "" && !has_a11y_label(node.modifiers) {
          findings.push({
            code: "a11y.image_missing_alt",
            severity: policy.a11y_level,
            message: "Image has empty alt text and no A11y semantics label",
            path,
          })
        }
      _ => ()
    }
  }
  // Structural hard error: duplicate explicit sibling keys
  let seen_keys : Map[String, Bool] = Map([])
  for i = 0; i < node.children.length(); i = i + 1 {
    let child = node.children[i]
    let child_path = "\{path}/\{child.kind.tag()}[\{i}]"
    match child.key {
      Some(k) =>
        if seen_keys.contains(k) {
          findings.push({
            code: "tree.duplicate_key",
            severity: PolicyLevel::Error,
            message: "Duplicate sibling key '\{k}'",
            path: child_path,
          })
        } else {
          seen_keys[k] = true
        }
      None => ()
    }
    audit_walk(child, depth + 1, child_path, policy, findings, counts)
  }
}

///|
/// Run configurable structural, UX, and accessibility audit over a primitive tree.
pub fn audit_node(
  root : @wire_v3.Node,
  policy~ : AuditPolicy = AuditPolicy::default(),
) -> AuditReport {
  let findings : Array[AuditFinding] = []
  let total_ref : Ref[Int32] = { val: 0, }
  let max_depth_ref : Ref[Int32] = { val: 0, }
  audit_walk(
    root,
    1,
    root.kind.tag(),
    policy,
    findings,
    (total_ref, max_depth_ref),
  )
  if policy.depth_level != PolicyLevel::Off &&
    max_depth_ref.val > policy.max_depth {
    findings.push({
      code: "ux.max_depth",
      severity: policy.depth_level,
      message: "Tree depth \{max_depth_ref.val} exceeds policy limit \{policy.max_depth}",
      path: root.kind.tag(),
    })
  }
  if policy.nodes_level != PolicyLevel::Off && total_ref.val > policy.max_nodes {
    findings.push({
      code: "ux.max_nodes",
      severity: policy.nodes_level,
      message: "Node count \{total_ref.val} exceeds policy limit \{policy.max_nodes}",
      path: root.kind.tag(),
    })
  }
  { findings, node_count: total_ref.val, max_depth: max_depth_ref.val, }
}

///|
fn find_node_by_test_id(
  node : @wire_v3.Node,
  target : String,
) -> @wire_v3.Node? {
  for m in node.modifiers {
    match m {
      @wire_v3.Modifier::TestId(id) if id == target => return Some(node)
      _ => ()
    }
  }
  for child in node.children {
    match find_node_by_test_id(child, target) {
      Some(found) => return Some(found)
      None => ()
    }
  }
  None
}

///|
fn contains_text(node : @wire_v3.Node, needle : String) -> Bool {
  match node.kind {
    @wire_v3.NodeKind::Text(t) if t.contains(needle) => return true
    @wire_v3.NodeKind::Button(l, _, _) if l.contains(needle) => return true
    _ => ()
  }
  for child in node.children {
    if contains_text(child, needle) {
      return true
    }
  }
  false
}

///|
fn has_enabled_button(node : @wire_v3.Node, action : String) -> Bool {
  match node.kind {
    @wire_v3.NodeKind::Button(_, act, disabled) if act == action && !disabled =>
      return true
    _ => ()
  }
  for modifier in node.modifiers {
    match modifier {
      @wire_v3.Modifier::OnTap(act) if act == action => return true
      _ => ()
    }
  }
  for child in node.children {
    if has_enabled_button(child, action) {
      return true
    }
  }
  false
}

///|
fn has_enabled_input(node : @wire_v3.Node, action : String) -> Bool {
  match node.kind {
    @wire_v3.NodeKind::Input(_, _, act, _, disabled, _) if act == action &&
      !disabled => return true
    _ => ()
  }
  for child in node.children {
    if has_enabled_input(child, action) {
      return true
    }
  }
  false
}

///|
fn has_enabled_submit(node : @wire_v3.Node, action : String) -> Bool {
  match node.kind {
    @wire_v3.NodeKind::Input(_, _, _, _, disabled, submit) if submit == action &&
      !disabled => return true
    _ => ()
  }
  for child in node.children {
    if has_enabled_submit(child, action) {
      return true
    }
  }
  false
}

///|
fn has_draggable(node : @wire_v3.Node, payload : String) -> Bool {
  for m in node.modifiers {
    match m {
      @wire_v3.Modifier::Draggable(p) if p == payload => return true
      _ => ()
    }
  }
  for child in node.children {
    if has_draggable(child, payload) {
      return true
    }
  }
  false
}

///|
fn has_drop_target(node : @wire_v3.Node, action : String) -> Bool {
  for m in node.modifiers {
    match m {
      @wire_v3.Modifier::DropTarget(act) if act == action => return true
      _ => ()
    }
  }
  for child in node.children {
    if has_drop_target(child, action) {
      return true
    }
  }
  false
}

///|
/// Headless strong-AI verification session with virtual clock, semantic
/// interaction guards, deterministic forking, and Policy auditing.
#warnings("-pub_struct_all_private")
pub struct Session[Model, Event] {
  priv app : App[Model, Event]
  priv mut now_ms : Int64
  priv mut last_frame : Frame
}

///|
pub fn[Model, Event] Session::start(
  app : App[Model, Event],
) -> Session[Model, Event] {
  let initial = app.snapshot()
  { app, now_ms: app.environment().now_ms, last_frame: initial, }
}

///|
pub fn[Model, Event] Session::app(
  self : Session[Model, Event],
) -> App[Model, Event] {
  self.app
}

///|
pub fn[Model, Event] Session::now_ms(self : Session[Model, Event]) -> Int64 {
  self.now_ms
}

///|
pub fn[Model, Event] Session::last_frame(self : Session[Model, Event]) -> Frame {
  self.last_frame
}

///|
pub fn[Model, Event] Session::current_node(
  self : Session[Model, Event],
) -> @wire_v3.Node {
  self.app.current_node()
}

///|
/// Advance the virtual clock deterministically and update `Environment.now_ms`.
pub fn[Model, Event] Session::advance_ms(
  self : Session[Model, Event],
  delta_ms : Int64,
) -> Frame {
  let step = if delta_ms > 0L { delta_ms } else { 0L }
  self.now_ms += step
  let env = { ..self.app.environment(), now_ms: self.now_ms, }
  let frame = self.app.set_env(env)
  self.last_frame = frame
  frame
}

///|
/// Sample a Rune-style closed-form analytic spring at an exact virtual-clock
/// offset (in milliseconds) without running a host render loop.
pub fn[Model, Event] Session::sample_spring(
  self : Session[Model, Event],
  config : @wire_v3.SpringConfig,
  from : Double,
  to : Double,
  elapsed_ms : Int64,
) -> Double {
  ignore(self.now_ms)
  config.evaluate(from, to, elapsed_ms.to_double() / 1000.0)
}

///|
pub fn[Model, Event] Session::set_viewport(
  self : Session[Model, Event],
  width : Double,
  height : Double,
) -> Frame {
  let size_class = if width < 600.0 { "compact" } else { "regular" }
  let env = {
    ..self.app.environment(),
    viewport_width: width,
    viewport_height: height,
    horizontal_size_class: size_class,
  }
  let frame = self.app.set_env(env)
  self.last_frame = frame
  frame
}

///|
/// Click an enabled Button by action name; fails if the button is absent or disabled.
pub fn[Model, Event] Session::click(
  self : Session[Model, Event],
  action : String,
) -> Result[Frame, String] {
  if !has_enabled_button(self.app.current_node(), action) {
    return Err("no enabled button with action '\{action}'")
  }
  let event_json = @wire_v3.action_event_json(action, 0).stringify()
  match self.app.dispatch_json(event_json) {
    Ok(frame) => {
      self.last_frame = frame
      Ok(frame)
    }
    Err(err) => Err(err)
  }
}

///|
/// Type into an enabled Input by action name; fails if absent or disabled.
pub fn[Model, Event] Session::type_text(
  self : Session[Model, Event],
  action : String,
  value : String,
) -> Result[Frame, String] {
  if !has_enabled_input(self.app.current_node(), action) {
    return Err("no enabled input with action '\{action}'")
  }
  let event_json = @wire_v3.input_event_json(action, 0, value).stringify()
  match self.app.dispatch_json(event_json) {
    Ok(frame) => {
      self.last_frame = frame
      Ok(frame)
    }
    Err(err) => Err(err)
  }
}

///|
/// Submit an enabled Input's `on_submit` action; fails if absent or disabled.
pub fn[Model, Event] Session::submit(
  self : Session[Model, Event],
  action : String,
) -> Result[Frame, String] {
  if !has_enabled_submit(self.app.current_node(), action) {
    return Err("no enabled input with on_submit '\{action}'")
  }
  let event_json = @wire_v3.action_event_json(action, 0).stringify()
  match self.app.dispatch_json(event_json) {
    Ok(frame) => {
      self.last_frame = frame
      Ok(frame)
    }
    Err(err) => Err(err)
  }
}

///|
/// Simulate dragging a `Draggable(payload)` node onto a `DropTarget(action)`
/// container in headless verification.
pub fn[Model, Event] Session::drop_on(
  self : Session[Model, Event],
  action : String,
  payload : String,
) -> Result[Frame, String] {
  if !has_draggable(self.app.current_node(), payload) {
    return Err("no draggable node with payload '\{payload}'")
  }
  if !has_drop_target(self.app.current_node(), action) {
    return Err("no drop target with action '\{action}'")
  }
  let event_json = @wire_v3.input_event_json(action, 0, payload).stringify()
  match self.app.dispatch_json(event_json) {
    Ok(frame) => {
      self.last_frame = frame
      Ok(frame)
    }
    Err(err) => Err(err)
  }
}

///|
pub fn[Model, Event] Session::find_by_test_id(
  self : Session[Model, Event],
  id : String,
) -> @wire_v3.Node? {
  find_node_by_test_id(self.app.current_node(), id)
}

///|
pub fn[Model, Event] Session::has_text(
  self : Session[Model, Event],
  needle : String,
) -> Bool {
  contains_text(self.app.current_node(), needle)
}

///|
pub fn[Model, Event] Session::audit(
  self : Session[Model, Event],
  policy~ : AuditPolicy = AuditPolicy::default(),
) -> AuditReport {
  audit_node(self.app.current_node(), policy~)
}

///|
pub fn[Model, Event] Session::fork(
  self : Session[Model, Event],
) -> Session[Model, Event] {
  { app: self.app.fork(), now_ms: self.now_ms, last_frame: self.last_frame, }
}
