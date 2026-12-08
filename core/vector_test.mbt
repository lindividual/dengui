///|
fn vector_measure(_text : String, _size : Double, _bold : Bool, _max_w : Double) -> (Double, Double) {
  (0.0, 0.0)
}

///|
test "rectangular vector viewport reaches layout and canvas render command" {
  let node : @core.Node[Unit] = @core.shape(
    "M0 0h65v29h-65z",
    viewport_width=65.0,
    viewport_height=29.0,
    props=[
      @core.Width(@core.Size::Px(130.0)),
      @core.Height(@core.Size::Px(58.0)),
    ],
  )
  let box = @core.layout(node, 0.0, 0.0, 130.0, vector_measure)
  assert_eq(box.w, 130.0)
  assert_eq(box.h, 58.0)
  let frame = @core.render_frame([box])
  guard frame.commands[0] is @core.DrawCmd::ShapeRectCmd(
    x=0.0,
    y=0.0,
    w=130.0,
    h=58.0,
    viewport_width=65.0,
    viewport_height=29.0,
    ..
  ) else {
    fail("rectangular shape must emit a rectangular vector command")
  }
}

///|
test "square vector viewport remains the compatibility command" {
  let node : @core.Node[Unit] = @core.shape(
    "M12 3v18 M3 12h18",
    viewport=32.0,
    props=[
      @core.Width(@core.Size::Px(64.0)),
      @core.Height(@core.Size::Px(32.0)),
    ],
  )
  let box = @core.layout(node, 0.0, 0.0, 64.0, vector_measure)
  assert_eq(box.h, 32.0)
  let frame = @core.render_frame([box])
  guard frame.commands[0] is @core.DrawCmd::ShapeCmd(viewport=32.0, w=64.0, h=32.0, ..) else {
    fail("square shape must keep the legacy square command")
  }
}

///|
test "rectangular vector viewport is order-independent and specific" {
  let node : @core.Node[Unit] = @core.shape(
    "M0 0h65v29h-65z",
    viewport_width=65.0,
    viewport_height=29.0,
  ).with_prop(@core.Prop::ShapeViewport(99.0))
  let box = @core.layout(node, 0.0, 0.0, 130.0, vector_measure)
  let frame = @core.render_frame([box])
  guard frame.commands[0] is @core.DrawCmd::ShapeRectCmd(
    viewport_width=65.0,
    viewport_height=29.0,
    ..
  ) else {
    fail("specific rectangular viewport must win independent of prop order")
  }
}

///|
test "incomplete rectangular vector viewport falls back to square compatibility" {
  let node : @core.Node[Unit] = @core.shape(
    "M12 3v18 M3 12h18",
    viewport=17.0,
    viewport_width=65.0,
    viewport_height=0.0,
  )
  let box = @core.layout(node, 0.0, 0.0, 34.0, vector_measure)
  let frame = @core.render_frame([box])
  guard frame.commands[0] is @core.DrawCmd::ShapeCmd(viewport=17.0, ..) else {
    fail("invalid rectangular viewport dimensions must use the square fallback")
  }
}

///|
test "raster scaling preserves rectangular vector viewport semantics" {
  let node : @core.Node[Unit] = @core.raster(
    [
      @core.DrawCmd::ShapeRectCmd(
        x=10.0,
        y=5.0,
        w=20.0,
        h=10.0,
        path="M0 0h65v29h-65z",
        viewport_width=65.0,
        viewport_height=29.0,
        color=@core.rgb(0, 0, 255),
      ),
    ],
    viewport_width=100.0,
    viewport_height=50.0,
    props=[
      @core.Width(@core.Size::Px(200.0)),
      @core.Height(@core.Size::Px(200.0)),
    ],
  )
  let box = @core.layout(node, 0.0, 0.0, 200.0, vector_measure)
  let frame = @core.render_frame([box])
  guard frame.commands[1] is @core.DrawCmd::ShapeRectCmd(
    x=20.0,
    y=60.0,
    w=40.0,
    h=20.0,
    viewport_width=65.0,
    viewport_height=29.0,
    ..
  ) else {
    fail("raster scaling must preserve the rectangular vector viewport ratio")
  }
}
