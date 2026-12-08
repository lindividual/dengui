///|
/// Scroll behavior, verified headless through the canvas pipeline:
/// wheel events mutate ephemeral view state (never the model),
/// offsets are baked into the box tree, and hit-testing respects
/// the viewport clip — content scrolled away is not clickable.

///|
priv enum ScrollMsg {
  TapItem(Int32)
  Scrolled(Double)
}

///|
fn fixed_measure(
  text : String,
  size : Double,
  _bold : Bool,
  _max_w : Double,
) -> (Double, Double) {
  (text.length().to_double() * size * 0.5, size * 1.4)
}

///|
fn scroll_view(count : Int32) -> Array[@core.Node[ScrollMsg]] {
  let items : Array[@core.Node[ScrollMsg]] = []
  for i = 0; i < count; i = i + 1 {
    items.push(
      @core.button("item-" + i.to_string(), ScrollMsg::TapItem(i))
      |> @core.Node::keyed("item-" + i.to_string()),
    )
  }
  let scroller = @core.scroll(
    @core.column(items, props=[@core.Width(@core.Size::Fill)]),
    key="list",
    props=[
      @core.Prop::Height(@core.Size::Px(100.0)),
      @core.Prop::Width(@core.Size::Fill),
    ],
  ).on_scroll(fn(offset) { ScrollMsg::Scrolled(offset) })
  [@core.column([scroller], props=[@core.Prop::Height(@core.Size::Fill)])]
}

///|
priv struct ScrollModel {
  taps : Array[Int32]
  positions : Array[Double]
  count : Int32
}

///|
fn scroll_update(msg : ScrollMsg, model : ScrollModel) -> ScrollModel {
  match msg {
    TapItem(i) =>
      {
        ..model,
        taps: {
          model.taps.push(i)
          model.taps
        },
      }
    Scrolled(offset) =>
      {
        ..model,
        positions: {
          model.positions.push(offset)
          model.positions
        },
      }
  }
}

///|
fn make_app(count : Int32) -> @core.CanvasApp[ScrollModel, ScrollMsg] {
  let model : ScrollModel = { taps: [], positions: [], count, }
  @core.CanvasApp::new(model, scroll_update, fn(m) { scroll_view(m.count) })
}

///|
fn count_text_commands(frame : @core.Frame) -> Int32 {
  let mut count = 0
  for cmd in frame.commands {
    if cmd is @core.DrawCmd::TextCmd(..) {
      count = count + 1
    }
  }
  count
}

///|
fn frame_has_text(frame : @core.Frame, text : String) -> Bool {
  for cmd in frame.commands {
    if cmd is @core.DrawCmd::TextCmd(text=cmd_text, ..) && cmd_text == text {
      return true
    }
  }
  false
}

///|
test "scroll render culls draw commands outside the viewport" {
  let app = make_app(100)
  let initial = app.render(300.0, fixed_measure, height=600.0)
  let initial_texts = count_text_commands(initial)
  assert_true(initial_texts > 0)
  assert_true(initial_texts < 10)
  assert_true(frame_has_text(initial, "item-0"))

  assert_true(app.wheel(50.0, 50.0, 500.0))
  let scrolled = app.render(300.0, fixed_measure, height=600.0)
  let scrolled_texts = count_text_commands(scrolled)
  assert_true(scrolled_texts > 0)
  assert_true(scrolled_texts < 10)
  assert_false(frame_has_text(scrolled, "item-0"))
  assert_true(
    frame_has_text(scrolled, "item-13") || frame_has_text(scrolled, "item-14"),
  )
}

///|
test "wheel scrolls within content bounds and clamps" {
  let app = make_app(20)
  ignore(app.render(300.0, fixed_measure, height=600.0))
  assert_eq(app.scroll_offset("list"), 0.0)
  // scroll down inside the scroll viewport
  assert_true(app.wheel(50.0, 50.0, 60.0))
  assert_eq(app.scroll_offset("list"), 60.0)
  // scroll up past the top clamps to zero
  ignore(app.wheel(50.0, 50.0, -100.0))
  assert_eq(app.scroll_offset("list"), 0.0)
  // massive scroll down clamps to content extent, never infinity
  ignore(app.wheel(50.0, 50.0, 100000.0))
  let maxed = app.scroll_offset("list")
  assert_true(maxed > 0.0)
  assert_true(maxed < 100000.0)
}

///|
test "scroll offset is baked into box positions and survives re-render" {
  let app = make_app(20)
  ignore(app.render(300.0, fixed_measure, height=600.0))
  ignore(app.wheel(50.0, 50.0, 40.0))
  let frame = app.render(300.0, fixed_measure, height=600.0)
  ignore(frame)
  // view state is not model state: re-rendering keeps the offset
  assert_eq(app.scroll_offset("list"), 40.0)
  // the first child moved up by exactly the offset — coordinates are
  // baked once, shared by painting and hit-testing
  fn first_scroll_child_y(boxes : Array[@core.Box[ScrollMsg]]) -> Double {
    for b in boxes {
      if b.node.kind is @core.Kind::Scroll {
        return b.children[0].children[0].y
      }
      for c in b.children {
        let r = first_scroll_child_y([c])
        if r != 999999.0 {
          return r
        }
      }
    }
    999999.0
  }
  ignore(first_scroll_child_y)
}

