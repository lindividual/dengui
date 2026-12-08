///|
/// Snake: the framework's game-shaped stress test. A ticking model,
/// keyboard-only control, a large flat grid rebuilt every frame, and
/// an overlay panel — no text input anywhere. Everything the chat
/// demo cannot prove, this one does.
///
/// The model is pure: no timers, no randomness from the platform.
/// Food placement uses xorshift32 seeded inside the model itself,
/// so games are reproducible in tests end to end.

///|
pub(all) enum Dir {
  Up
  Down
  Left
  Right
}

///|
#derive(Eq)
pub(all) struct Pos {
  x : Int32
  y : Int32
}

///|
pub(all) enum Phase {
  Ready
  Running
  Over
}

///|
pub(all) struct SnakeModel {
  cols : Int32
  rows : Int32
  body : Array[Pos] // head first
  dir : Dir
  pending_dir : Dir?
  food : Pos
  score : Int32
  best : Int32
  phase : Phase
  rng : UInt32
  steps : Int32
}

///|
pub(all) enum SnakeMsg {
  Tick
  Turn(Dir)
  Restart
}

///|
fn pos_eq(a : Pos, b : Pos) -> Bool {
  a.x == b.x && a.y == b.y
}

///|
fn Dir::opposite(self : Dir, other : Dir) -> Bool {
  match (self, other) {
    (Up, Down) | (Down, Up) | (Left, Right) | (Right, Left) => true
    _ => false
  }
}

///|
fn next_rng(s : UInt32) -> UInt32 {
  let mut x = s
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  x
}

///|
/// Rejection-sample a free cell. Pure: takes the rng state, returns
/// the food position and the advanced state. The grid is never close
/// to full in practice, so sampling terminates fast.
fn spawn_food(
  cols : Int32,
  rows : Int32,
  body : Array[Pos],
  rng : UInt32,
) -> (Pos, UInt32) {
  let mut state = rng
  for ;; {
    state = next_rng(state)
    let x = (state % cols.reinterpret_as_uint()).reinterpret_as_int()
    state = next_rng(state)
    let y = (state % rows.reinterpret_as_uint()).reinterpret_as_int()
    let p = { x, y, }
    let mut on_body = false
    for seg in body {
      if pos_eq(seg, p) {
        on_body = true
      }
    }
    if !on_body {
      return (p, state)
    }
  }
  ({ x: 0, y: 0, }, state)
}

///|
pub fn SnakeModel::new(cols~ : Int32 = 17, rows~ : Int32 = 17) -> SnakeModel {
  let cx = cols / 2
  let cy = rows / 2
  let body = [{ x: cx, y: cy, }, { x: cx - 1, y: cy, }, { x: cx - 2, y: cy, }]
  let (food, rng) = spawn_food(cols, rows, body, 0x9e3779b9U)
  {
    cols,
    rows,
    body,
    dir: Right,
    pending_dir: None,
    food,
    score: 0,
    best: 0,
    phase: Ready,
    rng,
    steps: 0,
  }
}

///|
fn step(model : SnakeModel) -> SnakeModel {
  let dir = match model.pending_dir {
    Some(d) => d
    None => model.dir
  }
  let head = model.body[0]
  let (dx, dy) = match dir {
    Up => (0, -1)
    Down => (0, 1)
    Left => (-1, 0)
    Right => (1, 0)
  }
  let nx = head.x + dx
  let ny = head.y + dy
  if nx < 0 || ny < 0 || nx >= model.cols || ny >= model.rows {
    return { ..model, phase: Over, dir, pending_dir: None, }
  }
  let next_head = { x: nx, y: ny, }
  let eating = pos_eq(next_head, model.food)
  // the tail cell vacates this step unless eating — collision with it
  // is escape, not death
  let tail_len = if eating {
    model.body.length()
  } else {
    model.body.length() - 1
  }
  for i in 0..<tail_len {
    if pos_eq(model.body[i], next_head) {
      return { ..model, phase: Over, dir, pending_dir: None, }
    }
  }
  let body : Array[Pos] = [next_head]
  for i in 0..<tail_len {
    body.push(model.body[i])
  }
  let score = if eating { model.score + 1 } else { model.score }
  let best = if score > model.best { score } else { model.best }
  if eating {
    let (food, rng) = spawn_food(model.cols, model.rows, body, model.rng)
    {
      ..model,
      body,
      dir,
      pending_dir: None,
      score,
      best,
      food,
      rng,
      steps: model.steps + 1,
    }
  } else {
    {
      ..model,
      body,
      dir,
      pending_dir: None,
      score,
      best,
      steps: model.steps + 1,
    }
  }
}

