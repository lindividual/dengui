///|
test "first keypress starts the game" {
  let m = @snake.SnakeModel::new()
  assert_eq(m.phase is @snake.Phase::Ready, true)
  let m2 = @snake.snake_update(@snake.SnakeMsg::Turn(@snake.Dir::Up), m)
  assert_eq(m2.phase is @snake.Phase::Running, true)
  assert_eq(m2.dir is @snake.Dir::Up, true)
}

///|
test "snake moves one cell per tick" {
  let m = @snake.SnakeModel::new()
  let head0 = m.body[0]
  let m1 = @snake.snake_update(@snake.SnakeMsg::Turn(@snake.Dir::Right), m)
  let m2 = @snake.snake_update(@snake.SnakeMsg::Tick, m1)
  assert_eq(m2.body[0].x, head0.x + 1)
  assert_eq(m2.body[0].y, head0.y)
  assert_eq(m2.body.length(), 3)
}

///|
test "reversals are rejected" {
  let m = @snake.SnakeModel::new() // heading Right
  let m1 = @snake.snake_update(@snake.SnakeMsg::Turn(@snake.Dir::Left), m)
  // Left is opposite of Right: ignored, but still starts the game
  assert_eq(m1.dir is @snake.Dir::Right, true)
  let m2 = @snake.snake_update(@snake.SnakeMsg::Tick, m1)
  assert_eq(m2.body[0].x, m.body[0].x + 1)
}

///|
test "walls kill" {
  let m = @snake.SnakeModel::new()
  let mut cur = @snake.snake_update(@snake.SnakeMsg::Turn(@snake.Dir::Right), m)
  // walk right until the wall; grid is small enough that this terminates
  for _ in 0..<40 {
    cur = @snake.snake_update(@snake.SnakeMsg::Tick, cur)
  }
  assert_eq(cur.phase is @snake.Phase::Over, true)
}

///|
test "eating grows and scores" {
  // place food directly ahead of the head by constructing a model
  let base = @snake.SnakeModel::new()
  let head = base.body[0]
  let m = {
    ..base,
    food: { x: head.x + 2, y: head.y, },
    phase: @snake.Phase::Running,
  }
  let m1 = @snake.snake_update(@snake.SnakeMsg::Tick, m)
  let m2 = @snake.snake_update(@snake.SnakeMsg::Tick, m1)
  assert_eq(m2.score, 1)
  assert_eq(m2.body.length(), 4)
  // food respawned somewhere off the body
  let mut on_body = false
  for seg in m2.body {
    if seg == m2.food {
      on_body = true
    }
  }
  assert_eq(on_body, false)
}

///|
test "restart preserves best score" {
  let base = @snake.SnakeModel::new()
  let m = { ..base, phase: @snake.Phase::Over, score: 5, best: 5, }
  let m2 = @snake.snake_update(@snake.SnakeMsg::Restart, m)
  assert_eq(m2.phase is @snake.Phase::Running, true)
  assert_eq(m2.score, 0)
  assert_eq(m2.best, 5)
  assert_eq(m2.body.length(), 3)
}
