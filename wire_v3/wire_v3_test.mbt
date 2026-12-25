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

///|
test "all primitive constructors, tags, and JSON encodings cover full schema" {
  let kinds : Array[@wire_v3.InputKind] = [
    Plain,
    Multiline,
    Password,
    Email,
    Number,
    Search,
  ]
  let kind_strs = kinds.map(@wire_v3.InputKind::to_wire_string)
  assert_eq(kind_strs, [
    "plain", "multiline", "password", "email", "number", "search",
  ])

  let nodes : Array[@wire_v3.Node] = [
    @wire_v3.column(key="c"),
    @wire_v3.row(key="r"),
    @wire_v3.overlay(key="o"),
    @wire_v3.wrap(key="w"),
    @wire_v3.text("hi"),
    @wire_v3.button("ok", action="ok", disabled=true),
    @wire_v3.input(
      "v",
      action="in",
      input_kind=@wire_v3.InputKind::Password,
      disabled=true,
      on_submit="go",
    ),
    @wire_v3.scroll(horizontal=true),
    @wire_v3.virtual_list(item_extent=40.0, horizontal=true, overscan=2),
    @wire_v3.image("https://example.com/a.png", alt="a"),
    @wire_v3.path("M0 0 L10 10", color="#000", stroke_width=2.0),
    @wire_v3.modal(true, on_dismiss="close"),
    @wire_v3.custom_slot("shader_hero", slice_key="shader"),
    @wire_v3.slider(0.5, min=0.0, max=1.0, action="slide", disabled=false),
  ]
  let tags = nodes.map(fn(n) { n.kind.tag() })
  assert_eq(tags, [
    "column", "row", "overlay", "wrap", "text", "button", "input", "scroll",
    "virtual_list", "image", "path", "modal", "custom_slot", "slider",
  ])
  for n in nodes {
    assert_true(n.to_json().stringify().contains("\"spec\":{"))
  }

  let wrapped = @wire_v3.text("x").with_key("k1").with_memo(42L)
  assert_eq(wrapped.key, Some("k1"))
  assert_eq(wrapped.memo_hash, Some(42L))
}