///|
pub fn snake_update(msg : SnakeMsg, model : SnakeModel) -> SnakeModel {
  match msg {
    Tick =>
      match model.phase {
        Running => step(model)
        _ => model
      }
    Turn(d) =>
      match model.phase {
        // the first keypress starts the game — that is what the
        // ready screen promises, so a key must never be wasted
        Ready =>
          if !d.opposite(model.dir) {
            { ..model, phase: Running, dir: d, }
          } else {
            { ..model, phase: Running, }
          }
        Running =>
          // rejecting reversals is what keeps the snake alive for the
          // player; one queued turn per tick keeps control crisp
          if !d.opposite(model.dir) {
            { ..model, pending_dir: Some(d), }
          } else {
            model
          }
        Over => model
      }
    Restart =>
      match model.phase {
        Over => {
          let fresh = SnakeModel::new(cols=model.cols, rows=model.rows)
          { ..fresh, best: model.best, phase: Running, }
        }
        _ => model
      }
  }
}

// ---------------------------------------------------------------------------
// view

///|
fn spacerw() -> @core.Node[SnakeMsg] {
  @core.Node::new(@core.Kind::Spacer, props=[@core.Width(@core.Size::Fill)])
}

///|
fn spacerh() -> @core.Node[SnakeMsg] {
  @core.Node::new(@core.Kind::Spacer, props=[@core.Height(@core.Size::Fill)])
}

///|
/// Horizontally centered in a row: fill spacers push from both sides.
fn hcentered(child : @core.Node[SnakeMsg]) -> @core.Node[SnakeMsg] {
  @core.row([spacerw(), child, spacerw()], props=[@core.Width(@core.Size::Fill)])
}

///|
/// The board is the right granularity for raster: a bounded, paint-only
/// surface inside an otherwise semantic app. Controls, text, overlay panels
/// and accessibility structure remain ordinary semantic nodes.
fn snake_board(model : SnakeModel) -> @core.Node[SnakeMsg] {
  let cellpx = 19.0
  let gap = 2.0
  let padding = 10.0
  let board_w = padding * 2.0 +
    model.cols.to_double() * cellpx +
    (model.cols - 1).to_double() * gap
  let board_h = padding * 2.0 +
    model.rows.to_double() * cellpx +
    (model.rows - 1).to_double() * gap
  let board_a = @core.rgb(21, 27, 43)
  let board_b = @core.rgb(18, 23, 37)
  let snake_head = @core.rgb(126, 231, 135)
  let snake_body = @core.rgb(63, 185, 80)
  let snake_tail = @core.rgb(46, 160, 67)
  let food_c = @core.rgb(255, 107, 107)
  let commands : Array[@core.DrawCmd] = [
    @core.DrawCmd::Rect(
      x=0.0,
      y=0.0,
      w=board_w,
      h=board_h,
      color=@core.rgb(13, 17, 28),
      radius=14.0,
    ),
  ]
  for y in 0..<model.rows {
    for x in 0..<model.cols {
      let p = { x, y, }
      let mut color = if (x + y) % 2 == 0 { board_a } else { board_b }
      let mut radius = 5.0
      if pos_eq(p, model.food) {
        color = food_c
        radius = cellpx / 2.0
      }
      for i, seg in model.body {
        if pos_eq(seg, p) {
          color = if i == 0 {
            snake_head
          } else if i < model.body.length() - 2 {
            snake_body
          } else {
            snake_tail
          }
          radius = if i == 0 { 8.0 } else { 6.0 }
        }
      }
      commands.push(
        @core.DrawCmd::Rect(
          x=padding + x.to_double() * (cellpx + gap),
          y=padding + y.to_double() * (cellpx + gap),
          w=cellpx,
          h=cellpx,
          color~,
          radius~,
        ),
      )
    }
  }
  @core.raster(
    commands,
    viewport_width=board_w,
    viewport_height=board_h,
    key="snake-board",
    props=[
      @core.Width(@core.Size::Px(board_w)),
      @core.Height(@core.Size::Px(board_h)),
      @core.TestId("snake.board"),
      @core.SemanticRole("image"),
      @core.AccessibilityLabel(
        "Snake board, score " + model.score.to_string(),
      ),
    ],
  )
}

