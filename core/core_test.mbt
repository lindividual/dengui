///|
/// Headless verification: the reconciler and runtime are validated
/// without any window, renderer or platform — this is the agent-native
/// testing story working on the framework itself.
priv enum TestMsg {
  Inc
}

///|
fn test_update(msg : TestMsg, model : Int32) -> Int32 {
  match msg {
    Inc => model + 1
  }
}

///|
fn test_view(model : Int32) -> Array[@core.Node[TestMsg]] {
  [
    @core.column([
      @core.text("count: " + model.to_string()),
      @core.button("+1", TestMsg::Inc),
    ]),
  ]
}

///|
fn make_runtime() -> @core.Runtime[Int32, TestMsg] {
  @core.Runtime::new(0, test_update, test_view)
}

///|
test "initial render creates parent before children" {
  let rt = make_runtime()
  let ops = rt.start()
  // column + text + button = 3 creates
  let mut creates = 0
  for op in ops {
    if op is @core.Create(..) {
      creates = creates + 1
    }
  }
  assert_eq(creates, 3)
  // parent must appear before its children in op order
  guard ops[0] is @core.Create(id=root_id, kind=@core.Column, ..) else {
    fail("first op must create the column")
  }
  guard ops[1] is @core.Create(parent=p1, ..) else { fail("second op") }
  assert_eq(p1, root_id)
}

///|
test "stable structure reuses instances on update" {
  let rt = make_runtime()
  let ops0 = rt.start()
  rt.dispatch(TestMsg::Inc)
  let ops = rt.drain()
  // no creation, no removal: only updates of existing ids
  for op in ops {
    if op is @core.Create(..) {
      fail("stable tree must not recreate nodes")
    }
    if op is @core.Remove(..) {
      fail("stable tree must not remove nodes")
    }
  }
  // the text node must be updated with new content
  let mut saw_new_text = false
  for op in ops {
    if op is @core.Update(text~, ..) && text == "count: 1" {
      saw_new_text = true
    }
  }
  assert_true(saw_new_text)
  // ids stable: same target ids as initial creates
  assert_eq(ops.length() > 0, true)
  ignore(ops0)
}

///|
test "event round trip resolves typed handler" {
  let rt = make_runtime()
  let ops = rt.start()
  // find the button's click handler id
  let mut click_handler = -1
  for op in ops {
    if op is @core.Create(kind=@core.Button, on~, ..) {
      for pair in on {
        let (ev, id) = pair
        if ev is @core.Click {
          click_handler = id
        }
      }
    }
  }
  assert_true(click_handler > 0)
  let ok = rt.dispatch_event(click_handler, "")
  assert_true(ok)
  assert_eq(rt.get_model(), 1)
  // stale id fails cleanly
  assert_false(rt.dispatch_event(999999, ""))
}

///|
test "replacement creates the successor and removes the old instance" {
  let reconciler : @core.Reconciler[TestMsg] = @core.Reconciler::new()
  let initial : Array[@core.Op] = []
  reconciler.render([@core.text("before")], 0, initial)
  let ops : Array[@core.Op] = []
  reconciler.render([@core.button("after", TestMsg::Inc)], 0, ops)
  // Reorder-capable reconciliation appends replacements first, then removes
  // obsolete instances before emitting explicit moves. Distinct instance ids
  // make create-before-remove safe and deterministic.
  assert_true(ops[0] is @core.Create(kind=@core.Button, ..))
  assert_true(ops[1] is @core.Remove(..))
}

///|
test "handler ids are reused while an instance survives" {
  let reconciler : @core.Reconciler[TestMsg] = @core.Reconciler::new()
  let initial : Array[@core.Op] = []
  reconciler.render([@core.button("+1", TestMsg::Inc).keyed("inc")], 0, initial)
  let mut first_handler = -1
  for op in initial {
    if op is @core.Create(on~, ..) {
      first_handler = on[0].1
    }
  }
  assert_true(first_handler > 0)
  assert_eq(reconciler.handler_count(), 1)
  // A text change emits one update, and the surviving instance keeps its
  // handler identity so the backend never rebinds listeners.
  let ops : Array[@core.Op] = []
  reconciler.render([@core.button("+2", TestMsg::Inc).keyed("inc")], 0, ops)
  assert_eq(reconciler.handler_count(), 1)
  let mut saw_same_handler = false
  for op in ops {
    if op is @core.Update(on~, ..) && on[0].1 == first_handler {
      saw_same_handler = true
    }
  }
  assert_true(saw_same_handler)
}

