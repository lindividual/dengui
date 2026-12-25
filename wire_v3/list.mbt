///|
/// Monotonic positive node ID allocator for Wire v3 trees.
///
/// ID 0 is reserved for the host's implicit root, so allocations start at 1
/// (or any caller-specified positive `start`).
#warnings("-pub_struct_all_private")
pub struct NodeIdAlloc {
  priv mut next : Int32
}

///|
pub fn NodeIdAlloc::new(start~ : Int32 = 1) -> NodeIdAlloc {
  guard start > 0 else { abort("NodeIdAlloc start must be positive") }
  { next: start, }
}

///|
pub fn NodeIdAlloc::alloc(self : NodeIdAlloc) -> Int32 {
  let id = self.next
  self.next += 1
  id
}

///|
/// Reconciles a keyed sequence of child rows inside a single Wire v3 container
/// node into minimal `Remove`, `Move`, and `Mount` operations.
///
/// Surviving rows belonging to a longest increasing subsequence stay in place;
/// only non-anchored surviving rows emit `Move`. Duplicate keys in `next_keys`
/// keep their first occurrence (matching `@signal.KeyedSource::sync`).
#warnings("-pub_struct_all_private")
pub struct KeyedTreeList[K] {
  priv parent_id : Int32
  priv mut order : Array[K]
  priv nodes : Map[K, Int32]
}

///|
pub fn[K : Eq + Hash] KeyedTreeList::new(parent_id : Int32) -> KeyedTreeList[K] {
  guard parent_id >= 0 else {
    abort("KeyedTreeList parent_id must be non-negative")
  }
  { parent_id, order: [], nodes: Map([]), }
}

///|
pub fn[K] KeyedTreeList::parent_id(self : KeyedTreeList[K]) -> Int32 {
  self.parent_id
}

///|
pub fn[K] KeyedTreeList::keys(self : KeyedTreeList[K]) -> Array[K] {
  self.order.copy()
}

///|
pub fn[K : Eq + Hash] KeyedTreeList::node_id(
  self : KeyedTreeList[K],
  key : K,
) -> Int32? {
  self.nodes.get(key)
}

///|
pub fn[K] KeyedTreeList::len(self : KeyedTreeList[K]) -> Int32 {
  self.order.length()
}

///|
fn longest_increasing_positions(values : Array[Int32]) -> Map[Int32, Bool] {
  let n = values.length()
  let anchored : Map[Int32, Bool] = Map([])
  if n == 0 {
    return anchored
  }
  let tails : Array[Int32] = []
  let prev : Array[Int32] = Array::make(n, -1)
  for i in 0..<n {
    let target = values[i]
    let mut lo = 0
    let mut hi = tails.length()
    while lo < hi {
      let mid = lo + (hi - lo) / 2
      if values[tails[mid]] < target {
        lo = mid + 1
      } else {
        hi = mid
      }
    }
    if lo > 0 {
      prev[i] = tails[lo - 1]
    }
    if lo == tails.length() {
      tails.push(i)
    } else {
      tails[lo] = i
    }
  }
  let mut cur = tails[tails.length() - 1]
  while cur >= 0 {
    anchored[cur] = true
    cur = prev[cur]
  }
  anchored
}

///|
fn[K : Eq] find_key_index(items : Array[K], target : K) -> Int32 {
  for i in 0..<items.length() {
    if items[i] == target {
      return i
    }
  }
  abort("internal error: expected key in KeyedTreeList current order")
}

///|
/// Diff `next_keys` against the previously reconciled keys and emit structural
/// `TreeOp`s targeting `self.parent_id`.
///
/// `mount_row(key, parent_id, index)` is called once for each newly inserted
/// key and must return `(row_root_id, ops)` where `ops` mounts `row_root_id`
/// at `(parent_id, index)` followed by any descendant mounts.
pub fn[K : Eq + Hash] KeyedTreeList::sync(
  self : KeyedTreeList[K],
  next_keys : Array[K],
  mount_row : (K, Int32, Int32) -> (Int32, Array[TreeOp]),
) -> Array[TreeOp] {
  let deduped : Array[K] = []
  let next_set : Map[K, Bool] = Map([])
  for key in next_keys {
    if !next_set.contains(key) {
      next_set[key] = true
      deduped.push(key)
    }
  }

  let ops : Array[TreeOp] = []
  let current : Array[K] = []
  for key in self.order {
    if next_set.contains(key) {
      current.push(key)
    } else {
      match self.nodes.get(key) {
        Some(node_id) => {
          ops.push(TreeOp::Remove(node_id))
          self.nodes.remove(key)
        }
        None => ()
      }
    }
  }

  let pos_in_current : Map[K, Int32] = Map([])
  for i in 0..<current.length() {
    pos_in_current[current[i]] = i
  }
  let surviving_keys : Array[K] = []
  let surviving_positions : Array[Int32] = []
  for key in deduped {
    match pos_in_current.get(key) {
      Some(pos) => {
        surviving_keys.push(key)
        surviving_positions.push(pos)
      }
      None => ()
    }
  }
  let lis_indices = longest_increasing_positions(surviving_positions)
  let anchored : Map[K, Bool] = Map([])
  for i in 0..<surviving_keys.length() {
    if lis_indices.contains(i) {
      anchored[surviving_keys[i]] = true
    }
  }

  let mut i = deduped.length() - 1
  while i >= 0 {
    let key = deduped[i]
    if anchored.contains(key) {
      i -= 1
      continue
    }
    match self.nodes.get(key) {
      Some(node_id) => {
        let old_idx = find_key_index(current, key)
        ignore(current.remove(old_idx))
        let target_idx = if i == deduped.length() - 1 {
          current.length()
        } else {
          find_key_index(current, deduped[i + 1])
        }
        ops.push(TreeOp::Move(node_id, self.parent_id, target_idx))
        current.insert(target_idx, key)
      }
      None => {
        let target_idx = if i == deduped.length() - 1 {
          current.length()
        } else {
          find_key_index(current, deduped[i + 1])
        }
        let (row_id, row_ops) = mount_row(key, self.parent_id, target_idx)
        guard row_id > 0 else { abort("mounted row root id must be positive") }
        self.nodes[key] = row_id
        for op in row_ops {
          ops.push(op)
        }
        current.insert(target_idx, key)
      }
    }
    i -= 1
  }

  self.order = deduped
  ops
}