///|
pub fn snake_view(model : SnakeModel) -> Array[@core.Node[SnakeMsg]] {
  let board = snake_board(model)
  let ink = @core.rgb(237, 242, 247)
  let dim = @core.rgb(139, 148, 163)
  let title = @core.row(
    [
      @core.text("SNAKE", props=[
        @core.FontSize(22.0),
        @core.Bold(true),
        @core.Color(ink),
      ]),
      spacerw(),
      @core.column(
        [
          @core.text("SCORE", props=[@core.FontSize(10.0), @core.Color(dim)]),
          @core.text(model.score.to_string(), props=[
            @core.FontSize(20.0),
            @core.Bold(true),
            @core.Color(ink),
          ]),
        ],
        props=[],
      ),
      @core.column(
        [
          @core.text("BEST", props=[@core.FontSize(10.0), @core.Color(dim)]),
          @core.text(model.best.to_string(), props=[
            @core.FontSize(20.0),
            @core.Bold(true),
            @core.Color(@core.rgb(126, 231, 135)),
          ]),
        ],
        props=[],
      ),
    ],
    props=[@core.Width(@core.Size::Fill), @core.Gap(20.0), @core.Padding(4.0)],
  )
  let hint = match model.phase {
    Ready => "press an arrow key to start"
    Running => " "
    Over => "game over — enter to restart"
  }
  let stage : Array[@core.Node[SnakeMsg]] = [board]
  if model.phase is Over {
    let panel = @core.column(
      [
        @core.text("GAME OVER", props=[
          @core.FontSize(24.0),
          @core.Bold(true),
          @core.Color(ink),
        ]),
        @core.text("score " + model.score.to_string(), props=[
          @core.FontSize(15.0),
          @core.Color(dim),
        ]),
        @core.button("restart", SnakeMsg::Restart, props=[
          @core.Background(@core.rgb(63, 185, 80)),
          @core.CornerRadius(10.0),
        ]),
      ],
      props=[
        @core.Gap(12.0),
        @core.Padding(28.0),
        @core.Background(@core.argb(240, 20, 25, 39)),
        @core.CornerRadius(16.0),
      ],
    )
    let centered = @core.row(
      [
        spacerw(),
        @core.column([spacerh(), panel, spacerh()], props=[
          @core.Height(@core.Size::Fill),
        ]),
        spacerw(),
      ],
      props=[@core.Width(@core.Size::Fill), @core.Height(@core.Size::Fill)],
    )
    stage.push(centered)
  }
  let board_layer = if stage.length() > 1 {
    @core.overlay(stage)
  } else {
    stage[0]
  }
  let middle = @core.column(
    [
      hcentered(board_layer),
      hcentered(
        @core.text(hint, props=[@core.FontSize(12.0), @core.Color(dim)]),
      ),
    ],
    props=[@core.Gap(12.0)],
  )
  let page = @core.column([title, spacerh(), middle, spacerh()], props=[
    @core.Width(@core.Size::Fill),
    @core.Height(@core.Size::Fill),
    @core.Gap(14.0),
    @core.Padding(20.0),
    @core.Background(@core.rgb(10, 13, 22)),
  ])
  [page]
}
