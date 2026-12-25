///|
test "initial commit mounts declarative primitive tree and allocates stable ids" {
  let tree = @wire_v3.RetainedTree::new()
  let view = @wire_v3.column(modifiers=[@wire_v3.Modifier::Gap(8.0)], children=[
    @wire_v3.text("Count: 0"),
    @wire_v3.button("Increment", action="increment"),
  ])
  let first = tree.commit(view)
  assert_eq(first.rev, 1)
  assert_eq(first.stats.mounted, 3)
  assert_eq(first.stats.updated, 0)
  assert_eq(first.ops.length(), 3)
  assert_eq(tree.node_count(), 3)
}

///|
test "scalar text change emits only UpdateProps with zero remounts" {
  let tree = @wire_v3.RetainedTree::new()
  let make_view = fn(count : Int32) {
    @wire_v3.column(children=[
      @wire_v3.text("Count: \{count}"),
      @wire_v3.button("Increment", action="increment"),
    ])
  }
  ignore(tree.commit(make_view(0)))
  let delta = tree.commit(make_view(1))
  assert_eq(delta.rev, 2)
  assert_eq(delta.stats.mounted, 0)
  assert_eq(delta.stats.removed, 0)
  assert_eq(delta.stats.moved, 0)
  assert_eq(delta.stats.updated, 1)
  assert_eq(delta.ops.length(), 1)
  assert_eq(
    delta.ops[0].to_json().stringify(),
    "{\"op\":\"update_props\",\"id\":2,\"spec\":{\"kind\":\"text\",\"text\":\"Count: 1\"},\"modifiers\":[]}",
  )
}

///|
test "memo_hash enables O(1) early-cutoff skipping on unchanged subtrees" {
  let tree = @wire_v3.RetainedTree::new()
  let sidebar = @wire_v3.column(key="sidebar", children=[
    @wire_v3.text("Navigation"),
    @wire_v3.text("Settings"),
  ]).with_memo(1001L)
  let v1 = @wire_v3.row(children=[sidebar, @wire_v3.text("Page A")])
  ignore(tree.commit(v1))

  // Even with a stub memo placeholder carrying the same hash, diff skips it.
  let sidebar_cached = @wire_v3.column(key="sidebar").with_memo(1001L)
  let v2 = @wire_v3.row(children=[sidebar_cached, @wire_v3.text("Page B")])
  let res = tree.commit(v2)
  assert_eq(res.stats.skipped_memos, 1)
  assert_eq(res.stats.updated, 1)
  assert_eq(res.stats.mounted, 0)
  assert_eq(res.stats.removed, 0)
  assert_eq(res.ops.length(), 1)
}

///|
test "keyed list reorder, insert, and remove preserve node identity" {
  let tree = @wire_v3.RetainedTree::new()
  let v1 = @wire_v3.column(children=[
    @wire_v3.text("Alpha", key="a"),
    @wire_v3.text("Beta", key="b"),
    @wire_v3.text("Gamma", key="c"),
  ])
  ignore(tree.commit(v1))

  // Remove "b", swap "c" before "a", insert "d" at end, and edit "a" text.
  let v2 = @wire_v3.column(children=[
    @wire_v3.text("Gamma", key="c"),
    @wire_v3.text("Alpha!", key="a"),
    @wire_v3.text("Delta", key="d"),
  ])
  let res = tree.commit(v2)
  assert_eq(res.stats.removed, 1)
  assert_eq(res.stats.mounted, 1)
  assert_eq(res.stats.moved, 1)
  assert_eq(res.stats.updated, 1)
  assert_eq(tree.node_count(), 4)
}

///|
test "node kind change replaces node cleanly with Remove and Mount" {
  let tree = @wire_v3.RetainedTree::new()
  ignore(tree.commit(@wire_v3.column(children=[@wire_v3.text("Idle")])))
  let res = tree.commit(
    @wire_v3.column(children=[@wire_v3.button("Retry", action="retry")]),
  )
  assert_eq(res.stats.removed, 1)
  assert_eq(res.stats.mounted, 1)
  assert_eq(res.ops.length(), 2)
}