///|
test "spring damping regimes and all algebraic modifiers serialize cleanly" {
  let spring_props : Array[@wire_v3.SpringProp] = [
    Opacity,
    TranslateX,
    TranslateY,
    Scale,
  ]
  assert_eq(
    spring_props.map(@wire_v3.SpringProp::to_wire_string),
    ["opacity", "translate_x", "translate_y", "scale"],
  )

  let crit = @wire_v3.SpringConfig::new(stiffness=100.0, damping=20.0, mass=1.0)
  let over = @wire_v3.SpringConfig::new(stiffness=100.0, damping=40.0, mass=1.0)
  let bouncy = @wire_v3.SpringConfig::bouncy()
  let clamped = @wire_v3.SpringConfig::new(
    stiffness=-1.0,
    damping=-1.0,
    mass=0.0,
  )
  assert_eq(clamped.stiffness, 320.0)
  assert_eq(clamped.damping, 28.0)
  assert_eq(clamped.mass, 1.0)
  assert_eq(crit.evaluate(5.0, 5.0, 0.5), 5.0)
  let crit_mid = crit.evaluate(0.0, 100.0, 0.1)
  assert_true(crit_mid > 0.0 && crit_mid < 100.0)
  let over_mid = over.evaluate(0.0, 100.0, 0.1)
  assert_true(over_mid > 0.0 && over_mid < 100.0)
  assert_true(bouncy.evaluate(0.0, 100.0, 0.2) > 50.0)

  let roles : Array[@wire_v3.SemanticRole] = [
    None,
    Button,
    Heading,
    TextField,
    Checkbox,
    Switch,
    Alert,
    Status,
    Dialog,
    Navigation,
    List,
    ListItem,
  ]
  assert_eq(roles.length(), 12)
  for r in roles {
    assert_true(r.to_wire_string().length() > 0)
  }

  let mods : Array[@wire_v3.Modifier] = [
    @wire_v3.Modifier::Padding(1.0, 2.0, 3.0, 4.0),
    @wire_v3.Modifier::Gap(6.0),
    @wire_v3.Modifier::AlignItems(@wire_v3.Align::Start),
    @wire_v3.Modifier::AlignItems(@wire_v3.Align::Center),
    @wire_v3.Modifier::AlignItems(@wire_v3.Align::End),
    @wire_v3.Modifier::AlignItems(@wire_v3.Align::Stretch),
    @wire_v3.Modifier::JustifyContent(@wire_v3.Justify::Start),
    @wire_v3.Modifier::JustifyContent(@wire_v3.Justify::Center),
    @wire_v3.Modifier::JustifyContent(@wire_v3.Justify::End),
    @wire_v3.Modifier::JustifyContent(@wire_v3.Justify::SpaceBetween),
    @wire_v3.Modifier::JustifyContent(@wire_v3.Justify::SpaceAround),
    @wire_v3.Modifier::Width(100.0),
    @wire_v3.Modifier::Height(50.0),
    @wire_v3.Modifier::MinWidth(20.0),
    @wire_v3.Modifier::MaxWidth(200.0),
    @wire_v3.Modifier::Flex(1.0),
    @wire_v3.Modifier::Background("#FFF"),
    @wire_v3.Modifier::Foreground("#000"),
    @wire_v3.Modifier::CornerRadius(8.0),
    @wire_v3.Modifier::Opacity(0.8),
    @wire_v3.Modifier::FontSize(14.0),
    @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Regular),
    @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Medium),
    @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Semibold),
    @wire_v3.Modifier::FontWeight(@wire_v3.FontWeight::Bold),
    @wire_v3.Modifier::MaxLines(2),
    @wire_v3.Modifier::TextAlign(@wire_v3.TextAlign::Start),
    @wire_v3.Modifier::TextAlign(@wire_v3.TextAlign::Center),
    @wire_v3.Modifier::TextAlign(@wire_v3.TextAlign::End),
    @wire_v3.Modifier::LineHeight(1.4),
    @wire_v3.Modifier::Border(1.0, "#DDD"),
    @wire_v3.Modifier::Gradient(90.0, ["#000", "#FFF"]),
    @wire_v3.Modifier::Material(@wire_v3.MaterialStyle::Thin),
    @wire_v3.Modifier::Material(@wire_v3.MaterialStyle::Regular),
    @wire_v3.Modifier::Material(@wire_v3.MaterialStyle::Thick),
    @wire_v3.Modifier::Shadow(2),
    @wire_v3.Modifier::ClipCircle,
    @wire_v3.Modifier::ClipBounds,
    @wire_v3.Modifier::AspectRatio(1.5),
    @wire_v3.Modifier::ImageFit(@wire_v3.ImageFit::Contain),
    @wire_v3.Modifier::ImageFit(@wire_v3.ImageFit::Cover),
    @wire_v3.Modifier::SafeAreaInset(true, false, true, false),
    @wire_v3.Modifier::OnTap("tap"),
    @wire_v3.Modifier::HoverStyle(Some("#EEE"), None, Some(0.9), None),
    @wire_v3.Modifier::PressStyle(None, Some(0.8), Some(-1.0)),
    @wire_v3.Modifier::Presentation(@wire_v3.ModalStyle::Center, None),
    @wire_v3.Modifier::Presentation(@wire_v3.ModalStyle::Sheet, None),
    @wire_v3.Modifier::Presentation(@wire_v3.ModalStyle::Fullscreen, None),
    @wire_v3.Modifier::Draggable("card:1"),
    @wire_v3.Modifier::DropTarget("col:done"),
    @wire_v3.Modifier::A11y(
      @wire_v3.Semantics::new(
        role=@wire_v3.SemanticRole::Status,
        label="Done",
        hint="Tap to inspect",
        value="100%",
        live_region=@wire_v3.LiveRegion::Assertive,
        disabled=true,
      ),
    ),
  ]
  let encoded = @wire_v3.encode_modifiers(mods).stringify()
  assert_true(encoded.contains("\"kind\":\"min_width\""))
  assert_true(encoded.contains("\"kind\":\"max_width\""))
  assert_true(encoded.contains("\"kind\":\"max_lines\""))
  assert_true(encoded.contains("\"kind\":\"text_align\""))
  assert_true(encoded.contains("\"kind\":\"line_height\""))
  assert_true(encoded.contains("\"kind\":\"clip_bounds\""))
  assert_true(encoded.contains("\"kind\":\"safe_area_inset\""))
  assert_true(encoded.contains("\"kind\":\"draggable\""))
  assert_true(encoded.contains("\"kind\":\"drop_target\""))
  assert_true(encoded.contains("\"live_region\":\"assertive\""))
  assert_true(encoded.contains("\"disabled\":true"))
}
