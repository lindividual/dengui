///|
test "utf8_byte_len counts wire bytes rather than UTF-16 units" {
  assert_eq(utf8_byte_len("abc"), 3)
  assert_eq(utf8_byte_len("hé·"), 5)
  assert_eq(utf8_byte_len("🤣"), 4)
  assert_eq(utf8_byte_len("hé·🤣"), 9)
}
