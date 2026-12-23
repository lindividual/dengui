///|
fn node_json(node : @ui.UiNode) -> String {
  @ui.ui_page("memo", Literal("Memo"), [@ui.compose("g", node)]).screen.to_json_string()
}

///|
test "UiMemoCache reuses unchanged subtrees, rebuilds on hash change, and prunes stale keys" {
  let cache = @ui.UiMemoCache::new()
  let mut builds = 0

  let build_card = (label : String) => {
    builds += 1
    @ui.text("card", Literal(label))
  }

  let h1 = @ui.memo_hash_string("alpha")
  let n1 = cache.memo("row-1", h1, () => build_card("Alpha"))
  let n2 = cache.memo("row-1", h1, () => build_card("Alpha (stale)"))

  assert_eq(builds, 1)
  assert_eq(cache.hits(), 1)
  assert_eq(cache.misses(), 1)
  assert_eq(node_json(n1), node_json(n2))

  // Changing deps_hash triggers a rebuild.
  let h2 = @ui.memo_hash_combine(h1, 2UL)
  let n3 = cache.memo("row-1", h2, () => build_card("Beta"))
  assert_eq(builds, 2)
  assert_eq(cache.hits(), 1)
  assert_eq(cache.misses(), 2)
  assert_true(node_json(n3) != node_json(n1))

  // Second entry + prune removes unreferenced keys.
  ignore(cache.memo("row-2", @ui.memo_hash_string("gamma"), () => build_card("Gamma")))
  assert_eq(cache.size(), 2)
  cache.prune(["row-2"])
  assert_eq(cache.size(), 1)

  cache.clear()
  assert_eq(cache.size(), 0)
  assert_eq(cache.hits(), 0)
  assert_eq(cache.misses(), 0)
}

///|
test "top-level memo helper caches across calls and resets cleanly" {
  @ui.reset_memo_cache()
  let mut calls = 0
  let h = @ui.memo_hash_string("summary")
  let first = @ui.memo("summary", h, () => {
    calls += 1
    @ui.text("summary_title", Literal("Ready"))
  })
  let second = @ui.memo("summary", h, () => {
    calls += 1
    @ui.text("summary_title", Literal("Should Not Build"))
  })
  assert_eq(calls, 1)
  assert_eq(node_json(first), node_json(second))
  @ui.reset_memo_cache()
}
