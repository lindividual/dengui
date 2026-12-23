///|
test "UiMemo caches subtree until dependency changes or invalidated" {
  let memo : @ui.UiMemo[Int, @ui.UiSection] = @ui.UiMemo::new()
  let mut builds = 0
  let s1 = memo.get(1, () => {
    builds += 1
    @ui.ui_section("sec", [@ui.ui_row("r1", Literal("v1"))])
  })
  let s2 = memo.get(1, () => {
    builds += 1
    @ui.ui_section("sec", [@ui.ui_row("r1", Literal("unexpected"))])
  })
  assert_eq(builds, 1)
  assert_eq(s1, s2)

  let s3 = memo.get(2, () => {
    builds += 1
    @ui.ui_section("sec", [@ui.ui_row("r1", Literal("v2"))])
  })
  assert_eq(builds, 2)
  assert_true(s3 != s1)

  memo.invalidate()
  let _ = memo.get(2, () => {
    builds += 1
    @ui.ui_section("sec", [@ui.ui_row("r1", Literal("v2"))])
  })
  assert_eq(builds, 3)
}

///|
test "UiKeyedMemo caches per key, recomputes on dep change, and evicts at capacity" {
  let memo : @ui.UiKeyedMemo[String, Int, @ui.UiItem] = @ui.UiKeyedMemo::new(
    max_entries=2,
  )
  let mut builds = 0
  let a1 = memo.get("a", 10, () => {
    builds += 1
    @ui.ui_row("a", Literal("A10"))
  })
  let a2 = memo.get("a", 10, () => {
    builds += 1
    @ui.ui_row("a", Literal("stale"))
  })
  assert_eq(builds, 1)
  assert_eq(a1, a2)

  let _ = memo.get("b", 20, () => {
    builds += 1
    @ui.ui_row("b", Literal("B20"))
  })
  assert_eq(memo.length(), 2)

  // Updating an existing key keeps capacity at 2 without evicting "a".
  let _ = memo.get("b", 21, () => {
    builds += 1
    @ui.ui_row("b", Literal("B21"))
  })
  assert_eq(builds, 3)
  assert_eq(memo.length(), 2)
  let _ = memo.get("a", 10, () => {
    builds += 1
    @ui.ui_row("a", Literal("rebuilt"))
  })
  assert_eq(builds, 3)

  // Inserting a third key evicts the oldest key ("a").
  let _ = memo.get("c", 30, () => {
    builds += 1
    @ui.ui_row("c", Literal("C30"))
  })
  assert_eq(builds, 4)
  assert_eq(memo.length(), 2)

  // "a" was evicted, so requesting it again invokes build.
  let _ = memo.get("a", 10, () => {
    builds += 1
    @ui.ui_row("a", Literal("A10"))
  })
  assert_eq(builds, 5)

  memo.clear()
  assert_eq(memo.length(), 0)
}
