///|
/// A reified instance: the reconciler's memory of what is currently
/// rendered. Instances carry stable ids across frames; backends key
/// their mirror objects by the same ids. Handler ids are part of the
/// instance lifecycle so updates do not allocate a new identity for
/// every frame and removals cannot leave stale actions behind.
pub(all) struct Instance[Msg] {
  id : Int32
  kind : Kind
  key : String
  props : Array[Prop]
  text : String
  raster : RasterSpec?
  on : Array[(Event, Int32)]
  children : Array[Instance[Msg]]
}

///|
/// The reconciler diffs successive UiNode trees and emits ops.
///
/// Matching rules:
/// - non-empty keys are matched by `(key, kind)` within the sibling list;
/// - empty-keyed nodes keep positional matching;
/// - anything else is destroy + create.
///
/// Reordered keyed siblings are reused and emit `Move`. Ops are emitted
/// in an order a mirror backend can apply incrementally: creates are
/// appended, obsolete nodes are removed, then the sibling order is
/// transformed with explicit moves.
pub(all) struct Reconciler[Msg] {
  mut next_id : Int32
  handlers : Map[Int32, (Event, Handler[Msg])]
  mut instances : Array[Instance[Msg]]
}

///|
pub fn[Msg] Reconciler::new() -> Reconciler[Msg] {
  { next_id: 1, handlers: {}, instances: [], }
}

///|
fn[Msg] Reconciler::alloc(self : Reconciler[Msg]) -> Int32 {
  let id = self.next_id
  self.next_id = id + 1
  id
}

///|
fn[Msg] has_event(on : Array[(Event, Handler[Msg])], event : Event) -> Bool {
  for pair in on {
    if pair.0 == event {
      return true
    }
  }
  false
}

///|
fn event_id(on : Array[(Event, Int32)], event : Event) -> Int32? {
  for pair in on {
    if pair.0 == event {
      return Some(pair.1)
    }
  }
  None
}

///|
fn[Msg] Reconciler::register_handlers(
  self : Reconciler[Msg],
  node : Node[Msg],
) -> Array[(Event, Int32)] {
  let ids : Array[(Event, Int32)] = []
  for pair in node.on {
    let (event, handler) = pair
    let id = self.alloc()
    self.handlers[id] = (event, handler)
    ids.push((event, id))
  }
  ids
}

///|
/// Reuse handler ids for events that still exist on the same instance.
/// The closure/message value is refreshed in place; ids disappear only
/// when the event or the instance disappears. This keeps long streaming
/// sessions from leaking one identity per frame.
fn[Msg] Reconciler::refresh_handlers(
  self : Reconciler[Msg],
  old_on : Array[(Event, Int32)],
  node : Node[Msg],
) -> Array[(Event, Int32)] {
  // Fast path: an unchanged event sequence in the same order produces the
  // same id array, so refresh closures in place and reuse the old array
  // instead of allocating a new one per surviving node per frame.
  if old_on.length() == node.on.length() {
    let mut same_sequence = true
    for i in 0..<old_on.length() {
      if old_on[i].0 != node.on[i].0 {
        same_sequence = false
        break
      }
    }
    if same_sequence {
      for i in 0..<old_on.length() {
        self.handlers[old_on[i].1] = (node.on[i].0, node.on[i].1)
      }
      return old_on
    }
  }
  let ids : Array[(Event, Int32)] = []
  for pair in node.on {
    let (event, handler) = pair
    match event_id(old_on, event) {
      Some(id) => {
        self.handlers[id] = (event, handler)
        ids.push((event, id))
      }
      None => {
        let id = self.alloc()
        self.handlers[id] = (event, handler)
        ids.push((event, id))
      }
    }
  }
  for old_pair in old_on {
    let (event, id) = old_pair
    if !has_event(node.on, event) {
      self.handlers.remove(id)
    }
  }
  ids
}

///|
fn[Msg] Reconciler::unregister_instance(
  self : Reconciler[Msg],
  instance : Instance[Msg],
) -> Unit {
  for pair in instance.on {
    self.handlers.remove(pair.1)
  }
  for child in instance.children {
    self.unregister_instance(child)
  }
}

///|
fn[Msg] Reconciler::emit_create(
  self : Reconciler[Msg],
  node : Node[Msg],
  parent : Int32,
  index : Int32,
  ops : Array[Op],
) -> Instance[Msg] {
  let id = self.alloc()
  let on = self.register_handlers(node)
  ops.push(
    Op::Create(
      id~,
      parent~,
      index~,
      kind=node.kind,
      key=node.key,
      props=node.props,
      text=node.text,
      raster=node.raster,
      on~,
    ),
  )
  let children : Array[Instance[Msg]] = []
  for i, child in node.children {
    children.push(self.emit_create(child, id, i, ops))
  }
  {
    id,
    kind: node.kind,
    key: node.key,
    props: node.props,
    text: node.text,
    raster: node.raster,
    on,
    children,
  }
}