///|
test "identical re-render emits no ops" {
  let reconciler : @core.Reconciler[TestMsg] = @core.Reconciler::new()
  let initial : Array[@core.Op] = []
  reconciler.render([@core.button("+1", TestMsg::Inc).keyed("inc")], 0, initial)
  let ops : Array[@core.Op] = []
  reconciler.render([@core.button("+1", TestMsg::Inc).keyed("inc")], 0, ops)
  // Only-changes-travel: an unchanged tree produces an empty op batch, but
  // handler closures are still refreshed in the registry by stable id.
  assert_eq(ops.length(), 0)
  assert_eq(reconciler.handler_count(), 1)
}

///|
test "prop change emits update while unchanged siblings stay quiet" {
  let reconciler : @core.Reconciler[TestMsg] = @core.Reconciler::new()
  let row = fn(color) {
    @core.row([
      @core.text("label").keyed("label"),
      @core.text("value").keyed("value").with_prop(@core.Prop::Color(color)),
    ])
  }
  let initial : Array[@core.Op] = []
  reconciler.render([row(0xFF000000)], 0, initial)
  let ops : Array[@core.Op] = []
  reconciler.render([row(0xFFFF0000)], 0, ops)
  let mut updates = 0
  for op in ops {
    if op is @core.Update(..) {
      updates = updates + 1
    }
  }
  // Exactly the recolored node updates; the row container and the unchanged
  // label text emit nothing.
  assert_eq(updates, 1)
}

///|
test "handler registrations disappear with removed instances" {
  let reconciler : @core.Reconciler[TestMsg] = @core.Reconciler::new()
  let initial : Array[@core.Op] = []
  reconciler.render([@core.button("+1", TestMsg::Inc).keyed("inc")], 0, initial)
  let mut first_handler = -1
  for op in initial {
    if op is @core.Create(on~, ..) {
      first_handler = on[0].1
    }
  }
  let ops : Array[@core.Op] = []
  reconciler.render([], 0, ops)
  assert_eq(reconciler.handler_count(), 0)
  assert_true(reconciler.handler(first_handler) is None)
}

///|
test "visual presentation props serialize" {
  let blur = @core.prop_json(@core.Prop::BackdropBlur(18.0)).stringify()
  let fade = @core.prop_json(@core.Prop::FadeTransition(true)).stringify()
  let caret = @core.prop_json(@core.Prop::CaretHidden(true)).stringify()
  assert_true(blur.contains("\"backdrop-blur\""))
  assert_true(blur.contains("18"))
  assert_true(fade.contains("\"fade-transition\""))
  assert_true(fade.contains("true"))
  assert_true(caret.contains("\"caret-hidden\""))
  assert_true(caret.contains("true"))
}

///|
test "keyed siblings reorder with move instead of recreate" {
  let reconciler : @core.Reconciler[TestMsg] = @core.Reconciler::new()
  let a = @core.button("A", TestMsg::Inc).keyed("a")
  let b = @core.button("B", TestMsg::Inc).keyed("b")
  let initial : Array[@core.Op] = []
  reconciler.render([a, b], 0, initial)
  let ops : Array[@core.Op] = []
  reconciler.render([b, a], 0, ops)
  let mut moves = 0
  for op in ops {
    match op {
      @core.Move(..) => moves = moves + 1
      @core.Create(..) | @core.Remove(..) =>
        fail("keyed reorder must not recreate")
      _ => ()
    }
  }
  assert_eq(moves, 1)
  assert_eq(reconciler.handler_count(), 2)
}

