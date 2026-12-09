///|
let todo_schema_json : String =
  #|{
  #|  "name": "Todo",
  #|  "enums": [
  #|    { "name": "TodoFilter", "cases": ["all", "active", "done"] }
  #|  ],
  #|  "structs": [
  #|    {
  #|      "name": "TodoItem",
  #|      "fields": [
  #|        { "name": "id", "type": "int" },
  #|        { "name": "title", "type": "string" },
  #|        { "name": "done", "type": "bool" }
  #|      ]
  #|    },
  #|    {
  #|      "name": "TodoCounts",
  #|      "fields": [
  #|        { "name": "all", "type": "int" },
  #|        { "name": "active", "type": "int" },
  #|        { "name": "done", "type": "int" }
  #|      ]
  #|    }
  #|  ],
  #|  "view_model": [
  #|    { "name": "items", "type": "array<TodoItem>" },
  #|    { "name": "draft", "type": "string" },
  #|    { "name": "can_add", "type": "bool" },
  #|    { "name": "filter", "type": "TodoFilter" },
  #|    { "name": "counts", "type": "TodoCounts" },
  #|    { "name": "can_clear_completed", "type": "bool" },
  #|    { "name": "toast", "type": "optional<string>" },
  #|    { "name": "progress", "type": "double" }
  #|  ],
  #|  "events": [
  #|    { "name": "edit_draft", "fields": [{ "name": "text", "type": "string" }] },
  #|    { "name": "add", "fields": [] },
  #|    { "name": "toggle", "fields": [{ "name": "id", "type": "int" }] },
  #|    { "name": "set_filter", "fields": [{ "name": "filter", "type": "TodoFilter" }] }
  #|  ]
  #|}

///|
test "parse_schema and emitters generate valid Swift, TS, and MoonBit bindings" {
  guard @codegen.parse_schema(todo_schema_json) is Ok(schema) else {
    fail("expected valid schema")
  }
  assert_eq(schema.name, "Todo")
  assert_eq(schema.enums.length(), 1)
  assert_eq(schema.structs.length(), 2)

  let swift = @codegen.emit_swift(schema)
  assert_true(
    swift.contains(
      "enum TodoFilter: String, Codable, CaseIterable, Identifiable, Equatable, Sendable",
    ),
  )
  assert_true(
    swift.contains(
      "struct TodoItem: Codable, Identifiable, Equatable, Sendable",
    ),
  )
  assert_true(
    swift.contains("struct TodoViewModel: Codable, Equatable, Sendable"),
  )
  assert_true(swift.contains("case canAdd = \"can_add\""))
  assert_true(swift.contains("enum TodoEvent: Encodable, Sendable"))
  assert_true(swift.contains("case editDraft(text: String)"))
  assert_true(
    swift.contains("try container.encode(\"edit_draft\", forKey: .type)"),
  )
  assert_true(swift.contains("static let empty = TodoItem("))
  assert_true(swift.contains("static let empty = TodoViewModel("))

  let ts = @codegen.emit_ts(schema)
  assert_true(
    ts.contains("export type TodoFilter = \"all\" | \"active\" | \"done\";"),
  )
  assert_true(ts.contains("export interface TodoViewModel"))
  assert_true(ts.contains("toast: string | null;"))
  assert_true(ts.contains("export const TodoEvents ="))
  assert_true(ts.contains("editDraft: (text: string): TodoEvent"))

  let mbt = @codegen.emit_moonbit(schema)
  assert_true(mbt.contains("pub(all) enum TodoFilter"))
  assert_true(mbt.contains("pub(all) struct TodoViewModel"))
  assert_true(
    mbt.contains(
      "pub fn TodoViewModel::to_slices(self : TodoViewModel) -> Map[String, Json]",
    ),
  )
  assert_true(
    mbt.contains(
      "pub fn todo_decode_event(json : Json) -> Result[TodoEvent, String]",
    ),
  )
  assert_true(mbt.contains("Ok(EditDraft(text~))"))

  let kt = @codegen.emit_kotlin(schema, package_name="com.example.todo")
  assert_true(kt.contains("package com.example.todo"))
  assert_true(kt.contains("enum class TodoFilter(val wireValue: String)"))
  assert_true(kt.contains("data class TodoItem("))
  assert_true(kt.contains("val Empty: TodoItem = TodoItem("))
  assert_true(kt.contains("val Empty: TodoViewModel = TodoViewModel("))
  assert_true(kt.contains("data class TodoViewModel("))
  assert_true(kt.contains("sealed interface TodoEvent"))
  assert_true(kt.contains("data class EditDraft(val text: String) : TodoEvent"))
}

///|
test "parse_schema rejects malformed schemas cleanly" {
  assert_true(@codegen.parse_schema("{bad") is Err(_))
  assert_true(@codegen.parse_schema("[]") is Err(_))
  assert_true(@codegen.parse_schema("{}") is Err(_))
  assert_true(@codegen.parse_schema("{\"name\":\"A\"}") is Err(_))
  assert_true(@codegen.parse_field_type("") is Err(_))
  assert_true(@codegen.parse_field_type("optional<>") is Err(_))
  assert_true(@codegen.parse_field_type("array<>") is Err(_))
}
