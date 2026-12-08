///|
/// The snake demo's web entry: composition root and key policy.
/// The framework owns mechanism; this file decides what keys mean
/// and how fast the game ticks.

///|
let app : @webcanvas.WebApp[@snake.SnakeModel, @snake.SnakeMsg] = @webcanvas.WebApp::new(
  @snake.SnakeModel::new(),
  @snake.snake_update,
  @snake.snake_view,
)

///|
#export_name("deng_frame")
pub fn deng_frame(width : Double, height : Double) -> String {
  app.frame(width, height)
}

///|
#export_name("deng_dirty")
pub fn deng_dirty() -> Int32 {
  app.is_dirty()
}

///|
#export_name("deng_tap")
pub fn deng_tap(x : Double, y : Double) -> Unit {
  app.tap(x, y)
}

///|
#export_name("deng_wheel")
pub fn deng_wheel(x : Double, y : Double, delta_y : Double) -> Unit {
  app.wheel(x, y, 0.0, delta_y)
}

///|
#export_name("deng_wheel_xy")
pub fn deng_wheel_xy(
  x : Double,
  y : Double,
  delta_x : Double,
  delta_y : Double,
) -> Unit {
  app.wheel(x, y, delta_x, delta_y)
}

///|
#export_name("deng_pointer_move")
pub fn deng_pointer_move(x : Double, y : Double) -> Int32 {
  app.pointer_move(x, y)
}

///|
/// Snake takes no text input — the shell only wires what the entry
/// exports, so deng_input/deng_submit simply do not exist here.

///|
#export_name("deng_key")
pub fn deng_key(name : String) -> Unit {
  match name {
    "up" | "w" => app.dispatch(@snake.SnakeMsg::Turn(@snake.Dir::Up))
    "down" | "s" => app.dispatch(@snake.SnakeMsg::Turn(@snake.Dir::Down))
    "left" | "a" => app.dispatch(@snake.SnakeMsg::Turn(@snake.Dir::Left))
    "right" | "d" => app.dispatch(@snake.SnakeMsg::Turn(@snake.Dir::Right))
    "enter" | "space" => app.dispatch(@snake.SnakeMsg::Restart)
    _ => ()
  }
}

///|
#export_name("deng_tick")
pub fn deng_tick() -> Unit {
  app.dispatch(@snake.SnakeMsg::Tick)
}

///|
#export_name("deng_tick_interval_ms")
pub fn deng_tick_interval_ms() -> Int32 {
  120
}
