///|
priv enum RasterMsg {
  Nop
}

///|
fn red_rect(x : Double, y : Double) -> @core.DrawCmd {
  @core.DrawCmd::Rect(
    x~,
    y~,
    w=10.0,
    h=20.0,
    color=@core.rgb(255, 0, 0),
    radius=2.0,
  )
}

///|
test "raster payload participates in reconciliation updates" {
  let reconciler : @core.Reconciler[RasterMsg] = @core.Reconciler::new()
  let initial_ops : Array[@core.Op] = []
  reconciler.render(
    [
      @core.raster(
        [red_rect(0.0, 0.0)],
        viewport_width=100.0,
        viewport_height=100.0,
        on=[(@core.Event::Click, @core.Handler::Simple(RasterMsg::Nop))],
      ),
    ],
    0,
    initial_ops,
  )
  guard initial_ops[0] is @core.Create(raster=Some(initial_spec), ..) else {
    fail("initial create must carry a raster spec")
  }
  assert_eq(initial_spec.viewport_width, 100.0)

  let unchanged : Array[@core.Op] = []
  reconciler.render(
    [
      @core.raster(
        [red_rect(0.0, 0.0)],
        viewport_width=100.0,
        viewport_height=100.0,
        on=[(@core.Event::Click, @core.Handler::Simple(RasterMsg::Nop))],
      ),
    ],
    0,
    unchanged,
  )
  assert_eq(unchanged.length(), 0)

  let changed : Array[@core.Op] = []
  reconciler.render(
    [
      @core.raster(
        [red_rect(5.0, 0.0)],
        viewport_width=100.0,
        viewport_height=100.0,
        on=[(@core.Event::Click, @core.Handler::Simple(RasterMsg::Nop))],
      ),
    ],
    0,
    changed,
  )
  assert_eq(changed.length(), 1)
  guard changed[0] is @core.Update(raster=Some(updated_spec), ..) else {
    fail("changed raster payload must emit an update")
  }
  guard updated_spec.commands[0] is @core.DrawCmd::Rect(x=5.0, ..) else {
    fail("updated raster payload must carry the new command")
  }
}

///|
test "legacy canvas renderer aspect-fits raster leaf commands" {
  let node : @core.Node[RasterMsg] = @core.raster(
    [red_rect(0.0, 0.0)],
    viewport_width=100.0,
    viewport_height=50.0,
    props=[
      @core.Width(@core.Size::Px(200.0)),
      @core.Height(@core.Size::Px(200.0)),
    ],
  )
  let box = @core.layout(node, 0.0, 0.0, 200.0, fn(_, _, _, _) { (0.0, 0.0) })
  let frame = @core.render_frame([box])
  guard frame.commands[0] is @core.DrawCmd::ClipPush(x=0.0, y=0.0, w=200.0, h=200.0) else {
    fail("raster output must be clipped to the leaf rect")
  }
  guard frame.commands[1] is @core.DrawCmd::Rect(
    x=0.0,
    y=50.0,
    w=20.0,
    h=40.0,
    radius=4.0,
    ..
  ) else {
    fail("raster command must be aspect-fit and centered in the leaf")
  }
  guard frame.commands[2] is @core.DrawCmd::ClipPop else {
    fail("raster clip must be closed")
  }
}

///|
test "raster leaf intrinsic height follows valid viewport aspect ratio" {
  let node : @core.Node[RasterMsg] = @core.raster(
    [],
    viewport_width=100.0,
    viewport_height=50.0,
  )
  let box = @core.layout(node, 0.0, 0.0, 200.0, fn(_, _, _, _) { (0.0, 0.0) })
  assert_eq(box.h, 100.0)

  let invalid : @core.Node[RasterMsg] = @core.raster(
    [],
    viewport_width=100.0,
    viewport_height=0.0,
  )
  let invalid_box = @core.layout(invalid, 0.0, 0.0, 200.0, fn(_, _, _, _) { (0.0, 0.0) })
  assert_eq(invalid_box.h, 80.0)
}
