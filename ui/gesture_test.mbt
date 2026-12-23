///|
test "gesture host protocol" {
  let e : @ui.UiGestureEvent = {
    id: "card",
    kind: Drag,
    phase: Changed,
    dx: 3,
    dy: 5,
    scale: 1,
    rotation: 0,
  }
  inspect(
    Json(e).stringify(),
    content=(
      #|{"id":"card","kind":"Drag","phase":"Changed","dx":3,"dy":5,"scale":1,"rotation":0}
    ),
  )
  assert_eq(@ui.decode_gesture({ "gesture": Json(e) }), Ok(e))
  assert_true(
    @ui.decode_gesture({ "gesture": Json({ ..e, scale: 0, }) }) is Err(_),
  )
  assert_true(
    @ui.decode_gesture({ "gesture": Json({ ..e, kind: Tap, }) }) is Err(_),
  )
}

///|
test "gesture surfaces validate and round trip" {
  let label = @ui.text("name", Literal("River"))
  let card = label.gestures(
    "card",
    [Tap, DoubleTap, LongPress, Drag, Swipe, Pinch, Rotate],
    axis=Horizontal,
    live=true,
    preview=true,
  )
  let session = @ui.UiSession::new()
  fn present(node : @ui.UiNode) {
    let layout = @ui.ui_page("page", Literal("Page"), [
      @ui.compose("story", node),
    ])
    session.present_json(layout.to_json_value())
  }
  assert_eq(present(card), Ok(()))
  assert_true(present(label.gestures("bad id", [Tap])) is Err(_))
  assert_true(present(label.gestures("card", [Tap, Tap])) is Err(_))
  assert_true(present(@ui.column([card]).gestures("outer", [Drag])) is Err(_))
}

///|
test "shared gesture fixture" (t : @test.Test) {
  let node = @ui.text("name", Literal("River")).gestures(
    "card",
    [Tap, DoubleTap, LongPress, Drag, Swipe, Pinch, Rotate],
    axis=Horizontal,
    live=true,
    preview=true,
  )
  t.writeln(
    @ui.ui_page("page", Literal("Page"), [@ui.compose("story", node)])
    .to_json_value()
    .stringify(),
  )
  t.snapshot(filename="gestures.json")
}

///|
test "app routes gestures separately from regular events and fields" {
  let runtime : @core.Core[String, String] = @ui.app(
    init=() => @core.pure(""),
    update=(value, _) => @core.pure(value),
    view=(_, _) => {
      @ui.ui_page("page", Literal("Page"), [
        @ui.compose(
          "story",
          @ui.text("label", Literal("River")).gestures("card", [Swipe]),
        ),
      ])
    },
    on_input=(_, _) => Err("unexpected field"),
    on_gesture=e => {
      match (e.id, e.kind, e.phase) {
        ("card", Swipe, Ended) => Ok(if e.dx < 0 { "next" } else { "previous" })
        _ => Err("unexpected gesture")
      }
    },
  )
  ignore(runtime.snapshot())
  let raw =
    #|{"gesture":{"id":"card","kind":"Swipe","phase":"Ended","dx":-60,"dy":0,"scale":1,"rotation":0}}
  assert_true(runtime.dispatch_json(raw) is Ok(_))
  assert_eq(runtime.model(), "next")
  assert_true(
    runtime.dispatch_json(raw.replace(old="card", new="other")) is Err(_),
  )
  assert_true(runtime.dispatch_json("{\"event\":\"reset\"}") is Ok(_))
  assert_eq(runtime.model(), "reset")
}

///|
test "declarative gesture bindings and spring snap validate and round trip" {
  let label = @ui.text("name", Literal("Card"))
  let bindings = [
    @ui.ui_gesture_binding(
      OffsetX,
      source=Drag,
      factor=1.0,
      min=-120.0,
      max=120.0,
      rubber_band=0.25,
    ),
    @ui.ui_gesture_binding(
      Opacity,
      source=Drag,
      factor=-0.004,
      min=0.2,
      max=1.0,
    ),
    @ui.ui_gesture_binding(
      Scale,
      source=Pinch,
      factor=1.0,
      min=0.5,
      max=2.0,
      rubber_band=0.2,
    ),
    @ui.ui_gesture_binding(
      Rotation,
      source=Rotate,
      factor=1.0,
      min=-0.5,
      max=0.5,
    ),
  ]
  let snap = @ui.ui_spring_snap(
    threshold=80.0,
    velocity_threshold=500.0,
    stiffness=360.0,
    damping=30.0,
    commit_target=160.0,
  )
  let session = @ui.UiSession::new()
  fn present(node : @ui.UiNode) {
    let layout = @ui.ui_page("page", Literal("Page"), [
      @ui.compose("story", node),
    ])
    session.present_json(layout.to_json_value())
  }
  assert_eq(
    present(
      label.gestures(
        "card",
        [Drag, Swipe, Pinch, Rotate],
        axis=Horizontal,
        bindings~,
        snap~,
      ),
    ),
    Ok(()),
  )
  // Duplicate property rejected
  assert_true(
    present(
      label.gestures(
        "card",
        [Drag],
        bindings=[
          @ui.ui_gesture_binding(OffsetX),
          @ui.ui_gesture_binding(OffsetX),
        ],
      ),
    )
      is Err(_),
  )
  // Binding source must be included in kinds
  assert_true(
    present(
      label.gestures(
        "card",
        [Drag],
        bindings=[@ui.ui_gesture_binding(Scale, source=Pinch, min=0.5, max=2.0)],
      ),
    )
      is Err(_),
  )
  // Discrete gesture source rejected
  assert_true(
    present(
      label.gestures(
        "card",
        [Tap],
        bindings=[@ui.ui_gesture_binding(OffsetX, source=Tap)],
      ),
    )
      is Err(_),
  )
  // Scale min <= 0 rejected
  assert_true(
    present(
      label.gestures(
        "card",
        [Pinch],
        bindings=[@ui.ui_gesture_binding(Scale, source=Pinch, min=0.0, max=2.0)],
      ),
    )
      is Err(_),
  )
  // Opacity outside 0..1 rejected
  assert_true(
    present(
      label.gestures(
        "card",
        [Drag],
        bindings=[@ui.ui_gesture_binding(Opacity, min=-0.1, max=1.0)],
      ),
    )
      is Err(_),
  )
  // Invalid snap rejected
  assert_true(
    present(
      label.gestures("card", [Drag], snap=@ui.ui_spring_snap(threshold=0.0)),
    )
      is Err(_),
  )
  assert_true(
    present(
      label.gestures("card", [Drag], snap=@ui.ui_spring_snap(damping=0.0)),
    )
      is Err(_),
  )
}