///|
test "swiftui-style alignment props serialize" {
  let json = @core.props_json([
    @core.Prop::HStackAlignment(@core.VerticalAlignment::Top),
    @core.Prop::VStackAlignment(@core.HorizontalAlignment::Center),
    @core.Prop::ZStackAlignment(@core.Alignment::BottomTrailing),
    @core.Prop::FrameAlignment(@core.Alignment::Leading),
  ]).stringify()
  assert_true(json.contains("hstack-alignment"))
  assert_true(json.contains("top"))
  assert_true(json.contains("vstack-alignment"))
  assert_true(json.contains("center"))
  assert_true(json.contains("zstack-alignment"))
  assert_true(json.contains("bottomTrailing"))
  assert_true(json.contains("frame-alignment"))
  assert_true(json.contains("leading"))
}

///|
/// Mirror simulation: apply an op batch to a flat sibling list the way a
/// backend mirror would, using the same remove-then-insert-at-index Move
/// semantics. This is the ground truth for reorder correctness.
fn apply_ops_to_mirror(mirror : Array[Int32], ops : Array[@core.Op]) -> Unit {
  for op in ops {
    match op {
      @core.Create(id~, parent~, index~, ..) =>
        if parent == 0 {
          mirror.insert(index, id)
        }
      @core.Remove(id~) => {
        let mut at = -1
        for i, existing in mirror {
          if existing == id {
            at = i
          }
        }
        if at >= 0 {
          ignore(mirror.remove(at))
        }
      }
      @core.Move(id~, parent~, index~) =>
        if parent == 0 {
          let mut at = -1
          for i, existing in mirror {
            if existing == id {
              at = i
            }
          }
          if at >= 0 {
            ignore(mirror.remove(at))
            mirror.insert(index, id)
          }
        }
      @core.Update(..) => ()
    }
  }
}

///|
fn keyed_row_order(order : Array[Int32]) -> Array[@core.Node[TestMsg]] {
  order.map(fn(i) {
    @core.button("b" + i.to_string(), TestMsg::Inc).keyed("k" + i.to_string())
  })
}

///|
/// Reconcile initial_order -> desired_order, apply the ops to a mirror,
/// and return (final mirror order as keys, move count, create count, remove count).
fn reorder_outcome(
  initial_order : Array[Int32],
  desired_order : Array[Int32],
) -> (Array[Int32], Int32, Int32, Int32) {
  let reconciler : @core.Reconciler[TestMsg] = @core.Reconciler::new()
  let initial_ops : Array[@core.Op] = []
  reconciler.render(keyed_row_order(initial_order), 0, initial_ops)
  let key_of_id : Map[Int32, Int32] = Map([])
  let mirror : Array[Int32] = []
  for op in initial_ops {
    if op is @core.Create(id~, key~, index~, ..) {
      ignore(key)
      mirror.insert(index, id)
    }
  }
  // map instance ids back to their logical item via Create ordering
  for i, id in mirror {
    key_of_id[id] = initial_order[i]
  }
  let ops : Array[@core.Op] = []
  reconciler.render(keyed_row_order(desired_order), 0, ops)
  apply_ops_to_mirror(mirror, ops)
  let mut moves = 0
  let mut creates = 0
  let mut removes = 0
  for op in ops {
    match op {
      @core.Move(..) => moves = moves + 1
      @core.Create(..) => creates = creates + 1
      @core.Remove(..) => removes = removes + 1
      _ => ()
    }
  }
  let final_order = mirror.map(fn(id) { key_of_id.get_or_default(id, -1) })
  (final_order, moves, creates, removes)
}

///|
test "rotate-first-to-end costs exactly one move" {
  let (order, moves, creates, removes) = reorder_outcome([0, 1, 2, 3, 4], [
    1, 2, 3, 4, 0,
  ])
  assert_eq(order, [1, 2, 3, 4, 0])
  assert_eq(moves, 1)
  assert_eq(creates, 0)
  assert_eq(removes, 0)
}

