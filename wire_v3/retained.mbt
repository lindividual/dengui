///|
/// Dirty classification for retained nodes (inspired by Rune UI's per-node
/// dirty bits), kept internal to the diff pass and surfaced in commit stats.
#derive(Eq, Debug)
pub(all) struct CommitStats {
  mounted : Int32
  updated : Int32
  moved : Int32
  removed : Int32
  skipped_memos : Int32
}

///|
/// Result of committing a declarative `Node` tree into `RetainedTree`.
#derive(Eq, Debug)
pub(all) struct CommitResult {
  rev : Int32
  ops : Array[TreeOp]
  stats : CommitStats
}

///|
priv struct RetainedNode {
  key : String?
  mut memo_hash : Int64?
  mut kind : NodeKind
  mut modifiers : Array[Modifier]
  mut children : Array[Int32]
}

///|
/// Flat arena retained tree that reconciles pure declarative `Node` snapshots
/// into minimal Wire v3 `TreeOp` batches.
///
/// Application code stays 100% pure (`view(model, env) -> Node`) with no
/// signal graphs, subscriptions, or manual disposal scopes.
#warnings("-pub_struct_all_private")
pub struct RetainedTree {
  priv nodes : Map[Int32, RetainedNode]
  priv mut root_id : Int32?
  priv mut next_id : Int32
  priv mut rev : Int32
}

///|
pub fn RetainedTree::new() -> RetainedTree {
  { nodes: Map([]), root_id: None, next_id: 1, rev: 0, }
}

///|
pub fn RetainedTree::rev(self : RetainedTree) -> Int32 {
  self.rev
}

///|
pub fn RetainedTree::node_count(self : RetainedTree) -> Int32 {
  self.nodes.length()
}

///|
pub fn RetainedTree::root_id(self : RetainedTree) -> Int32? {
  self.root_id
}

///|
priv struct DiffCounters {
  mut mounted : Int32
  mut updated : Int32
  mut moved : Int32
  mut removed : Int32
  mut skipped_memos : Int32
}

///|
fn RetainedTree::alloc_id(self : RetainedTree) -> Int32 {
  let id = self.next_id
  self.next_id += 1
  id
}

///|
fn RetainedTree::mount_subtree(
  self : RetainedTree,
  node : Node,
  parent_id : Int32,
  index : Int32,
  ops : Array[TreeOp],
  counters : DiffCounters,
) -> Int32 {
  let id = self.alloc_id()
  ops.push(TreeOp::Mount(id, parent_id, index, node.kind, node.modifiers))
  counters.mounted += 1
  let child_ids : Array[Int32] = []
  for i = 0; i < node.children.length(); i = i + 1 {
    let cid = self.mount_subtree(node.children[i], id, i, ops, counters)
    child_ids.push(cid)
  }
  self.nodes[id] = {
    key: node.key,
    memo_hash: node.memo_hash,
    kind: node.kind,
    modifiers: node.modifiers,
    children: child_ids,
  }
  id
}

///|
fn RetainedTree::remove_subtree_records(
  self : RetainedTree,
  id : Int32,
) -> Unit {
  match self.nodes.get(id) {
    None => ()
    Some(record) => {
      for cid in record.children {
        self.remove_subtree_records(cid)
      }
      self.nodes.remove(id)
    }
  }
}

///|
fn RetainedTree::reconcile_node(
  self : RetainedTree,
  old_id : Int32,
  parent_id : Int32,
  index : Int32,
  next : Node,
  ops : Array[TreeOp],
  counters : DiffCounters,
) -> Int32 {
  let old = match self.nodes.get(old_id) {
    Some(r) => r
    None => return self.mount_subtree(next, parent_id, index, ops, counters)
  }
  // Early cutoff: unchanged memo_hash with matching key & tag skips entire subtree.
  match (old.memo_hash, next.memo_hash) {
    (Some(oh), Some(nh)) if oh == nh &&
      old.key == next.key &&
      old.kind.tag() == next.kind.tag() => {
      counters.skipped_memos += 1
      return old_id
    }
    _ => ()
  }
  // Different primitive tag or different key: replace subtree cleanly.
  if old.kind.tag() != next.kind.tag() || old.key != next.key {
    ops.push(TreeOp::Remove(old_id))
    self.remove_subtree_records(old_id)
    counters.removed += 1
    return self.mount_subtree(next, parent_id, index, ops, counters)
  }
  // Same primitive tag & key: check props/modifiers delta.
  if old.kind != next.kind || old.modifiers != next.modifiers {
    old.kind = next.kind
    old.modifiers = next.modifiers
    ops.push(TreeOp::UpdateProps(old_id, next.kind, next.modifiers))
    counters.updated += 1
  }
  old.memo_hash = next.memo_hash
  // Reconcile children (keyed when keys are present, positional otherwise).
  let next_child_ids = self.reconcile_children(
    old_id,
    old.children,
    next.children,
    ops,
    counters,
  )
  old.children = next_child_ids
  old_id
}

///|
fn find_id_index(items : Array[Int32], target : Int32) -> Int32 {
  for i = 0; i < items.length(); i = i + 1 {
    if items[i] == target {
      return i
    }
  }
  abort("internal error: expected node id in RetainedTree child order")
}

