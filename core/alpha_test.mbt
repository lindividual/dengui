///|
/// Regression: when colors became ARGB, several framework literals kept
/// their 0xRRGGBB shape — alpha zero, invisible. The invariant is simple:
/// nothing the framework emits may be fully transparent.

///|
fn alpha_test_measure(
  text : String,
  size : Double,
  _b : Bool,
  _w : Double,
) -> (Double, Double) {
  (text.length().to_double() * size * 0.5, size * 1.4)
}

///|
priv enum AlphaMsg {
  Go
}

///|
test "no emitted command carries a zero-alpha color" {
  let view = fn(_m : Int32) -> Array[@core.Node[AlphaMsg]] {
    [
      @core.column([
        @core.text("plain text, default color"),
        @core.button("发送", AlphaMsg::Go),
      ]),
    ]
  }
  let app = @core.CanvasApp::new(0, fn(_m, x) { x }, view)
  let frame = app.render(400.0, alpha_test_measure, height=600.0)
  let mut checked = 0
  for cmd in frame.commands {
    match cmd {
      @core.DrawCmd::Rect(color~, ..) | @core.DrawCmd::TextCmd(color~, ..) => {
        checked = checked + 1
        let alpha = (color >> 24) & 0xffU
        assert_false(alpha == 0U)
      }
      _ => ()
    }
  }
  assert_true(checked >= 3) // button chrome + button label + text
}

///|
test "transparent and tinted buttons keep visible label colors" {
  let red = @core.rgb(255, 59, 48)
  let view = fn(_m : Int32) -> Array[@core.Node[AlphaMsg]] {
    [
      @core.column([
        @core.button("back", AlphaMsg::Go, props=[
          @core.Background(@core.argb(0, 0, 0, 0)),
          @core.Height(@core.Size::Px(44.0)),
        ]),
        @core.button("logout", AlphaMsg::Go, props=[
          @core.Background(@core.argb(0, 0, 0, 0)),
          @core.Color(red),
          @core.Height(@core.Size::Px(44.0)),
        ]),
      ]),
    ]
  }
  let app = @core.CanvasApp::new(0, fn(_m, x) { x }, view)
  let frame = app.render(400.0, alpha_test_measure, height=600.0)
  let mut saw_back = false
  let mut saw_logout = false
  for cmd in frame.commands {
    if cmd is @core.DrawCmd::TextCmd(text~, color~, ..) {
      if text == "back" {
        saw_back = true
        assert_eq(color, @core.rgb(28, 28, 30))
      }
      if text == "logout" {
        saw_logout = true
        assert_eq(color, red)
      }
    }
  }
  assert_true(saw_back)
  assert_true(saw_logout)
}

///|
test "button label is centered in its frame" {
  let view = fn(_m : Int32) -> Array[@core.Node[AlphaMsg]] {
    [
      @core.button("send", AlphaMsg::Go, props=[
        @core.Width(@core.Size::Fill),
        @core.Height(@core.Size::Px(44.0)),
        @core.FontSize(10.0),
      ]),
    ]
  }
  let app = @core.CanvasApp::new(0, fn(_m, x) { x }, view)
  let frame = app.render(200.0, alpha_test_measure, height=600.0)
  let mut saw = false
  for cmd in frame.commands {
    if cmd is @core.DrawCmd::TextCmd(text~, x~, y~, ..) {
      if text == "send" {
        saw = true
        assert_eq(x, 90.0)
        assert_eq(y, 15.0)
      }
    }
  }
  assert_true(saw)
}