///|
fn[Msg] Reconciler::emit_remove_instance(
  self : Reconciler[Msg],
  instance : Instance[Msg],
  ops : Array[Op],
) -> Unit {
  ops.push(Op::Remove(id=instance.id))
  self.unregister_instance(instance)
}

///|
fn[Msg] same_identity(kind : Kind, key : String, node : Node[Msg]) -> Bool {
  kind == node.kind && key == node.key
}

///|

///|
/// Keyed lookup goes through a per-sibling-list index built once per
/// reconciliation pass, so matching is O(siblings) overall instead of
/// O(siblings²). Duplicate keys degrade to scanning that key's small
/// index list; key uniqueness remains the app's contract.
fn[Msg] find_match(
  old_children : Array[Instance[Msg]],
  keyed_index : Map[String, Array[Int32]],
  used : Array[Bool],
  node : Node[Msg],
  position : Int32,
) -> Int32? {
  if node.key != "" {
    match keyed_index.get(node.key) {
      Some(indices) => {
        for i in indices {
          if !used[i] &&
            same_identity(old_children[i].kind, old_children[i].key, node) {
            return Some(i)
          }
        }
        return None
      }
      None => return None
    }
  }
  if position < old_children.length() {
    let old = old_children[position]
    if !used[position] && same_identity(old.kind, old.key, node) {
      return Some(position)
    }
  }
  None
}

///|
/// Verify that removing `current[from]` and reinserting it at `to`
/// (post-removal indexing, matching backend Move semantics) transforms
/// the working order into the desired order. Removal preserves the
/// relative order of everything else, so the check is one interleaved
/// scan with no allocation.
fn[Msg] relocation_matches(
  current : Array[Instance[Msg]],
  desired : Array[Instance[Msg]],
  from : Int32,
  to : Int32,
) -> Bool {
  let n = current.length()
  let mut ci = 0
  for di in 0..<n {
    if di == to {
      if current[from].id != desired[di].id {
        return false
      }
    } else {
      if ci == from {
        ci = ci + 1
      }
      if ci >= n || current[ci].id != desired[di].id {
        return false
      }
      ci = ci + 1
    }
  }
  true
}

///|
/// Detect the dominant real-world reorder shape — one element relocated
/// within the sibling list (rotations, move-to-top/end, single-item drags)
/// — so it costs exactly one Move op instead of one per displaced sibling.
/// Anything more complex falls back to the positional sweep, which is
/// correct for arbitrary permutations.
fn[Msg] single_relocation(
  current : Array[Instance[Msg]],
  desired : Array[Instance[Msg]],
) -> (Int32, Int32)? {
  let n = current.length()
  if n != desired.length() || n < 2 {
    return None
  }
  let mut lo = 0
  while lo < n && current[lo].id == desired[lo].id {
    lo = lo + 1
  }
  if lo == n {
    return None
  }
  let mut hi = n - 1
  while hi > lo && current[hi].id == desired[hi].id {
    hi = hi - 1
  }
  if relocation_matches(current, desired, lo, hi) {
    return Some((current[lo].id, hi))
  }
  if relocation_matches(current, desired, hi, lo) {
    return Some((current[hi].id, lo))
  }
  None
}

///|
/// Event sets are compared by event kind, not by handler id: ids are stable
/// for a surviving instance, so an unchanged event set means the backend's
/// listener bindings are already correct.
fn[Msg] same_event_set(
  old_on : Array[(Event, Int32)],
  node_on : Array[(Event, Handler[Msg])],
) -> Bool {
  if old_on.length() != node_on.length() {
    return false
  }
  for pair in node_on {
    if event_id(old_on, pair.0) is None {
      return false
    }
  }
  true
}

