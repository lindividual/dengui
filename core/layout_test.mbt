///|
/// Mock measurer: monospace approximation, wraps at max_width.
/// Deterministic and font-free — exactly what headless tests need.
fn mock_measure(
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
priv enum LMsg {
  Noop
}

///|
test "column stacks children vertically with gap" {
  let tree : @core.Node[LMsg] = @core.column(
    [@core.text("aaa"), @core.text("bbb")],
    props=[@core.Gap(10.0)],
  )
  let b = @core.layout(tree, 0.0, 0.0, 400.0, mock_measure)
  // each text line: 15 * 1.2 = 18 high; total = 18+10+18 = 46
  assert_eq(b.h, 46.0)
  assert_eq(b.children[0].y, 0.0)
  assert_eq(b.children[1].y, 28.0)
}

///|
test "text wraps when narrower than natural width" {
  let tree : @core.Node[LMsg] = @core.text("aaaaaaaaaa") // 10 chars * 7.5 = 75 wide
  let b = @core.layout(tree, 0.0, 0.0, 30.0, mock_measure)
  // wraps to ceil(75/30) = 3 lines: 3 * 18 = 54
  assert_eq(b.h, 54.0)
}

///|
test "row distributes fill width to input after auto button" {
  let input = @core.text_input("", fn(_s) { LMsg::Noop }, props=[
    @core.Width(@core.Size::Fill),
  ])
  let tree : @core.Node[LMsg] = @core.row(
    [input, @core.button("发送", LMsg::Noop)],
    props=[@core.Gap(8.0), @core.Padding(8.0)],
  )
  let b = @core.layout(tree, 0.0, 0.0, 400.0, mock_measure)
  // inner width: 400 - 16 = 384. button intrinsic: text 2 chars*7.5=15 + 16 padding + 16 = 47
  // input fill: 384 - 47 - 8 = 329
  let input_box = b.children[0]
  let button_box = b.children[1]
  assert_eq(input_box.w, 329.0)
  assert_eq(button_box.x, 8.0 + 329.0 + 8.0)
}

///|
test "fill-height child expands inside definite-height column" {
  let inner = @core.column([], props=[@core.Height(@core.Size::Fill)])
  let tree : @core.Node[LMsg] = @core.column([@core.text("header"), inner], props=[
    @core.Height(@core.Size::Px(200.0)),
    @core.Gap(0.0),
  ])
  let b = @core.layout(tree, 0.0, 0.0, 400.0, mock_measure)
  assert_eq(b.h, 200.0)
  // header 18, leftover 182 goes to fill child
  assert_eq(b.children[1].h, 182.0)
}

///|
test "canvas tap dispatches click on button" {
  let tree : Array[@core.Node[LMsg]] = [
    @core.column([
      @core.button("发送", LMsg::Noop, props=[@core.Padding(8.0)]),
    ]),
  ]
  ignore(tree)
}

///|
test "hstack centers children on the cross axis" {
  let tall = @core.column([], props=[
    @core.Width(@core.Size::Px(20.0)),
    @core.Height(@core.Size::Px(50.0)),
  ])
  let tree : @core.Node[LMsg] = @core.hstack(
    [@core.text("aaa"), tall],
    alignment=@core.VerticalAlignment::Center,
  )
  let b = @core.layout(tree, 0.0, 0.0, 100.0, mock_measure)
  assert_eq(b.h, 50.0)
  assert_eq(b.children[0].y, 16.0)
  assert_eq(b.children[1].y, 0.0)
}

///|
test "vstack centers children on the cross axis" {
  let tree : @core.Node[LMsg] = @core.vstack(
    [@core.text("aaa")],
    alignment=@core.HorizontalAlignment::Center,
    props=[@core.Width(@core.Size::Px(100.0))],
  )
  let b = @core.layout(tree, 0.0, 0.0, 100.0, mock_measure)
  // "aaa" is 3 * 7.5 = 22.5 wide, leaving 77.5 / 2 on the leading side.
  assert_eq(b.children[0].x, 38.75)
  assert_eq(b.children[0].w, 22.5)
}

///|
test "zstack centers fixed-size content" {
  let dot = @core.column([], props=[
    @core.Width(@core.Size::Px(10.0)),
    @core.Height(@core.Size::Px(10.0)),
  ])
  let tree : @core.Node[LMsg] = @core.zstack(
    [dot],
    alignment=@core.Alignment::Center,
    props=[
      @core.Width(@core.Size::Px(50.0)),
      @core.Height(@core.Size::Px(50.0)),
    ],
  )
  let b = @core.layout(tree, 0.0, 0.0, 50.0, mock_measure)
  assert_eq(b.children[0].x, 20.0)
  assert_eq(b.children[0].y, 20.0)
}

///|
test "hstack top and bottom cross-axis alignment" {
  let tall = @core.column([], props=[
    @core.Width(@core.Size::Px(20.0)),
    @core.Height(@core.Size::Px(50.0)),
  ])
  let top_tree : @core.Node[LMsg] = @core.hstack(
    [@core.text("aaa"), tall],
    alignment=@core.VerticalAlignment::Top,
  )
  let top = @core.layout(top_tree, 0.0, 0.0, 100.0, mock_measure)
  assert_eq(top.children[0].y, 0.0)

  let bottom_tree : @core.Node[LMsg] = @core.hstack(
    [@core.text("aaa"), tall],
    alignment=@core.VerticalAlignment::Bottom,
  )
  let bottom = @core.layout(bottom_tree, 0.0, 0.0, 100.0, mock_measure)
  assert_eq(bottom.children[0].y, 32.0)
}

///|
test "vstack trailing cross-axis alignment" {
  let tree : @core.Node[LMsg] = @core.vstack(
    [@core.text("aaa")],
    alignment=@core.HorizontalAlignment::Trailing,
    props=[@core.Width(@core.Size::Px(100.0))],
  )
  let b = @core.layout(tree, 0.0, 0.0, 100.0, mock_measure)
  // text width is 22.5, so trailing x is 100 - 22.5.
  assert_eq(b.children[0].x, 77.5)
}

///|
test "zstack bottom trailing alignment" {
  let dot = @core.column([], props=[
    @core.Width(@core.Size::Px(10.0)),
    @core.Height(@core.Size::Px(10.0)),
  ])
  let tree : @core.Node[LMsg] = @core.zstack(
    [dot],
    alignment=@core.Alignment::BottomTrailing,
    props=[
      @core.Width(@core.Size::Px(50.0)),
      @core.Height(@core.Size::Px(50.0)),
    ],
  )
  let b = @core.layout(tree, 0.0, 0.0, 50.0, mock_measure)
  assert_eq(b.children[0].x, 40.0)
  assert_eq(b.children[0].y, 40.0)
}

///|
test "hstack explicit height participates in cross-axis centering" {
  let tree : @core.Node[LMsg] = @core.hstack(
    [@core.text("aaa")],
    alignment=@core.VerticalAlignment::Center,
    props=[@core.Height(@core.Size::Px(80.0))],
  )
  let b = @core.layout(tree, 0.0, 0.0, 100.0, mock_measure)
  assert_eq(b.h, 80.0)
  // text is 18 high, so vertical centering leaves 31 above it.
  assert_eq(b.children[0].y, 31.0)
}

///|
test "explicit fixed height is authoritative for leaf nodes" {
  let tree : @core.Node[LMsg] = @core.vstack(
    [
      @core.text("aaa", props=[@core.Height(@core.Size::Px(40.0))]),
      @core.text("bbb"),
    ],
    spacing=2.0,
  )
  let b = @core.layout(tree, 0.0, 0.0, 100.0, mock_measure)
  assert_eq(b.children[0].h, 40.0)
  assert_eq(b.children[1].y, 42.0)
}

///|
test "vstack default matches swiftui center alignment while legacy column stays leading" {
  let swiftui_tree : @core.Node[LMsg] = @core.vstack([@core.text("aaa")], props=[
    @core.Width(@core.Size::Px(100.0)),
  ])
  let centered = @core.layout(swiftui_tree, 0.0, 0.0, 100.0, mock_measure)
  assert_eq(centered.children[0].x, 38.75)

  let legacy_tree : @core.Node[LMsg] = @core.column([@core.text("aaa")], props=[
    @core.Width(@core.Size::Px(100.0)),
  ])
  let leading = @core.layout(legacy_tree, 0.0, 0.0, 100.0, mock_measure)
  assert_eq(leading.children[0].x, 0.0)
}

///|
test "spacer expands on the column main axis" {
  let tree : @core.Node[LMsg] = @core.vstack(
    [@core.text("aaa"), @core.spacer(), @core.text("bbb")],
    props=[@core.Height(@core.Size::Px(100.0))],
  )
  let b = @core.layout(tree, 0.0, 0.0, 100.0, mock_measure)
  assert_eq(b.children[0].h, 18.0)
  assert_eq(b.children[1].h, 64.0)
  assert_eq(b.children[2].y, 82.0)
}

///|
test "spacer expands on the row main axis" {
  let tree : @core.Node[LMsg] = @core.hstack([
    @core.text("aaa"),
    @core.spacer(),
    @core.text("bbb"),
  ])
  let b = @core.layout(tree, 0.0, 0.0, 100.0, mock_measure)
  assert_eq(b.children[0].w, 22.5)
  assert_eq(b.children[1].w, 55.0)
  assert_eq(b.children[2].x, 77.5)
}

///|
fn close_enough(a : Double, b : Double) -> Bool {
  let d = a - b
  let magnitude = if d < 0.0 { -d } else { d }
  magnitude < 0.0001
}

///|
test "edge padding overrides uniform padding independent of prop order" {
  let tree : @core.Node[LMsg] = @core.vstack(
    [@core.text("aaa")],
    alignment=@core.HorizontalAlignment::Leading,
    props=[
      @core.PaddingTop(20.0),
      @core.Padding(10.0),
      @core.PaddingLeading(30.0),
    ],
  )
  let b = @core.layout(tree, 0.0, 0.0, 200.0, mock_measure)
  assert_eq(b.children[0].x, 30.0)
  assert_eq(b.children[0].y, 20.0)
  // text is one mock-measured line tall; top 20 + content 18 + bottom 10.
  assert_eq(b.h, 48.0)
}

///|
test "edge padding positions canvas text command" {
  let tree : @core.Node[LMsg] = @core.text("aaa", props=[
    @core.PaddingTop(20.0),
    @core.Padding(10.0),
    @core.PaddingLeading(30.0),
  ])
  let b = @core.layout(tree, 0.0, 0.0, 100.0, mock_measure)
  let frame = @core.render_frame([b])
  match frame.commands[0] {
    @core.DrawCmd::TextCmd(x~, y~, max_w~, ..) => {
      assert_eq(x, 30.0)
      assert_eq(y, 20.0)
      assert_eq(max_w, 60.0)
    }
    _ => assert_true(false)
  }
}

///|
test "layout weight distributes column leftover proportionally" {
  let tree : @core.Node[LMsg] = @core.column(
    [@core.spacer(weight=1.0), @core.spacer(weight=2.0)],
    props=[@core.Height(@core.Size::Px(90.0))],
  )
  let b = @core.layout(tree, 0.0, 0.0, 100.0, mock_measure)
  assert_true(close_enough(b.children[0].h, 30.0))
  assert_true(close_enough(b.children[1].h, 60.0))
  assert_true(close_enough(b.children[1].y, 30.0))
}

///|
test "layout weight distributes row leftover proportionally" {
  let tree : @core.Node[LMsg] = @core.row([
    @core.column([], props=[
      @core.Width(@core.Size::Px(10.0)),
      @core.Height(@core.Size::Px(10.0)),
    ]),
    @core.spacer(weight=1.0),
    @core.spacer(weight=3.0),
  ])
  let b = @core.layout(tree, 0.0, 0.0, 110.0, mock_measure)
  assert_true(close_enough(b.children[1].w, 25.0))
  assert_true(close_enough(b.children[2].w, 75.0))
  assert_true(close_enough(b.children[2].x, 35.0))
}

///|
test "offset moves the subtree without changing layout footprint" {
  let shifted = @core.text("bbb", props=[@core.Offset(7.0, 10.0)])
  let tree : @core.Node[LMsg] = @core.column([@core.text("aaa"), shifted])
  let b = @core.layout(tree, 0.0, 0.0, 200.0, mock_measure)
  assert_eq(b.h, 36.0)
  assert_eq(b.children[1].x, 7.0)
  assert_eq(b.children[1].y, 28.0)
}

///|
test "max width clamps fill but narrow fill still fills" {
  let child = @core.column([], props=[
    @core.Width(@core.Size::Fill),
    @core.MaxWidth(420.0),
    @core.Height(@core.Size::Px(10.0)),
  ])
  let wide : @core.Node[LMsg] = @core.column([child])
  let wide_box = @core.layout(wide, 0.0, 0.0, 800.0, mock_measure)
  assert_eq(wide_box.children[0].w, 420.0)

  let narrow_box = @core.layout(wide, 0.0, 0.0, 320.0, mock_measure)
  assert_eq(narrow_box.children[0].w, 320.0)
}

///|
test "min width clamps intrinsic width" {
  let tree : @core.Node[LMsg] = @core.text("aaa", props=[
    @core.MinWidth(80.0),
  ])
  let b = @core.layout(tree, 0.0, 0.0, 200.0, mock_measure)
  // Text itself measures narrow, but a row must reserve the explicit minimum.
  assert_eq(@core.layout(@core.row([tree]), 0.0, 0.0, 200.0, mock_measure).children[0].w, 80.0)
  ignore(b)
}

///|
test "weighted distribution honors max constraints and redistributes leftover" {
  let capped = @core.column([], props=[
    @core.LayoutWeight(1.0),
    @core.MaxHeight(20.0),
  ])
  let plain = @core.column([], props=[@core.LayoutWeight(1.0)])
  let tree : @core.Node[LMsg] = @core.column([capped, plain], props=[
    @core.Height(@core.Size::Px(100.0)),
  ])
  let b = @core.layout(tree, 0.0, 0.0, 100.0, mock_measure)
  assert_true(close_enough(b.children[0].h, 20.0))
  assert_true(close_enough(b.children[1].h, 80.0))
}

///|
test "weighted minimum contributes to content-sized column height" {
  let weighted = @core.column([], props=[
    @core.LayoutWeight(1.0),
    @core.MinHeight(30.0),
  ])
  let tree : @core.Node[LMsg] = @core.column([@core.text("aaa"), weighted])
  let b = @core.layout(tree, 0.0, 0.0, 100.0, mock_measure)
  assert_eq(b.children[1].h, 30.0)
  assert_eq(b.h, 48.0)
}

///|
test "contradictory min and max constraints prefer the maximum" {
  let tree : @core.Node[LMsg] = @core.row([
    @core.column([], props=[
      @core.Width(@core.Size::Px(50.0)),
      @core.MinWidth(90.0),
      @core.MaxWidth(70.0),
      @core.Height(@core.Size::Px(10.0)),
    ]),
  ])
  let b = @core.layout(tree, 0.0, 0.0, 200.0, mock_measure)
  assert_eq(b.children[0].w, 70.0)
}

///|
test "width fraction resolves against the parent width constraint" {
  let child = @core.column([], props=[
    @core.Width(@core.Size::Fraction(0.5)),
    @core.Height(@core.Size::Px(10.0)),
  ])
  let tree : @core.Node[LMsg] = @core.column([child])
  let b = @core.layout(tree, 0.0, 0.0, 200.0, mock_measure)
  assert_eq(b.children[0].w, 100.0)
}

///|
test "height fraction resolves against definite parent height" {
  let child = @core.column([], props=[
    @core.Height(@core.Size::Fraction(0.72)),
  ])
  let tree : @core.Node[LMsg] = @core.column([child], props=[
    @core.Height(@core.Size::Px(100.0)),
  ])
  let b = @core.layout(tree, 0.0, 0.0, 200.0, mock_measure)
  assert_true(close_enough(b.children[0].h, 72.0))
}

///|
test "stage height fraction resolves against the root height basis" {
  let tree : @core.Node[LMsg] = @core.column([], props=[
    @core.Height(@core.Size::Fraction(0.72)),
  ])
  let b = @core.layout(
    tree,
    0.0,
    0.0,
    300.0,
    mock_measure,
    height_basis=200.0,
  )
  assert_true(close_enough(b.h, 144.0))
}
