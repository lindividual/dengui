///|
test "adding a task trims and clears the draft" {
  let m = @todo.TodoModel::new()
  let m1 = @todo.todo_update(@todo.TodoMsg::EditDraft("  write tests  "), m)
  let m2 = @todo.todo_update(@todo.TodoMsg::Add, m1)
  assert_eq(m2.items.length(), 4)
  assert_eq(m2.items[3].title, "write tests")
  assert_eq(m2.draft, "")
}

///|
test "empty drafts add nothing" {
  let m = @todo.TodoModel::new()
  let m1 = @todo.todo_update(@todo.TodoMsg::EditDraft("   "), m)
  let m2 = @todo.todo_update(@todo.TodoMsg::Add, m1)
  assert_eq(m2.items.length(), 3)
}

///|
test "toggle flips done" {
  let m = @todo.TodoModel::new()
  assert_eq(m.items[1].done, false)
  let m2 = @todo.todo_update(@todo.TodoMsg::Toggle(2), m)
  assert_eq(m2.items[1].done, true)
  let m3 = @todo.todo_update(@todo.TodoMsg::Toggle(2), m2)
  assert_eq(m3.items[1].done, false)
}

///|
test "delete removes exactly the target" {
  let m = @todo.TodoModel::new()
  let m2 = @todo.todo_update(@todo.TodoMsg::Delete(1), m)
  assert_eq(m2.items.length(), 2)
  assert_eq(m2.items[0].id, 2)
  // deleting again is a no-op, not an error
  let m3 = @todo.todo_update(@todo.TodoMsg::Delete(1), m2)
  assert_eq(m3.items.length(), 2)
}

///|
test "ids never repeat after deletion" {
  let m = @todo.TodoModel::new()
  let m1 = @todo.todo_update(@todo.TodoMsg::Delete(3), m)
  let m2 = @todo.todo_update(@todo.TodoMsg::EditDraft("fresh"), m1)
  let m3 = @todo.todo_update(@todo.TodoMsg::Add, m2)
  // the recycled tail slot must not reuse id 3
  assert_eq(m3.items[2].id, 4)
}

///|
test "host event item is appended without replacing the draft" {
  let m = @todo.TodoModel::new()
  let m1 = @todo.todo_update(@todo.TodoMsg::EditDraft("local draft"), m)
  let m2 = @todo.todo_update(@todo.TodoMsg::AddHostItem("  platform result  "), m1)
  assert_eq(m2.items.length(), 4)
  assert_eq(m2.items[3].title, "platform result")
  assert_eq(m2.draft, "local draft")
  assert_eq(m2.next_id, 5)
}