///|
fn props_equal(a : Array[Prop], b : Array[Prop]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i in 0..<a.length() {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
/// Reuse one matching instance and recursively reconcile its children.
/// An `Update` op is emitted only when something the backend can observe
/// actually changed: props, text, or the listener event set. Handler
/// closures are refreshed in the framework-side registry either way —
/// events route by stable id, so unchanged nodes cost no wire traffic.
fn[Msg] Reconciler::reuse_node(
  self : Reconciler[Msg],
  old : Instance[Msg],
  node : Node[Msg],
  ops : Array[Op],
) -> Instance[Msg] {
  let on = self.refresh_handlers(old.on, node)
  if !props_equal(old.props, node.props) ||
    old.text != node.text ||
    !raster_option_equal(old.raster, node.raster) ||
    !same_event_set(old.on, node.on) {
    ops.push(
      Op::Update(
        id=old.id,
        props=node.props,
        text=node.text,
        raster=node.raster,
        on~,
      ),
    )
  }
  let children = self.reconcile_children(
    old.children,
    node.children,
    old.id,
    ops,
  )
  { ..old, props: node.props, text: node.text, raster: node.raster, children, on, }
}

///|
fn[Msg] Reconciler::reconcile_children(
  self : Reconciler[Msg],
  old_children : Array[Instance[Msg]],
  new_children : Array[Node[Msg]],
  parent : Int32,
  ops : Array[Op],
) -> Array[Instance[Msg]] {
  let desired : Array[Instance[Msg]] = []
  let mut current = old_children.copy()
  let used = Array::make(old_children.length(), false)

  // Keyed instances are indexed once per sibling list, and only when a
  // keyed child actually exists: unkeyed lists must not pay for an index
  // they never query. The scan in find_match then touches only the
  // handful of indices sharing one key.
  let keyed_index : Map[String, Array[Int32]] = Map([])
  let mut any_keyed = false
  for node in new_children {
    if node.key != "" {
      any_keyed = true
      break
    }
  }
  if any_keyed {
    for i, old in old_children {
      if old.key != "" {
        match keyed_index.get(old.key) {
          Some(indices) => indices.push(i)
          None => keyed_index[old.key] = [i]
        }
      }
    }
  }

  // Create or reuse every desired child. New nodes are appended for now;
  // explicit moves below put every reused/new node in final order.
  for position, node in new_children {
    match find_match(old_children, keyed_index, used, node, position) {
      Some(old_index) => {
        used[old_index] = true
        desired.push(self.reuse_node(old_children[old_index], node, ops))
      }
      None => {
        let created = self.emit_create(node, parent, current.length(), ops)
        current.push(created)
        desired.push(created)
      }
    }
  }

  // Remove obsolete instances in reverse document order, then drop them
  // from the working order in one pass. Removal is recursive in backend
  // semantics; the reconciler still unregisters descendant handlers itself.
  let obsolete : Map[Int32, Bool] = Map([])
  let mut removed_any = false
  for old_index = old_children.length() - 1
      old_index >= 0
      old_index = old_index - 1 {
    if !used[old_index] {
      let instance = old_children[old_index]
      self.emit_remove_instance(instance, ops)
      obsolete[instance.id] = true
      removed_any = true
    }
  }
  if removed_any {
    let survivors : Array[Instance[Msg]] = []
    for instance in current {
      if !obsolete.get_or_default(instance.id, false) {
        survivors.push(instance)
      }
    }
    current = survivors
  }

  // Transform the working order into the desired order. The common case
  // is no reorder at all; detect it with one scan and skip building the
  // position index entirely. Single-element relocations are the dominant
  // real reorder shape and cost one move; anything more complex uses the
  // right-to-left positional sweep, which fixes suffix positions so
  // already-correct nodes are never disturbed. The position map is
  // indexed once and repaired only across the range a move actually
  // shifts.
  let mut order_identical = current.length() == desired.length()
  if order_identical {
    for i, instance in current {
      if instance.id != desired[i].id {
        order_identical = false
        break
      }
    }
  }
  if !order_identical {
    match single_relocation(current, desired) {
      Some((id, index)) => ops.push(Op::Move(id~, parent~, index~))
      None => {
        let positions : Map[Int32, Int32] = Map([])
        for i, instance in current {
          positions[instance.id] = i
        }
        for index = desired.length() - 1; index >= 0; index = index - 1 {
          let wanted = desired[index]
          match positions.get(wanted.id) {
            Some(current_index) =>
              if current_index != index {
                ops.push(Op::Move(id=wanted.id, parent~, index~))
                let moved = current.remove(current_index)
                current.insert(index, moved)
                let lo = if current_index < index {
                  current_index
                } else {
                  index
                }
                let hi = if current_index > index {
                  current_index
                } else {
                  index
                }
                for j in lo..<=hi {
                  positions[current[j].id] = j
                }
              }
            None => ()
          }
        }
      }
    }
  }
  desired
}

///|
/// Reconcile a new frame against the retained instances.
/// `parent` is the backend-specific id of the mount point (0 = root).
pub fn[Msg] Reconciler::render(
  self : Reconciler[Msg],
  nodes : Array[Node[Msg]],
  mount : Int32,
  ops : Array[Op],
) -> Unit {
  self.instances = self.reconcile_children(self.instances, nodes, mount, ops)
}

///|
/// Look up a handler by id for the event round trip.
pub fn[Msg] Reconciler::handler(
  self : Reconciler[Msg],
  id : Int32,
) -> Handler[Msg]? {
  match self.handlers.get(id) {
    Some(pair) => Some(pair.1)
    None => None
  }
}

///|
/// Look up which semantic event a live handler id belongs to.
pub fn[Msg] Reconciler::handler_event(
  self : Reconciler[Msg],
  id : Int32,
) -> Event? {
  match self.handlers.get(id) {
    Some(pair) => Some(pair.0)
    None => None
  }
}

///|
/// Number of live handler registrations. Exposed for lifecycle tests and
/// diagnostics; backends should not depend on it as a rendering input.
pub fn[Msg] Reconciler::handler_count(self : Reconciler[Msg]) -> Int32 {
  self.handlers.length()
}
