///|
test "bind rejects missing or repeated slots before any side effect" {
  let calls = []
  let parts = {
    "a": fn() {
      calls.push(1)
      1
    },
    "b": fn() {
      calls.push(2)
      2
    },
  }
  assert_true(@regions.bind(["a", "a"], parts) is None)
  assert_true(@regions.bind(["a", "c"], parts) is None)
  assert_true(calls.is_empty())
  assert_true(@regions.bind(["b", "a"], parts) == Some([2, 1]))
  assert_true(calls == [2, 1])
}