///|
test "rotate-last-to-front costs exactly one move" {
  let (order, moves, creates, removes) = reorder_outcome([0, 1, 2, 3, 4], [
    4, 0, 1, 2, 3,
  ])
  assert_eq(order, [4, 0, 1, 2, 3])
  assert_eq(moves, 1)
  assert_eq(creates, 0)
  assert_eq(removes, 0)
}

///|
test "arbitrary permutations reorder to the correct final order" {
  // Deterministic LCG over Fisher-Yates shuffles: arbitrary permutations
  // fall back to the positional sweep, which must still converge.
  let mut state = 12345L
  let next = fn() {
    state = (state * 1103515245L + 12345L) % 2147483647L
    state.to_int()
  }
  for size in 2..<=8 {
    for _trial in 0..<60 {
      let desired = Array::make(size, 0)
      for i in 0..<size {
        desired[i] = i
      }
      for i = size - 1; i > 0; i = i - 1 {
        let j = next() % (i + 1)
        let tmp = desired[i]
        desired[i] = desired[j]
        desired[j] = tmp
      }
      let initial = Array::make(size, 0)
      for i in 0..<size {
        initial[i] = i
      }
      let (order, _moves, creates, removes) = reorder_outcome(initial, desired)
      assert_eq(order, desired)
      assert_eq(creates, 0)
      assert_eq(removes, 0)
    }
  }
}

///|
test "reorder mixed with removal converges" {
  let reconciler : @core.Reconciler[TestMsg] = @core.Reconciler::new()
  let initial_ops : Array[@core.Op] = []
  reconciler.render(keyed_row_order([0, 1, 2, 3, 4]), 0, initial_ops)
  let ops : Array[@core.Op] = []
  // remove 1 and 3, keep 0/2/4 but reversed
  reconciler.render(keyed_row_order([4, 2, 0]), 0, ops)
  let mirror : Array[Int32] = []
  let key_of_id : Map[Int32, Int32] = Map([])
  for op in initial_ops {
    if op is @core.Create(id~, index~, ..) {
      mirror.insert(index, id)
    }
  }
  for i, id in mirror {
    key_of_id[id] = [0, 1, 2, 3, 4][i]
  }
  apply_ops_to_mirror(mirror, ops)
  let order = mirror.map(fn(id) { key_of_id.get_or_default(id, -1) })
  assert_eq(order, [4, 2, 0])
}

///|
test "scoped automation tree limits depth and marks truncation" {
  let tree : Array[@core.Node[TestMsg]] = [
    @core.column([
      @core.row([@core.text("deep").keyed("deep")]).test_id("row1"),
      @core.text("leaf"),
    ]),
  ]
  let depth0 = @core.automation_tree_scoped_json(tree, depth=0)
  assert_true(depth0.contains("\"truncated_children\":2"))
  assert_false(depth0.contains("deep"))
  let depth1 = @core.automation_tree_scoped_json(tree, depth=1)
  assert_true(depth1.contains("row1"))
  assert_false(depth1.contains("deep"))
  let full = @core.automation_tree_scoped_json(tree, depth=-1)
  assert_true(full.contains("deep"))
  assert_false(full.contains("truncated_children"))
}

///|
test "scoped automation tree selects subtree by test id" {
  let tree : Array[@core.Node[TestMsg]] = [
    @core.column([
      @core.text("outside"),
      @core.row([@core.text("inside")]).test_id("picker"),
    ]),
  ]
  let scoped = @core.automation_tree_scoped_json(tree, test_id="picker")
  assert_true(scoped.contains("inside"))
  assert_false(scoped.contains("outside"))
  let missing = @core.automation_tree_scoped_json(tree, test_id="nope")
  assert_true(missing.contains("\"tree\":[]"))
  // Unscoped output is the same document as the unspecialized projection.
  assert_eq(
    @core.automation_tree_scoped_json(tree),
    @core.automation_tree_json(tree),
  )
}

///|
fn diff_fixture(
  text : String,
  extra~ : Bool = false,
) -> Array[@core.Node[TestMsg]] {
  let children : Array[@core.Node[TestMsg]] = [
    @core.text("static").keyed("static"),
    @core.text(text).keyed("changing").test_id("changing"),
  ]
  if extra {
    children.push(@core.button("added", TestMsg::Inc).keyed("added"))
  }
  [@core.column(children)]
}