///|
test "reset emits atomic Reset fallback and increments revision" {
  let tree = @wire_v3.RetainedTree::new()
  ignore(tree.commit(@wire_v3.text("Before")))
  let res = tree.reset(@wire_v3.text("Recovered"))
  assert_eq(res.rev, 2)
  assert_eq(res.ops.length(), 1)
  assert_eq(
    @wire_v3.encode_wire_message(res.rev, res.ops).stringify(),
    "{\"version\":3,\"rev\":2,\"ops\":[{\"op\":\"reset\",\"root\":{\"spec\":{\"kind\":\"text\",\"text\":\"Recovered\"}}}]}",
  )
}

///|
test "analytic spring evaluates deterministically for virtual clock testing" {
  let spring = @wire_v3.SpringConfig::snappy()
  assert_eq(spring.evaluate(0.0, 100.0, 0.0), 0.0)
  let mid = spring.evaluate(0.0, 100.0, 0.08)
  assert_true(mid > 10.0 && mid < 120.0)
  let settled = spring.evaluate(0.0, 100.0, 2.0)
  assert_true(settled > 99.9 && settled < 100.1)
}

///|
test "semantics, spring modifiers, and host events serialize cleanly" {
  let node = @wire_v3.button("Save", action="save", modifiers=[
    @wire_v3.Modifier::A11y(
      @wire_v3.Semantics::new(
        role=@wire_v3.SemanticRole::Button,
        label="Save document",
        live_region=@wire_v3.LiveRegion::Polite,
      ),
    ),
    @wire_v3.Modifier::Spring(
      @wire_v3.SpringProp::Opacity,
      1.0,
      @wire_v3.SpringConfig::gentle(),
    ),
  ])
  let encoded = node.to_json().stringify()
  assert_true(encoded.contains("\"role\":\"button\""))
  assert_true(encoded.contains("\"live_region\":\"polite\""))
  assert_true(encoded.contains("\"kind\":\"spring\""))
  assert_eq(
    @wire_v3.action_event_json("save", 4).stringify(),
    "{\"type\":\"dengui.action\",\"node\":4,\"action\":\"save\"}",
  )
  assert_eq(
    @wire_v3.input_event_json("rename", 5, "Ada").stringify(),
    "{\"type\":\"dengui.input\",\"node\":5,\"action\":\"rename\",\"value\":\"Ada\"}",
  )
}

///|
test "cross-platform expression modifiers serialize into Wire v3 JSON" {
  let node = @wire_v3.column(modifiers=[
    @wire_v3.Modifier::HoverStyle(None, Some(1.04), None, Some(-2.5)),
    @wire_v3.Modifier::PressStyle(Some(0.94), None, None),
    @wire_v3.Modifier::Rotate(15.0),
    @wire_v3.Modifier::Presentation(
      @wire_v3.ModalStyle::Popover,
      Some("btn-popover"),
    ),
    @wire_v3.Modifier::Presentation(@wire_v3.ModalStyle::Drawer, None),
    @wire_v3.Modifier::MatchedId("hero_card"),
    @wire_v3.Modifier::ContextMenu([
      @wire_v3.ContextMenuItem::new("切换列", "toggle_task:task_shader"),
      @wire_v3.ContextMenuItem::new(
        "删除任务",
        "delete_task:task_shader",
        destructive=true,
      ),
    ]),
  ])
  let encoded = node.to_json().stringify()
  assert_true(encoded.contains("\"kind\":\"hover_style\""))
  assert_true(encoded.contains("\"scale\":1.04"))
  assert_true(encoded.contains("\"rotate\":-2.5"))
  assert_true(encoded.contains("\"kind\":\"press_style\""))
  assert_true(encoded.contains("\"scale\":0.94"))
  assert_true(encoded.contains("\"kind\":\"rotate\""))
  assert_true(encoded.contains("\"kind\":\"presentation\""))
  assert_true(encoded.contains("\"style\":\"popover\""))
  assert_true(encoded.contains("\"style\":\"drawer\""))
  assert_true(encoded.contains("\"anchor_id\":\"btn-popover\""))
  assert_true(encoded.contains("\"kind\":\"matched_id\""))
  assert_true(encoded.contains("\"id\":\"hero_card\""))
  assert_true(encoded.contains("\"kind\":\"context_menu\""))
  assert_true(encoded.contains("\"destructive\":true"))
}

