///|
test "shared scale, missing samples, midpoint and ordering" {
  let build = fn(rows) {
    @plot.series(rows, left=0.0, right=12.0, top=0.0, bottom=8.0, gap=5.0)
  }
  guard build([[0.0, 0.0, 8.0], [3.0, 2.0, 6.0], [12.0, 8.0, 0.0]]) is Some(p) else {
    fail("missing")
  }
  assert_true(p.points[1] == [3.0, 6.0, 2.0] && p.breaks == [2])
  assert_true(build([[1.0, 2.0], [1.0, 4.0]]) is None)
  assert_true(build([[1.0, 2.0], [3.0]]) is None)
  assert_true(build([[1.0, 2.0]]).unwrap().points[0] == [6.0, 4.0])
  assert_true(@plot.nearest([0.0, 3.0, 12.0], 7.5) == Some(1))
  assert_true(@plot.nearest([], 7.5) is None)
}
