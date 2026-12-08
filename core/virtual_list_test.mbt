///|
priv enum VirtualMsg {
  Scrolled(Double)
  ViewportChanged(Double)
}

///|
fn virtual_measure(
  text : String,
  size : Double,
  _bold : Bool,
  max_w : Double,
) -> (Double, Double) {
  let char_w = size * 0.5
  let line_h = size * 1.2
  let natural_w = text.length().to_double() * char_w
  if natural_w <= max_w {
    (natural_w, line_h)
  } else {
    let lines = (natural_w / max_w).ceil()
    (max_w, line_h * lines)
  }
}

///|
fn fixed_row(index : Int32) -> @core.Node[VirtualMsg] {
  @core.row([@core.text("row " + index.to_string())], props=[
    @core.Height(@core.Size::Px(40.0)),
    @core.Width(@core.Size::Fill),
  ]).keyed("row." + index.to_string())
}

///|
fn[Msg] key_exists(node : @core.Node[Msg], key : String) -> Bool {
  if node.key == key {
    return true
  }
  for child in node.children {
    if key_exists(child, key) {
      return true
    }
  }
  false
}

///|
test "virtual window tracks scroll offset with pixel overscan" {
  let initial = @core.virtual_window(100, 40.0, 0.0, 100.0)
  assert_eq(initial.start, 0)
  assert_eq(initial.end, 3)
  assert_eq(initial.leading, 0.0)
  assert_eq(initial.trailing, 3880.0)

  let middle = @core.virtual_window(
    100,
    40.0,
    405.0,
    100.0,
    overscan=80.0,
  )
  assert_eq(middle.start, 8)
  assert_eq(middle.end, 15)
  assert_eq(middle.leading, 320.0)
  assert_eq(middle.trailing, 3400.0)

  let bottom = @core.virtual_window(100, 40.0, 3900.0, 100.0)
  assert_eq(bottom.start, 97)
  assert_eq(bottom.end, 100)
  assert_eq(bottom.trailing, 0.0)

  let negative_overscan = @core.virtual_window(
    100,
    40.0,
    405.0,
    100.0,
    overscan=-80.0,
  )
  assert_eq(negative_overscan.start, 10)
  assert_eq(negative_overscan.end, 13)

  let clamped = @core.virtual_window(100, 40.0, 999999.0, 100.0)
  assert_eq(clamped.start, 97)
  assert_eq(clamped.end, 100)
  let negative_offset = @core.virtual_window(100, 40.0, -50.0, 100.0)
  assert_eq(negative_offset.start, 0)
  assert_eq(negative_offset.end, 3)
}

///|
test "invalid virtual geometry falls back to full materialization" {
  let window = @core.virtual_window(20, 40.0, 0.0, 0.0)
  assert_eq(window.start, 0)
  assert_eq(window.end, 20)
  let list = @core.virtual_list(
    20,
    40.0,
    0.0,
    0.0,
    fixed_row,
    key="rows",
  )
  assert_eq(list.children.length(), 20)
}

///|
test "virtual list preserves full scroll extent with bounded children" {
  let list = @core.virtual_list(
    1000,
    40.0,
    500.0,
    220.0,
    fixed_row,
    overscan=80.0,
    key="rows",
    props=[@core.Width(@core.Size::Fill)],
  )
  let tree : @core.Node[VirtualMsg] = @core.scroll(list, key="list", props=[
    @core.Height(@core.Size::Px(220.0)),
    @core.Width(@core.Size::Fill),
  ])
  let b = @core.layout(tree, 0.0, 0.0, 400.0, virtual_measure)
  assert_eq(b.h, 220.0)
  assert_eq(b.content_h, 40000.0)
  let content = b.children[0]
  assert_true(content.children.length() < 20)
  assert_true(key_exists(list, "row.10"))
  assert_true(key_exists(list, "row.17"))
  assert_false(key_exists(list, "row.0"))
  assert_false(key_exists(list, "row.30"))
}

///|
priv struct VirtualModel {
  count : Int32
  scroll_offset : Double
  viewport_height : Double
}

///|
fn virtual_update(msg : VirtualMsg, model : VirtualModel) -> VirtualModel {
  match msg {
    Scrolled(offset) => { ..model, scroll_offset: offset }
    ViewportChanged(height) => { ..model, viewport_height: height }
  }
}

///|
fn virtual_view(model : VirtualModel) -> Array[@core.Node[VirtualMsg]] {
  [
    @core.scroll(
      @core.virtual_list(
        model.count,
        40.0,
        model.scroll_offset,
        model.viewport_height,
        fixed_row,
        overscan=80.0,
        key="rows",
        props=[@core.Width(@core.Size::Fill)],
      ),
      key="list",
      props=[
        @core.Height(@core.Size::Px(220.0)),
        @core.Width(@core.Size::Fill),
      ],
    )
    .on_scroll(fn(offset) { VirtualMsg::Scrolled(offset) })
    .on_viewport(fn(height) { VirtualMsg::ViewportChanged(height) }),
  ]
}

