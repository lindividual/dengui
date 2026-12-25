///|
let sample_wire_v3_schema : String =
  #|{
  #|  "version": 3,
  #|  "name": "DengWireV3Protocol",
  #|  "enums": [
  #|    { "name": "SpringProp", "cases": ["opacity", "translate_x", "translate_y", "scale"] },
  #|    { "name": "SemanticRole", "cases": ["none", "button", "switch", "status"] },
  #|    { "name": "FontWeight", "cases": ["regular", "medium", "semibold", "bold"] }
  #|  ],
  #|  "primitives": ["column", "row", "text", "button", "input", "path", "custom_slot"],
  #|  "modifiers": ["padding", "gap", "font_size", "font_weight", "border", "spring", "a11y", "test_id"],
  #|  "ops": ["mount", "update_props", "move", "remove", "reset"]
  #|}

///|
test "parse_wire_v3_schema and emit all four targets" {
  let schema = match @codegen.parse_wire_v3_schema(sample_wire_v3_schema) {
    Ok(s) => s
    Err(err) => fail("unexpected parse error: \{err}")
  }
  assert_eq(schema.version, 3)
  assert_eq(schema.ops.length(), 5)

  let swift = @codegen.emit_wire_v3_swift(schema)
  assert_true(swift.contains("public enum DengV3SpringProp"))
  assert_true(swift.contains("case translateX = \"translate_x\""))
  assert_true(swift.contains("case `switch`"))
  assert_true(swift.contains("public static let version: Int = 3"))

  let kotlin = @codegen.emit_wire_v3_kotlin(schema)
  assert_true(kotlin.contains("enum class DengV3SpringProp(val wire: String)"))
  assert_true(kotlin.contains("TranslateX(\"translate_x\")"))
  assert_true(kotlin.contains("object DengWireV3Protocol"))

  let web = @codegen.emit_wire_v3_web(schema)
  assert_true(web.contains("export const WIRE_V3_VERSION = 3;"))
  assert_true(web.contains("SPRING_PROP_VALUES"))

  let mbt = @codegen.emit_wire_v3_moonbit(schema)
  assert_true(mbt.contains("pub const WIRE_V3_VERSION : Int = 3"))
  assert_true(mbt.contains("wire_v3_ops"))
}

///|
test "parse_wire_v3_schema rejects wrong version and duplicate entries" {
  let wrong_ver =
    #|{"version": 2, "name": "Bad", "enums": [], "primitives": ["text"], "modifiers": ["gap"], "ops": ["mount"]}
  assert_true(@codegen.parse_wire_v3_schema(wrong_ver) is Err(_))

  let dup_prim =
    #|{"version": 3, "name": "Bad", "enums": [], "primitives": ["text", "text"], "modifiers": ["gap"], "ops": ["mount"]}
  assert_true(@codegen.parse_wire_v3_schema(dup_prim) is Err(_))
}
