///|
test "host events queue before registration flush in order and invalidate" {
  ignore(@shell.semantic_ops_json())
  @shell.host_event("first")
  @shell.host_event("second")
  assert_eq(@shell.is_dirty(), 0)
  let seen : Ref[Array[String]] = { val: [], }
  @shell.register_host_event_handler(fn(payload) { seen.val.push(payload) })
  assert_eq(seen.val, ["first", "second"])
  assert_eq(@shell.is_dirty(), 1)

  ignore(@shell.semantic_ops_json())
  @shell.host_event("third")
  assert_eq(seen.val, ["first", "second", "third"])
  assert_eq(@shell.is_dirty(), 1)
}