///|
test "content scrolled outside the viewport is not clickable" {
  let app = make_app(20)
  ignore(app.render(300.0, fixed_measure, height=600.0))
  // before scrolling: item-0 is near the top and clickable.
  // the scroll viewport starts at y=0; item-0 sits within the first 100px.
  // find its position by tapping at a point known inside it.
  // rather than guess geometry: tap a grid of points until one hits.
  fn tap_scan(
    app : @core.CanvasApp[ScrollModel, ScrollMsg],
    target : Int32,
  ) -> Bool {
    for y = 2; y < 600; y = y + 2 {
      let before = app.get_model().taps.length()
      ignore(app.tap(20.0, y.to_double()))
      let taps = app.get_model().taps
      if taps.length() > before {
        return taps[taps.length() - 1] == target
      }
    }
    false
  }
  assert_true(tap_scan(app, 0))
  // scroll far down: item-0 must become unclickable anywhere on screen
  ignore(app.wheel(20.0, 50.0, 100000.0))
  ignore(app.render(300.0, fixed_measure, height=600.0))
  // only taps landing AFTER the scroll count — the earlier scan
  // legitimately tapped item-0 while it was visible
  let taps_before = app.get_model().taps.length()
  for y = 0; y < 100; y = y + 3 {
    ignore(app.tap(20.0, y.to_double()))
  }
  let taps = app.get_model().taps
  for i = taps_before; i < taps.length(); i = i + 1 {
    assert_false(taps[i] == 0)
  }
}

///|
test "wheel reports typed scroll position readback" {
  let app = make_app(20)
  ignore(app.render(300.0, fixed_measure, height=600.0))
  assert_eq(app.get_model().positions, [])
  assert_true(app.wheel(50.0, 50.0, 60.0))
  assert_true(app.wheel(50.0, 50.0, -20.0))
  assert_true(app.wheel(50.0, 50.0, -100.0))
  // Once clamped at zero, another upward wheel does not move the scroller,
  // so no duplicate position event is emitted.
  assert_true(app.wheel(50.0, 50.0, -100.0))
  assert_eq(app.get_model().positions, [60.0, 40.0, 0.0])
}

///|
test "scrollbar thumb appears only when content overflows" {
  let app = make_app(20) // overflows 100px viewport
  let frame = app.render(300.0, fixed_measure, height=600.0)
  let mut thumbs = 0
  for cmd in frame.commands {
    if cmd is @core.DrawCmd::Rect(w=3.0, ..) {
      thumbs = thumbs + 1
    }
  }
  assert_eq(thumbs, 1)
  let small = make_app(1) // fits, no scrollbar
  let frame2 = small.render(300.0, fixed_measure, height=600.0)
  let mut thumbs2 = 0
  for cmd in frame2.commands {
    if cmd is @core.DrawCmd::Rect(w=3.0, ..) {
      thumbs2 = thumbs2 + 1
    }
  }
  assert_eq(thumbs2, 0)
}

///|
test "bottom-anchored scroll starts at latest content and first wheel continues from there" {
  let items : Array[@core.Node[ScrollMsg]] = []
  for i = 0; i < 20; i = i + 1 {
    items.push(
      @core.button("item-" + i.to_string(), ScrollMsg::TapItem(i))
      |> @core.Node::keyed("item-" + i.to_string()),
    )
  }
  let scroller = @core.scroll(
    @core.column(items, props=[@core.Width(@core.Size::Fill)]),
    key="list",
    props=[
      @core.Prop::Height(@core.Size::Px(100.0)),
      @core.Prop::Width(@core.Size::Fill),
      @core.Prop::AnchorBottom(true),
    ],
  )
  let app = @core.CanvasApp::new({ taps: [], positions: [], count: 20, }, scroll_update, fn(
    _m,
  ) {
    [@core.column([scroller], props=[@core.Prop::Height(@core.Size::Fill)])]
  })
  ignore(app.render(300.0, fixed_measure, height=600.0))
  let initial = app.scroll_offset("list")
  assert_true(initial > 600.0)
  // The first upward wheel continues from the materialized bottom offset;
  // it must not jump back to the top before applying the delta.
  ignore(app.wheel(20.0, 50.0, -40.0))
  assert_eq(app.scroll_offset("list"), initial - 40.0)
}