///|
fn RetainedTree::reconcile_children(
  self : RetainedTree,
  parent_id : Int32,
  old_ids : Array[Int32],
  next_nodes : Array[Node],
  ops : Array[TreeOp],
  counters : DiffCounters,
) -> Array[Int32] {
  // Build lookup of old keyed children and unkeyed queue.
  let old_by_key : Map[String, Int32] = Map([])
  let old_unkeyed : Array[Int32] = []
  for id in old_ids {
    match self.nodes.get(id) {
      Some(r) =>
        match r.key {
          Some(k) => old_by_key[k] = id
          None => old_unkeyed.push(id)
        }
      None => ()
    }
  }
  // Pass 1: match each next child to an existing old id (if any).
  let matched : Array[Int32?] = []
  let used : Map[Int32, Bool] = Map([])
  let mut unkeyed_cursor = 0
  for next_child in next_nodes {
    match next_child.key {
      Some(k) =>
        match old_by_key.get(k) {
          Some(old_id) if !used.contains(old_id) => {
            used[old_id] = true
            matched.push(Some(old_id))
          }
          _ => matched.push(None)
        }
      None =>
        if unkeyed_cursor < old_unkeyed.length() {
          let old_id = old_unkeyed[unkeyed_cursor]
          unkeyed_cursor += 1
          used[old_id] = true
          matched.push(Some(old_id))
        } else {
          matched.push(None)
        }
    }
  }
  // Pass 2: remove old children that were not matched.
  let surviving_order : Array[Int32] = []
  for id in old_ids {
    if !used.contains(id) {
      ops.push(TreeOp::Remove(id))
      self.remove_subtree_records(id)
      counters.removed += 1
    } else {
      surviving_order.push(id)
    }
  }
  // Compute LIS over surviving nodes so the longest already-ordered subsequence stays anchored.
  let old_pos : Map[Int32, Int32] = Map([])
  for i = 0; i < surviving_order.length(); i = i + 1 {
    old_pos[surviving_order[i]] = i
  }
  let surviving_ids : Array[Int32] = []
  let surviving_positions : Array[Int32] = []
  for m in matched {
    match m {
      Some(old_id) =>
        match old_pos.get(old_id) {
          Some(pos) => {
            surviving_ids.push(old_id)
            surviving_positions.push(pos)
          }
          None => ()
        }
      None => ()
    }
  }
  let lis_indices = longest_increasing_positions(surviving_positions)
  let anchored : Map[Int32, Bool] = Map([])
  for i = 0; i < surviving_ids.length(); i = i + 1 {
    if lis_indices.contains(i) {
      anchored[surviving_ids[i]] = true
    }
  }
  // Pass 3: place from back to front so non-LIS moves and new mounts target stable indices.
  let next_len = next_nodes.length()
  let final_ids : Array[Int32] = Array::make(next_len, 0)
  let current_order = surviving_order.copy()
  let mut i = next_len - 1
  while i >= 0 {
    let next_child = next_nodes[i]
    match matched[i] {
      None => {
        let target_idx = if i == next_len - 1 {
          current_order.length()
        } else {
          find_id_index(current_order, final_ids[i + 1])
        }
        let new_id = self.mount_subtree(
          next_child, parent_id, target_idx, ops, counters,
        )
        current_order.insert(target_idx, new_id)
        final_ids[i] = new_id
      }
      Some(old_id) => {
        if !anchored.contains(old_id) {
          let old_idx = find_id_index(current_order, old_id)
          ignore(current_order.remove(old_idx))
          let target_idx = if i == next_len - 1 {
            current_order.length()
          } else {
            find_id_index(current_order, final_ids[i + 1])
          }
          current_order.insert(target_idx, old_id)
          ops.push(TreeOp::Move(old_id, parent_id, target_idx))
          counters.moved += 1
        }
        let cur_idx = find_id_index(current_order, old_id)
        let reconciled_id = self.reconcile_node(
          old_id, parent_id, cur_idx, next_child, ops, counters,
        )
        if reconciled_id != old_id {
          current_order[cur_idx] = reconciled_id
        }
        final_ids[i] = reconciled_id
      }
    }
    i -= 1
  }
  final_ids
}

///|
/// Commit the next pure declarative `Node` tree and return minimal `TreeOp`s.
pub fn RetainedTree::commit(self : RetainedTree, next : Node) -> CommitResult {
  let ops : Array[TreeOp] = []
  let counters : DiffCounters = {
    mounted: 0,
    updated: 0,
    moved: 0,
    removed: 0,
    skipped_memos: 0,
  }
  let next_root_id = match self.root_id {
    None => self.mount_subtree(next, 0, 0, ops, counters)
    Some(old_root) => self.reconcile_node(old_root, 0, 0, next, ops, counters)
  }
  self.root_id = Some(next_root_id)
  self.rev += 1
  {
    rev: self.rev,
    ops,
    stats: {
      mounted: counters.mounted,
      updated: counters.updated,
      moved: counters.moved,
      removed: counters.removed,
      skipped_memos: counters.skipped_memos,
    },
  }
}

///|
/// Self-healing fallback: wipe the retained arena, re-index the next tree,
/// and emit a single `Reset` op so a drifted host can recover atomically.
pub fn RetainedTree::reset(self : RetainedTree, next : Node) -> CommitResult {
  self.nodes.clear()
  self.root_id = None
  let scratch_ops : Array[TreeOp] = []
  let counters : DiffCounters = {
    mounted: 0,
    updated: 0,
    moved: 0,
    removed: 0,
    skipped_memos: 0,
  }
  let next_root_id = self.mount_subtree(next, 0, 0, scratch_ops, counters)
  self.root_id = Some(next_root_id)
  self.rev += 1
  {
    rev: self.rev,
    ops: [TreeOp::Reset(next)],
    stats: {
      mounted: counters.mounted,
      updated: 0,
      moved: 0,
      removed: 0,
      skipped_memos: 0,
    },
  }
}