///|
test "LIS reconciliation rotates 5-item keyed list with a single Move" {
  let tree = @wire_v3.RetainedTree::new()
  let make_list = fn(keys : Array[String]) {
    @wire_v3.column(
      children=keys.map(fn(k) { @wire_v3.text(k, key=k) }),
    )
  }
  ignore(tree.commit(make_list(["a", "b", "c", "d", "e"])))

  // Rotate last item to front: LIS [a, b, c, d] stays anchored -> 1 Move.
  let r1 = tree.commit(make_list(["e", "a", "b", "c", "d"]))
  assert_eq(r1.stats.mounted, 0)
  assert_eq(r1.stats.removed, 0)
  assert_eq(r1.stats.moved, 1)

  // Rotate first item to end: LIS [a, b, c, d] stays anchored -> 1 Move.
  let r2 = tree.commit(make_list(["a", "b", "c", "d", "e"]))
  assert_eq(r2.stats.mounted, 0)
  assert_eq(r2.stats.removed, 0)
  assert_eq(r2.stats.moved, 1)
}

///|
test "LIS reconciliation handles reorder with tag replacement, insert, and remove" {
  let tree = @wire_v3.RetainedTree::new()
  ignore(
    tree.commit(
      @wire_v3.column(children=[
        @wire_v3.text("A", key="a"),
        @wire_v3.text("B", key="b"),
        @wire_v3.text("C", key="c"),
        @wire_v3.text("D", key="d"),
      ]),
    ),
  )

  // Remove "b", replace "c" tag (Text -> Button), insert "e", move "d" to front.
  let res = tree.commit(
    @wire_v3.column(children=[
      @wire_v3.text("D", key="d"),
      @wire_v3.text("A", key="a"),
      @wire_v3.button("C", action="c_act", key="c"),
      @wire_v3.text("E", key="e"),
    ]),
  )
  assert_eq(res.stats.removed, 2) // "b" removed + old "c" replaced
  assert_eq(res.stats.mounted, 2) // new "c" button + "e"
  assert_eq(res.stats.moved, 1) // only "d" moves; "a" and "c" stay in LIS
  assert_eq(tree.node_count(), 5)
}

///|
test "virtual_list serializes params and skips 999 memoized rows on single edit" {
  let make_rows = fn(changed_idx : Int32, label : String) {
    let items : Array[@wire_v3.Node] = []
    for i = 0; i < 1000; i = i + 1 {
      let text_val = if i == changed_idx { label } else { "Row #\{i}" }
      let memo = if i == changed_idx { 2L } else { 1L }
      items.push(@wire_v3.text(text_val, key="r:\{i}").with_memo(memo))
    }
    @wire_v3.virtual_list(
      item_extent=50.0,
      horizontal=false,
      overscan=3,
      children=items,
    )
  }
  let v1 = make_rows(-1, "")
  let header = v1.kind.to_json().stringify()
  assert_true(header.contains("\"kind\":\"virtual_list\""))
  assert_true(header.contains("\"horizontal\":false"))
  assert_true(header.contains("\"item_extent\":50"))
  assert_true(header.contains("\"overscan\":3"))

  let tree = @wire_v3.RetainedTree::new()
  let first = tree.commit(v1)
  assert_eq(first.stats.mounted, 1001)

  let delta = tree.commit(make_rows(500, "Row #500 (Updated)"))
  assert_eq(delta.stats.skipped_memos, 999)
  assert_eq(delta.stats.updated, 1)
  assert_eq(delta.stats.mounted, 0)
  assert_eq(delta.stats.removed, 0)
  assert_eq(delta.ops.length(), 1)
}

///|
test "input serializes optional on_submit action cleanly" {
  let plain = @wire_v3.input("", action="q")
  assert_false(plain.to_json().stringify().contains("on_submit"))

  let submittable = @wire_v3.input(
    "hello",
    action="q",
    placeholder="Search",
    input_kind=@wire_v3.InputKind::Search,
    on_submit="submit_form",
  )
  let encoded = submittable.to_json().stringify()
  assert_true(encoded.contains("\"input_kind\":\"search\""))
  assert_true(encoded.contains("\"on_submit\":\"submit_form\""))
}
