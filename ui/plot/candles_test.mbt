///|
test "candles preserve chronological centers, overlay gaps and volume heights" {
  let b : @plot.Bar = { open: 4, high: 6, low: 0, close: 2, volume: 3, }
  let c = @plot.candles(
    [b, { ..b, open: 2, close: 4, volume: 6, }],
    left=0,
    right=12,
    top=0,
    bottom=8,
    volume_height=4,
    overlay=[None, Some(8)],
  ).unwrap()
  assert_eq(c.bars[0].center, 3)
  assert_eq(c.bars[1].center, 9)
  assert_true(c.bars[0].falling && !c.bars[1].falling)
  assert_eq(c.bars[0].volume, 2)
  assert_eq(c.bars[0].height, 2)
  assert_true(c.overlay == [(1, 0.0)])
}

///|
test "flat candles, absent volume and invalid bounds" {
  let b : @plot.Bar = { open: 4, high: 4, low: 4, close: 4, volume: 0, }
  let run = fn(b) { @plot.candles([b], left=0, right=10, top=0, bottom=8) }
  assert_eq(run(b).unwrap().bars[0].close, 4)
  assert_eq(run(b).unwrap().bars[0].volume, 0)
  assert_true(run({ ..b, high: 3, }) is None)
  assert_true(run({ ..b, volume: -1, }) is None)
  assert_true(
    @plot.candles([b], left=0, right=10, top=0, bottom=8, overlay=[None, None])
    is None,
  )
}