///|
test "scroll readback moves the materialized virtual window" {
  let app = @core.CanvasApp::new(
    { count: 1000, scroll_offset: 0.0, viewport_height: 220.0 },
    virtual_update,
    virtual_view,
  )
  ignore(app.render(400.0, virtual_measure, height=220.0))
  let initial_nodes = virtual_view(app.get_model())
  assert_true(key_exists(initial_nodes[0], "row.0"))
  assert_false(key_exists(initial_nodes[0], "row.20"))

  assert_true(app.wheel(20.0, 20.0, 500.0))
  assert_eq(app.get_model().scroll_offset, 500.0)
  ignore(app.render(400.0, virtual_measure, height=220.0))
  let scrolled_nodes = virtual_view(app.get_model())
  assert_false(key_exists(scrolled_nodes[0], "row.0"))
  assert_true(key_exists(scrolled_nodes[0], "row.10"))
  assert_true(key_exists(scrolled_nodes[0], "row.19"))
  assert_false(key_exists(scrolled_nodes[0], "row.20"))
}

///|
fn virtual_fill_view(model : VirtualModel) -> Array[@core.Node[VirtualMsg]] {
  [
    @core.scroll(
      @core.virtual_list(
        model.count,
        40.0,
        model.scroll_offset,
        model.viewport_height,
        fixed_row,
        overscan=80.0,
        key="rows",
        props=[@core.Width(@core.Size::Fill)],
      ),
      key="list",
      props=[@core.Height(@core.Size::Fill), @core.Width(@core.Size::Fill)],
    ).on_viewport(fn(height) { VirtualMsg::ViewportChanged(height) }),
  ]
}

///|
test "canvas viewport fact is queued then applied without render reentrancy" {
  let app = @core.CanvasApp::new(
    { count: 1000, scroll_offset: 0.0, viewport_height: 80.0 },
    virtual_update,
    virtual_fill_view,
  )
  ignore(app.render(400.0, virtual_measure, height=320.0))
  assert_eq(app.get_model().viewport_height, 80.0)
  assert_true(app.drain_viewport_events())
  assert_eq(app.get_model().viewport_height, 320.0)
  assert_false(app.drain_viewport_events())

  ignore(app.render(400.0, virtual_measure, height=320.0))
  let nodes = virtual_fill_view(app.get_model())
  assert_true(key_exists(nodes[0], "row.9"))
  assert_false(key_exists(nodes[0], "row.12"))
}

///|
fn virtual_reconcile_tree(offset : Double) -> @core.Node[VirtualMsg] {
  @core.scroll(
    @core.virtual_list(
      1000,
      40.0,
      offset,
      220.0,
      fixed_row,
      overscan=80.0,
      key="rows",
      props=[@core.Width(@core.Size::Fill)],
    ),
    key="list",
    props=[
      @core.Height(@core.Size::Px(220.0)),
      @core.Width(@core.Size::Fill),
    ],
  )
}

///|
test "virtual window movement reuses overlapping keyed rows" {
  let reconciler : @core.Reconciler[VirtualMsg] = @core.Reconciler::new()
  let initial_ops : Array[@core.Op] = []
  reconciler.render([virtual_reconcile_tree(200.0)], 0, initial_ops)
  let ops : Array[@core.Op] = []
  reconciler.render([virtual_reconcile_tree(240.0)], 0, ops)

  let created_keys : Array[String] = []
  let mut removes = 0
  for op in ops {
    match op {
      @core.Create(key~, ..) =>
        if key.has_prefix("row.") {
          created_keys.push(key)
        }
      @core.Remove(..) => removes = removes + 1
      _ => ()
    }
  }
  assert_eq(created_keys, ["row.13"])
  assert_eq(removes, 1)
  assert_true(ops.length() <= 8)
}

///|
fn horizontal_viewport_view(
  _model : VirtualModel,
) -> Array[@core.Node[VirtualMsg]] {
  let items : Array[@core.Node[VirtualMsg]] = []
  for i = 0; i < 10; i = i + 1 {
    items.push(
      @core.text("cell " + i.to_string(), props=[
        @core.Width(@core.Size::Px(100.0)),
        @core.Height(@core.Size::Px(40.0)),
      ]),
    )
  }
  [
    @core.scroll(
      @core.row(items),
      key="strip",
      axis=@core.ScrollAxis::Horizontal,
      props=[
        @core.Height(@core.Size::Px(120.0)),
        @core.Width(@core.Size::Fill),
      ],
    ).on_viewport(fn(height) { VirtualMsg::ViewportChanged(height) }),
  ]
}

///|
test "horizontal scroll viewport fact is height, not main-axis width" {
  let app = @core.CanvasApp::new(
    { count: 0, scroll_offset: 0.0, viewport_height: 0.0 },
    virtual_update,
    horizontal_viewport_view,
  )
  ignore(app.render(300.0, virtual_measure, height=600.0))
  assert_true(app.drain_viewport_events())
  assert_eq(app.get_model().viewport_height, 120.0)
  // A width change alters the horizontal scroller's main-axis extent only;
  // it is not a new viewport fact.
  ignore(app.render(500.0, virtual_measure, height=600.0))
  assert_false(app.drain_viewport_events())
  assert_eq(app.get_model().viewport_height, 120.0)
}

///|
test "canvas observation render queues no viewport facts" {
  let app = @core.CanvasApp::new(
    { count: 1000, scroll_offset: 0.0, viewport_height: 80.0 },
    virtual_update,
    virtual_fill_view,
  )
  ignore(app.render_observation(400.0, virtual_measure, height=320.0))
  assert_false(app.drain_viewport_events())
  assert_eq(app.get_model().viewport_height, 80.0)
  // Observation must not record the height either: the first real pull
  // still reports it.
  ignore(app.render(400.0, virtual_measure, height=320.0))
  assert_true(app.drain_viewport_events())
  assert_eq(app.get_model().viewport_height, 320.0)
}
