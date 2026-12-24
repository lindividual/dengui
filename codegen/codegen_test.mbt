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
  assert_true(mbt.contains("Result::Ok(EditDraft(text~))"))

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
  assert_true(
    @codegen.parse_schema(
      "{\"name\":\"A\",\"enums\":[{\"name\":\"E\",\"cases\":[]}],\"view_model\":[]}",
    )
    is Err(_),
  )
  assert_true(
    @codegen.parse_schema(
      "{\"name\":\"A\",\"view_model\":[{\"name\":\"x\",\"type\":\"MissingType\"}]}",
    )
    is Err(_),
  )
}

///|
test "codegen supports nested arrays, optional arrays, and struct/array event fields without fallback nulls" {
  let nested_schema =
    #|{
    #|  "name": "Rich",
    #|  "enums": [
    #|    { "name": "Kind", "cases": ["a", "b"] }
    #|  ],
    #|  "structs": [
    #|    {
    #|      "name": "Tag",
    #|      "fields": [
    #|        { "name": "label", "type": "string" },
    #|        { "name": "kind", "type": "Kind" }
    #|      ]
    #|    }
    #|  ],
    #|  "view_model": [
    #|    { "name": "opt_tags", "type": "optional<array<string>>" },
    #|    { "name": "matrix", "type": "array<array<int>>" },
    #|    { "name": "opt_structs", "type": "array<optional<Tag>>" }
    #|  ],
    #|  "events": [
    #|    {
    #|      "name": "submit",
    #|      "fields": [
    #|        { "name": "note", "type": "optional<string>" },
    #|        { "name": "labels", "type": "array<string>" },
    #|        { "name": "primary", "type": "Tag" }
    #|      ]
    #|    }
    #|  ]
    #|}
  guard @codegen.parse_schema(nested_schema) is Ok(schema) else {
    fail("expected valid nested schema")
  }
  let kt = @codegen.emit_kotlin(schema)
  assert_false(kt.contains("-> null"))
  assert_false(kt.contains("matrix = null"))
  assert_false(kt.contains("optStructs = null"))
  assert_true(kt.contains("optTags = obj.optJSONArray(\"opt_tags\")?.let"))
  assert_true(kt.contains("optJSONArray(idx) ?: JSONArray()"))
  assert_true(kt.contains("if (arr.isNull(idx)) null else"))
  assert_true(kt.contains("primary.toJson()"))
  assert_true(kt.contains("JSONArray(labels)"))

  let mbt = @codegen.emit_moonbit(schema)
  assert_false(mbt.contains("unsupported decode field"))
  assert_true(mbt.contains("pub fn Tag::from_json_value(json : Json)"))
  assert_true(mbt.contains("Tag::from_json_value(raw_v)"))
}

///|
test "emit_kotlin avoids Companion collision when enum has companion case and rejects colliding cases" {
  let companion_schema =
    #|{
    #|  "name": "Chat",
    #|  "enums": [
    #|    { "name": "ConversationKind", "cases": ["companion", "person", "group"] },
    #|    { "name": "BusyKind", "cases": ["companion", "wire", "codec", "factory", "dengui_companion"] }
    #|  ],
    #|  "view_model": [
    #|    { "name": "kind", "type": "ConversationKind" },
    #|    { "name": "busy", "type": "BusyKind" }
    #|  ]
    #|}
  guard @codegen.parse_schema(companion_schema) is Ok(schema) else {
    fail("expected companion enum case schema to parse")
  }
  let kt = @codegen.emit_kotlin(schema)
  assert_true(kt.contains("  Companion(\"companion\"),\n"))
  assert_true(kt.contains("  companion object Wire {\n"))
  assert_true(kt.contains("  companion object WireCodec1 {\n"))
  assert_false(
    kt.contains(
      "enum class ConversationKind(val wireValue: String) {\n  Companion(\"companion\"),\n  Person(\"person\"),\n  Group(\"group\");\n  companion object {\n",
    ),
  )

  assert_true(
    @codegen.parse_schema(
      "{\"name\":\"A\",\"enums\":[{\"name\":\"E\",\"cases\":[\"foo_bar\",\"fooBar\"]}],\"view_model\":[]}",
    )
    is Err(_),
  )
  assert_true(
    @codegen.parse_schema(
      "{\"name\":\"A\",\"enums\":[{\"name\":\"E\",\"cases\":[\"___\"]}],\"view_model\":[]}",
    )
    is Err(_),
  )
}

///|
test "emit_moonbit qualifies Option/Result and swift_store/kotlin_compose emit valid wrappers" {
  let raw =
    #|{
    #|  "name": "Safe",
    #|  "enums": [
    #|    { "name": "Status", "cases": ["none", "some", "ok", "err"] }
    #|  ],
    #|  "structs": [
    #|    {
    #|      "name": "HeaderSlice",
    #|      "fields": [
    #|        { "name": "status", "type": "Status" },
    #|        { "name": "note", "type": "optional<string>" }
    #|      ]
    #|    }
    #|  ],
    #|  "view_model": [
    #|    { "name": "header", "type": "HeaderSlice" }
    #|  ],
    #|  "events": [
    #|    { "name": "ping", "fields": [] }
    #|  ]
    #|}
  guard @codegen.parse_schema(raw) is Ok(schema) else {
    fail("expected schema with none/some/ok/err enum cases to parse")
  }
  let mbt = @codegen.emit_moonbit(schema)
  assert_true(mbt.contains("Option::None"))
  assert_true(mbt.contains("Option::Some("))
  assert_true(mbt.contains("Result::Ok("))
  assert_true(mbt.contains("Result::Err("))

  let store = @codegen.emit_swift_store(schema)
  assert_true(store.contains("final class SafeStore: ObservableObject"))
  assert_true(store.contains("let header: SliceBox<HeaderSlice>"))
  assert_true(store.contains("func dispatch(_ event: SafeEvent)"))

  let compose = @codegen.emit_kotlin_compose(
    schema,
    package_name="com.example.safe",
  )
  assert_true(compose.contains("package com.example.safe"))
  assert_true(compose.contains("data class SafeSlices("))
  assert_true(
    compose.contains(
      "fun rememberSafeSlices(core: DengCore<SafeViewModel>): SafeSlices",
    ),
  )
  assert_true(
    compose.contains(
      "core.sliceFlow(\"header\", HeaderSlice.Empty, HeaderSlice::fromJson)",
    ),
  )
}
