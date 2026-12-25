///|
/// Minimal host-tree simulator to verify `KeyedTreeList` ops apply cleanly
/// and yield the exact expected child order for `parent_id`.
fn apply_sim_ops(
  parent_id : Int32,
  children : Array[Int32],
  ops : Array[@wire_v3.TreeOp],
) -> Unit raise {
  for op in ops {
    match op {
      Mount(id, parent, index, _, _) =>
        if parent == parent_id {
          assert_true(index >= 0 && index <= children.length())
          children.insert(index, id)
        }
      Move(id, parent, index) => {
        assert_eq(parent, parent_id)
        let mut old_idx = -1
        for i in 0..<children.length() {
          if children[i] == id {
            old_idx = i
            break
          }
        }
        assert_true(old_idx >= 0)
        ignore(children.remove(old_idx))
        assert_true(index >= 0 && index <= children.length())
        children.insert(index, id)
      }
      Remove(id) => {
        let mut old_idx = -1
        for i in 0..<children.length() {
          if children[i] == id {
            old_idx = i
            break
          }
        }
        assert_true(old_idx >= 0)
        ignore(children.remove(old_idx))
      }
      UpdateProps(_, _, _) =>
        abort("unexpected UpdateProps in structural list ops")
      Reset(_) => abort("unexpected Reset in structural list ops")
    }
  }
}

///|
fn mount_text_row(
  alloc : @wire_v3.NodeIdAlloc,
  key : Int32,
  parent : Int32,
  index : Int32,
) -> (Int32, Array[@wire_v3.TreeOp]) {
  let id = alloc.alloc()
  let node = @wire_v3.text(key.to_string())
  let op = @wire_v3.TreeOp::Mount(id, parent, index, node.kind, node.modifiers)
  (id, [op])
}

///|
test "KeyedTreeList mounts, minimizes LIS moves, removes, and re-adds keys" {
  let alloc = @wire_v3.NodeIdAlloc::new(start=2)
  let list : @wire_v3.KeyedTreeList[Int32] = @wire_v3.KeyedTreeList::new(1)
  let sim : Array[Int32] = []
  assert_eq(list.parent_id(), 1)
  assert_eq(list.len(), 0)

  // Initial mount of [10, 20, 30, 40].
  let ops0 = list.sync([10, 20, 30, 40], fn(key, parent, index) {
    mount_text_row(alloc, key, parent, index)
  })
  assert_eq(ops0.length(), 4)
  apply_sim_ops(1, sim, ops0)
  assert_eq(list.keys(), [10, 20, 30, 40])
  assert_eq(list.len(), 4)
  let id10 = list.node_id(10).unwrap()
  let id20 = list.node_id(20).unwrap()
  let id30 = list.node_id(30).unwrap()
  let id40 = list.node_id(40).unwrap()
  assert_eq(sim, [id10, id20, id30, id40])

  // No-op sync emits zero ops.
  let ops_noop = list.sync([10, 20, 30, 40], fn(key, parent, index) {
    mount_text_row(alloc, key, parent, index)
  })
  assert_true(ops_noop.is_empty())

  // Rotate first item to the end: LIS [20, 30, 40] stays anchored -> 1 Move.
  let ops_rot_end = list.sync([20, 30, 40, 10], fn(key, parent, index) {
    mount_text_row(alloc, key, parent, index)
  })
  assert_eq(ops_rot_end.length(), 1)
  apply_sim_ops(1, sim, ops_rot_end)
  assert_eq(sim, [id20, id30, id40, id10])

  // Rotate last item back to the front -> 1 Move.
  let ops_rot_front = list.sync([10, 20, 30, 40], fn(key, parent, index) {
    mount_text_row(alloc, key, parent, index)
  })
  assert_eq(ops_rot_front.length(), 1)
  apply_sim_ops(1, sim, ops_rot_front)
  assert_eq(sim, [id10, id20, id30, id40])

  // Mixed remove (30), reorder, and insert (50, 60) with duplicate key ignored.
  let ops_mixed = list.sync([40, 50, 20, 60, 10, 20], fn(key, parent, index) {
    mount_text_row(alloc, key, parent, index)
  })
  apply_sim_ops(1, sim, ops_mixed)
  assert_eq(list.keys(), [40, 50, 20, 60, 10])
  assert_true(list.node_id(30) is None)
  let id50 = list.node_id(50).unwrap()
  let id60 = list.node_id(60).unwrap()
  assert_eq(sim, [id40, id50, id20, id60, id10])

  // Re-adding removed key 30 allocates a fresh node ID.
  let ops_readd = list.sync([40, 30, 50, 20, 60, 10], fn(key, parent, index) {
    mount_text_row(alloc, key, parent, index)
  })
  apply_sim_ops(1, sim, ops_readd)
  let id30_new = list.node_id(30).unwrap()
  assert_true(id30_new != id30)
  assert_eq(sim, [id40, id30_new, id50, id20, id60, id10])
}