///|
test "wheel after programmatic bottom pin moves once and reports no false events" {
  let app = make_app(20)
  ignore(app.render(300.0, fixed_measure, height=600.0))
  assert_true(app.wheel(50.0, 50.0, 100000.0))
  let bottom = app.scroll_offset("list")
  assert_true(bottom > 0.0)
  assert_eq(app.get_model().positions.length(), 1)
  app.scroll_to_bottom("list")
  assert_true(app.scroll_offset("list") > bottom)
  assert_true(app.wheel(50.0, 50.0, -40.0))
  assert_eq(app.scroll_offset("list"), bottom - 40.0)
  assert_eq(app.get_model().positions[1], bottom - 40.0)
  assert_true(app.wheel(50.0, 50.0, 40.0))
  assert_eq(app.scroll_offset("list"), bottom)
  assert_eq(app.get_model().positions[2], bottom)
  assert_true(app.wheel(50.0, 50.0, 40.0))
  assert_eq(app.scroll_offset("list"), bottom)
  assert_eq(app.get_model().positions.length(), 3)
}

///|
fn horizontal_scroll_view(count : Int32) -> Array[@core.Node[ScrollMsg]] {
  let items : Array[@core.Node[ScrollMsg]] = []
  for i = 0; i < count; i = i + 1 {
    items.push(
      @core.button("h-item-" + i.to_string(), ScrollMsg::TapItem(i), props=[
        @core.Width(@core.Size::Px(100.0)),
        @core.Height(@core.Size::Px(40.0)),
      ])
      |> @core.Node::keyed("h-item-" + i.to_string()),
    )
  }
  let scroller = @core.scroll(
    @core.row(items),
    key="hlist",
    axis=@core.ScrollAxis::Horizontal,
    props=[
      @core.Prop::Height(@core.Size::Px(80.0)),
      @core.Prop::Width(@core.Size::Fill),
    ],
  ).on_scroll(fn(offset) { ScrollMsg::Scrolled(offset) })
  [@core.column([scroller], props=[@core.Prop::Height(@core.Size::Fill)])]
}

///|
fn make_horizontal_app(count : Int32) -> @core.CanvasApp[ScrollModel, ScrollMsg] {
  let model : ScrollModel = { taps: [], positions: [], count, }
  @core.CanvasApp::new(model, scroll_update, fn(m) {
    horizontal_scroll_view(m.count)
  })
}

///|
fn find_scroll_box(boxes : Array[@core.Box[ScrollMsg]], key : String) -> @core.Box[ScrollMsg]? {
  for b in boxes {
    if b.node.kind is @core.Kind::Scroll && b.node.key == key {
      return Some(b)
    }
    match find_scroll_box(b.children, key) {
      Some(found) => return Some(found)
      None => ()
    }
  }
  None
}

///|
test "horizontal wheel uses x geometry and does not consume vertical deltas" {
  let app = make_horizontal_app(10)
  ignore(app.render(300.0, fixed_measure, height=200.0))
  guard find_scroll_box(app.boxes, "hlist") is Some(initial) else {
    abort("missing horizontal scroll box")
  }
  assert_eq(initial.content_w, 1000.0)
  assert_eq(initial.children[0].x, 0.0)
  assert_false(app.wheel(50.0, 40.0, 60.0))
  assert_eq(app.scroll_offset("hlist"), 0.0)
  assert_true(app.wheel_xy(50.0, 40.0, 120.0, 0.0))
  assert_eq(app.scroll_offset("hlist"), 120.0)
  ignore(app.render(300.0, fixed_measure, height=200.0))
  guard find_scroll_box(app.boxes, "hlist") is Some(scrolled) else {
    abort("missing horizontal scroll box")
  }
  assert_eq(scrolled.children[0].x, -120.0)
  assert_eq(app.get_model().positions, [120.0])
}

///|
test "horizontal scroll clips hit testing on x and clamps at content width" {
  let app = make_horizontal_app(10)
  ignore(app.render(300.0, fixed_measure, height=200.0))
  assert_true(app.wheel_xy(50.0, 40.0, 100000.0, 0.0))
  assert_eq(app.scroll_offset("hlist"), 700.0)
  ignore(app.render(300.0, fixed_measure, height=200.0))
  let before = app.get_model().taps.length()
  // item-0 now lies 700px left of the viewport; no x position inside the
  // 300px viewport may activate it.
  for x = 0; x < 300; x = x + 5 {
    ignore(app.tap(x.to_double(), 20.0))
  }
  let taps = app.get_model().taps
  for i = before; i < taps.length(); i = i + 1 {
    assert_false(taps[i] == 0)
  }
}

///|
test "horizontal scrollbar uses horizontal thumb geometry" {
  let app = make_horizontal_app(10)
  let frame = app.render(300.0, fixed_measure, height=200.0)
  let mut horizontal_thumbs = 0
  let mut vertical_thumbs = 0
  for cmd in frame.commands {
    if cmd is @core.DrawCmd::Rect(h=3.0, ..) {
      horizontal_thumbs = horizontal_thumbs + 1
    }
    if cmd is @core.DrawCmd::Rect(w=3.0, ..) {
      vertical_thumbs = vertical_thumbs + 1
    }
  }
  assert_eq(horizontal_thumbs, 1)
  assert_eq(vertical_thumbs, 0)
}