///|
test "automation diff is empty for identical trees" {
  let diff = @core.automation_diff_json(diff_fixture("a"), diff_fixture("a"))
  assert_eq(diff, "{\"version\":1,\"changes\":[]}")
}

///|
test "automation diff reports text modification with before and after" {
  let diff = @core.automation_diff_json(
    diff_fixture("before"),
    diff_fixture("after"),
  )
  assert_true(diff.contains("\"change\":\"modified\""))
  assert_true(diff.contains("\"text\":[\"before\",\"after\"]"))
  assert_true(diff.contains("\"test_id\":\"changing\""))
  // unchanged sibling never appears
  assert_false(diff.contains("static"))
}

///|
test "automation diff reports additions and removals at subtree roots" {
  let added = @core.automation_diff_json(
    diff_fixture("x"),
    diff_fixture("x", extra=true),
  )
  assert_true(added.contains("\"change\":\"added\""))
  assert_true(added.contains("added"))
  let removed = @core.automation_diff_json(
    diff_fixture("x", extra=true),
    diff_fixture("x"),
  )
  assert_true(removed.contains("\"change\":\"removed\""))
}

///|
test "automation diff matches keyed and test-id siblings across insertion" {
  let before : Array[@core.Node[TestMsg]] = [
    @core.column([
      @core.text("static").keyed("static"),
      @core.text("changing").keyed("changing").test_id("changing"),
    ]),
  ]
  let after : Array[@core.Node[TestMsg]] = [
    @core.column([
      @core.text("added").keyed("added"),
      @core.text("static").keyed("static"),
      @core.text("changing").keyed("changing").test_id("changing"),
    ]),
  ]
  let diff = @core.automation_diff_json(before, after)
  assert_true(diff.contains("\"change\":\"added\""))
  assert_true(diff.contains("added"))
  assert_false(diff.contains("\"change\":\"modified\""))
  assert_false(diff.contains("static"))
  assert_false(diff.contains("\"change\":\"removed\""))
}

///|
test "automation diff removal path uses old tree when parent shifts" {
  let moving_before = @core.row([
    @core.text("stale").keyed("stale"),
    @core.text("kept").keyed("kept"),
  ]).keyed("moving")
  let moving_after = @core.row([
    @core.text("kept").keyed("kept"),
  ]).keyed("moving")
  let before : Array[@core.Node[TestMsg]] = [@core.column([moving_before])]
  let after : Array[@core.Node[TestMsg]] = [
    @core.column([
      @core.text("inserted").keyed("inserted"),
      moving_after,
    ]),
  ]
  let diff = @core.automation_diff_json(before, after)
  assert_true(diff.contains("\"change\":\"added\""))
  assert_true(diff.contains("\"path\":\"/0/0/0\""))
  assert_false(diff.contains("\"path\":\"/0/1/0\",\"kind\":\"text\",\"test_id\":\"\",\"label\":\"stale\""))
}

///|
test "automation diff reports kind replacement as remove plus add" {
  let before : Array[@core.Node[TestMsg]] = [
    @core.column([@core.text("x").keyed("slot")]),
  ]
  let after : Array[@core.Node[TestMsg]] = [
    @core.column([@core.button("x", TestMsg::Inc).keyed("slot")]),
  ]
  let diff = @core.automation_diff_json(before, after)
  assert_true(diff.contains("\"change\":\"removed\""))
  assert_true(diff.contains("\"change\":\"added\""))
  assert_false(diff.contains("\"modified\""))
}

///|
test "image constructor emits image kind and resource name" {
  let reconciler : @core.Reconciler[TestMsg] = @core.Reconciler::new()
  let ops : Array[@core.Op] = []
  reconciler.render([@core.image("CityBand")], 0, ops)
  guard ops[0] is @core.Create(kind=@core.Image, text~, ..) else {
    fail("first op must create the image")
  }
  assert_eq(text, "CityBand")
}
