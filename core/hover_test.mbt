///|
/// Hover is a typed enter/leave gesture over the same clipped hit-test
/// geometry as click. These tests keep pointer coordinates inside the
/// canvas pipeline; app messages see only boolean hover state.

///|
priv enum HoverMsg {
  Hover(String, Bool)
}

///|
priv struct HoverModel {
  events : Array[String]
}

///|
fn hover_update(msg : HoverMsg, model : HoverModel) -> HoverModel {
  match msg {
    Hover(name, inside) => {
      model.events.push(
        name + (if inside { ":enter" } else { ":leave" }),
      )
      model
    }
  }
}

///|
fn hover_view() -> Array[@core.Node[HoverMsg]] {
  let child = @core.text(
    "child",
    props=[@core.Width(@core.Size::Px(100.0)), @core.Height(@core.Size::Px(20.0))],
  ).on_hover(fn(inside) { HoverMsg::Hover("child", inside) })
  [
    @core.column(
      [child],
      props=[@core.Width(@core.Size::Px(200.0)), @core.Height(@core.Size::Px(40.0))],
    ).on_hover(fn(inside) { HoverMsg::Hover("parent", inside) }),
  ]
}

///|
fn hover_measure(
  text : String,
  size : Double,
  _bold : Bool,
  _max_w : Double,
) -> (Double, Double) {
  (text.length().to_double() * size * 0.5, size * 1.4)
}

///|
fn make_hover_app() -> @core.CanvasApp[HoverModel, HoverMsg] {
  @core.CanvasApp::new({ events: [], }, hover_update, fn(_model) {
    hover_view()
  })
}

///|
test "pointer move emits parent/child enter and leave transitions once" {
  let app = make_hover_app()
  ignore(app.render(300.0, hover_measure, height=100.0))
  assert_true(app.pointer_move(5.0, 5.0))
  assert_eq(app.get_model().events, ["parent:enter", "child:enter"])
  assert_false(app.pointer_move(6.0, 5.0))
  assert_eq(app.get_model().events.length(), 2)
  assert_true(app.pointer_move(150.0, 5.0))
  assert_eq(app.get_model().events[2], "child:leave")
  assert_true(app.pointer_move(250.0, 80.0))
  assert_eq(app.get_model().events[3], "parent:leave")
  assert_false(app.pointer_move(250.0, 81.0))
  assert_eq(app.get_model().events.length(), 4)
}

///|
test "keyed replacement at same geometry emits leave and enter" {
  let replacement : Ref[Bool] = { val: false, }
  let app = @core.CanvasApp::new({ events: [], }, hover_update, fn(_model) {
    let name = if replacement.val { "replacement" } else { "original" }
    let child = @core.text(
      "child",
      props=[@core.Width(@core.Size::Px(100.0)), @core.Height(@core.Size::Px(20.0))],
    ).on_hover(fn(inside) { HoverMsg::Hover(name, inside) }).keyed(name)
    [
      @core.column(
        [child],
        props=[@core.Width(@core.Size::Px(200.0)), @core.Height(@core.Size::Px(40.0))],
      ),
    ]
  })
  ignore(app.render(300.0, hover_measure, height=100.0))
  assert_true(app.pointer_move(5.0, 5.0))
  assert_eq(app.get_model().events, ["original:enter"])
  replacement.val = true
  ignore(app.render(300.0, hover_measure, height=100.0))
  assert_true(app.pointer_move(6.0, 5.0))
  assert_eq(
    app.get_model().events,
    ["original:enter", "original:leave", "replacement:enter"],
  )
}
