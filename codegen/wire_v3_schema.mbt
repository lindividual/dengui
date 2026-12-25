///|
#derive(Eq, Debug)
pub(all) struct WireV3EnumDef {
  name : String
  cases : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct WireV3Schema {
  version : Int32
  name : String
  enums : Array[WireV3EnumDef]
  primitives : Array[String]
  modifiers : Array[String]
  ops : Array[String]
}

///|
fn parse_wire_v3_enum_r(item : Json) -> WireV3EnumDef raise SchemaErr {
  let obj = s_obj(item, "wire_v3 enum")
  let name = s_str(obj, "name", "wire_v3 enum")
  guard obj.get("cases") is Some(Array(carr)) else {
    raise SchemaErr("wire_v3 enum \{name} missing cases")
  }
  let cases = s_non_empty_strs(carr, "wire_v3 enum \{name}.cases")
  let seen_pascal : Map[String, Bool] = Map([])
  for c in cases {
    let pascal = to_pascal_case(c)
    if pascal == "" {
      raise SchemaErr("wire_v3 enum \{name} case '\{c}' has empty identifier")
    }
    if seen_pascal.contains(pascal) {
      raise SchemaErr("wire_v3 enum \{name} has colliding case '\{pascal}'")
    }
    seen_pascal[pascal] = true
  }
  { name, cases, }
}

///|
pub fn parse_wire_v3_schema(json_text : String) -> Result[WireV3Schema, String] {
  run_schema(() => {
    let parsed = @json.parse(json_text) catch {
      err => raise SchemaErr("invalid wire_v3 schema JSON: \{err}")
    }
    let root = s_obj(parsed, "wire_v3 schema root")
    let version = s_req_int(root, "version", "wire_v3 schema")
    if version != 3 {
      raise SchemaErr("wire_v3 schema version must be 3")
    }
    let name = s_str(root, "name", "wire_v3 schema")
    guard root.get("enums") is Some(Array(earr)) else {
      raise SchemaErr("wire_v3 schema missing enums array")
    }
    let enums : Array[WireV3EnumDef] = []
    let seen_enums : Map[String, Bool] = Map([])
    for item in earr {
      let e = parse_wire_v3_enum_r(item)
      if seen_enums.contains(e.name) {
        raise SchemaErr("duplicate wire_v3 enum '\{e.name}'")
      }
      seen_enums[e.name] = true
      enums.push(e)
    }
    guard root.get("primitives") is Some(Array(parr)) else {
      raise SchemaErr("wire_v3 schema missing primitives array")
    }
    let primitives = s_non_empty_strs(parr, "wire_v3.primitives")
    guard root.get("modifiers") is Some(Array(marr)) else {
      raise SchemaErr("wire_v3 schema missing modifiers array")
    }
    let modifiers = s_non_empty_strs(marr, "wire_v3.modifiers")
    guard root.get("ops") is Some(Array(oarr)) else {
      raise SchemaErr("wire_v3 schema missing ops array")
    }
    let ops = s_non_empty_strs(oarr, "wire_v3.ops")
    { version, name, enums, primitives, modifiers, ops, }
  })
}
