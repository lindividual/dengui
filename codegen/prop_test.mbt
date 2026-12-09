///|
fn sanitize_ident(raw : String, fallback : String) -> String {
  let buf = StringBuilder()
  for ch in raw {
    if (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') {
      buf.write_char(ch)
    }
  }
  let out = buf.to_string()
  if out == "" {
    fallback
  } else {
    out
  }
}

///|
fn prop_codegen_valid_and_deterministic(seed : (String, Bool)) -> Bool {
  let tag = sanitize_ident(seed.0, "Feature")
  let name = "Gen" + tag
  let with_banner = seed.1
  let fields : Array[Json] = [
    Json::object({ "name": Json::string("count"), "type": Json::string("int") }),
    Json::object({
      "name": Json::string("tab"),
      "type": Json::string("TabKind"),
    }),
  ]
  if with_banner {
    fields.push(
      Json::object({
        "name": Json::string("banner"),
        "type": Json::string("optional<string>"),
      }),
    )
  }
  let raw = Json::object({
    "name": Json::string(name),
    "enums": Json::array([
      Json::object({
        "name": Json::string("TabKind"),
        "cases": Json::array([Json::string("main"), Json::string("detail")]),
      }),
    ]),
    "structs": Json::array([]),
    "view_model": Json::array(fields),
    "events": Json::array([
      Json::object({
        "name": Json::string("set_tab"),
        "fields": Json::array([
          Json::object({
            "name": Json::string("tab"),
            "type": Json::string("TabKind"),
          }),
        ]),
      }),
    ]),
  }).stringify()
  guard @codegen.parse_schema(raw) is Ok(schema) else { return false }
  let sw1 = @codegen.emit_swift(schema)
  let sw2 = @codegen.emit_swift(schema)
  let ts1 = @codegen.emit_ts(schema)
  let mb1 = @codegen.emit_moonbit(schema)
  let kt1 = @codegen.emit_kotlin(schema)
  let kt2 = @codegen.emit_kotlin(schema)
  sw1 == sw2 &&
  kt1 == kt2 &&
  sw1.contains(name + "ViewModel") &&
  ts1.contains(name + "ViewModel") &&
  mb1.contains(name + "ViewModel") &&
  kt1.contains("data class " + name + "ViewModel") &&
  kt1.contains("sealed interface " + name + "Event") &&
  mb1.contains("decode_event")
}

///|
test "quickcheck codegen emitters are deterministic and well-typed" {
  @qc.quick_check_fn(
    prop_codegen_valid_and_deterministic,
    max_success=100,
    max_size=20,
  )
}

///|
fn prop_parse_schema_never_panics(garbage : String) -> Bool {
  if garbage.contains("\"view_model\"") {
    return true
  }
  @codegen.parse_schema(garbage) is Err(_)
}

///|
test "quickcheck parse_schema rejects arbitrary malformed input cleanly" {
  @qc.quick_check_fn(
    prop_parse_schema_never_panics,
    max_success=100,
    max_size=30,
  )
}
