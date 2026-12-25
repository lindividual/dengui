///|
fn is_enum_name(schema : AppSchema, name : String) -> Bool {
  schema.enums.iter().any(fn(e) { e.name == name })
}

///|
fn enum_first_case(schema : AppSchema, name : String) -> String? {
  for e in schema.enums {
    if e.name == name && e.cases.length() > 0 {
      return Some(e.cases[0])
    }
  }
  None
}

///|
fn mbt_type(ty : FieldType) -> String {
  match ty {
    TString => "String"
    TInt => "Int32"
    TDouble => "Double"
    TBool => "Bool"
    TOptional(inner) => mbt_type(inner) + "?"
    TArray(inner) => "Array[" + mbt_type(inner) + "]"
    TNamed(name) => name
  }
}

///|
fn mbt_json_expr(ty : FieldType, expr : String, depth : Int32) -> String {
  match ty {
    TString => "Json::string(\{expr})"
    TInt => "Json::number(\{expr}.to_double())"
    TDouble => "Json::number(\{expr})"
    TBool => "Json::boolean(\{expr})"
    TOptional(inner) => {
      let v = if depth == 0 { "v" } else { "v" + depth.to_string() }
      let inner_json = mbt_json_expr(inner, v, depth + 1)
      "match \{expr} { Option::Some(\{v}) => \{inner_json}; Option::None => Json::null() }"
    }
    TArray(inner) => {
      let item = if depth == 0 { "item" } else { "item" + depth.to_string() }
      let item_json = mbt_json_expr(inner, item, depth + 1)
      "Json::array(\{expr}.map(fn(\{item}) { \{item_json} }))"
    }
    TNamed(_) => "\{expr}.to_json_value()"
  }
}

///|
fn swift_type(ty : FieldType) -> String {
  match ty {
    TString => "String"
    TInt => "Int32"
    TDouble => "Double"
    TBool => "Bool"
    TOptional(inner) => swift_type(inner) + "?"
    TArray(inner) => "[" + swift_type(inner) + "]"
    TNamed(name) => name
  }
}

///|
fn swift_default_expr(schema : AppSchema, ty : FieldType) -> String {
  match ty {
    TString => "\"\""
    TInt => "0"
    TDouble => "0.0"
    TBool => "false"
    TOptional(_) => "nil"
    TArray(_) => "[]"
    TNamed(name) =>
      match enum_first_case(schema, name) {
        Some(c) => "\{name}.\{to_camel_case(c)}"
        None => "\{name}.empty"
      }
  }
}

///|
fn kotlin_type(ty : FieldType) -> String {
  match ty {
    TString => "String"
    TInt => "Int"
    TDouble => "Double"
    TBool => "Boolean"
    TOptional(inner) => kotlin_type(inner) + "?"
    TArray(inner) => "List<" + kotlin_type(inner) + ">"
    TNamed(name) => name
  }
}

///|
fn kotlin_default_expr(schema : AppSchema, ty : FieldType) -> String {
  match ty {
    TString => "\"\""
    TInt => "0"
    TDouble => "0.0"
    TBool => "false"
    TOptional(_) => "null"
    TArray(_) => "emptyList()"
    TNamed(name) =>
      if is_enum_name(schema, name) {
        "\{name}.entries.first()"
      } else {
        "\{name}.Empty"
      }
  }
}

///|
fn kotlin_decode_array_expr(
  schema : AppSchema,
  inner : FieldType,
  arr_expr : String,
  depth : Int32,
) -> String {
  let idx = if depth == 0 { "idx" } else { "idx" + depth.to_string() }
  let elem = match inner {
    TString => "\{arr_expr}.optString(\{idx}, \"\")"
    TInt => "\{arr_expr}.optInt(\{idx}, 0)"
    TDouble => "\{arr_expr}.optDouble(\{idx}, 0.0)"
    TBool => "\{arr_expr}.optBoolean(\{idx}, false)"
    TNamed(name) =>
      if is_enum_name(schema, name) {
        "\{name}.fromWire(\{arr_expr}.optString(\{idx}, \"\"))"
      } else {
        "\{name}.fromJson(\{arr_expr}.optJSONObject(\{idx}) ?: JSONObject())"
      }
    TOptional(opt_inner) => {
      let inner_expr = match opt_inner {
        TString => "\{arr_expr}.optString(\{idx})"
        TInt => "\{arr_expr}.optInt(\{idx})"
        TDouble => "\{arr_expr}.optDouble(\{idx})"
        TBool => "\{arr_expr}.optBoolean(\{idx})"
        TNamed(name) =>
          if is_enum_name(schema, name) {
            "\{name}.fromWire(\{arr_expr}.optString(\{idx}))"
          } else {
            "\{arr_expr}.optJSONObject(\{idx})?.let { \{name}.fromJson(it) }"
          }
        TArray(sub) => {
          let av = "arr" + (depth + 1).to_string()
          let lp = kotlin_decode_array_expr(schema, sub, av, depth + 1)
          "\{arr_expr}.optJSONArray(\{idx})?.let { \{av} -> \{lp} }"
        }
        TOptional(_) => "null"
      }
      "if (\{arr_expr}.isNull(\{idx})) null else \{inner_expr}"
    }
    TArray(sub_inner) => {
      let av = "arr" + (depth + 1).to_string()
      let lp = kotlin_decode_array_expr(schema, sub_inner, av, depth + 1)
      "(\{arr_expr}.optJSONArray(\{idx}) ?: JSONArray()).let { \{av} -> \{lp} }"
    }
  }
  "(0 until \{arr_expr}.length()).map { \{idx} -> \{elem} }"
}

///|
fn kotlin_decode_field_expr(
  schema : AppSchema,
  ty : FieldType,
  key : String,
) -> String {
  match ty {
    TString => "obj.optString(\"\{key}\", \"\")"
    TInt => "obj.optInt(\"\{key}\", 0)"
    TDouble => "obj.optDouble(\"\{key}\", 0.0)"
    TBool => "obj.optBoolean(\"\{key}\", false)"
    TOptional(inner) =>
      match inner {
        TString =>
          "if (obj.isNull(\"\{key}\")) null else obj.optString(\"\{key}\")"
        TInt => "if (obj.isNull(\"\{key}\")) null else obj.optInt(\"\{key}\")"
        TDouble =>
          "if (obj.isNull(\"\{key}\")) null else obj.optDouble(\"\{key}\")"
        TBool =>
          "if (obj.isNull(\"\{key}\")) null else obj.optBoolean(\"\{key}\")"
        TNamed(name) =>
          if is_enum_name(schema, name) {
            "if (obj.isNull(\"\{key}\")) null else \{name}.fromWire(obj.optString(\"\{key}\"))"
          } else {
            "obj.optJSONObject(\"\{key}\")?.let { \{name}.fromJson(it) }"
          }
        TArray(sub_inner) => {
          let lp = kotlin_decode_array_expr(schema, sub_inner, "arr", 0)
          "obj.optJSONArray(\"\{key}\")?.let { arr -> \{lp} }"
        }
        TOptional(_) => "null"
      }
    TArray(inner) => {
      let lp = kotlin_decode_array_expr(schema, inner, "arr", 0)
      "(obj.optJSONArray(\"\{key}\") ?: JSONArray()).let { arr -> \{lp} }"
    }
    TNamed(name) =>
      if is_enum_name(schema, name) {
        "\{name}.fromWire(obj.optString(\"\{key}\", \"\"))"
      } else {
        "\{name}.fromJson(obj.optJSONObject(\"\{key}\") ?: JSONObject())"
      }
  }
}

///|
fn ts_type(ty : FieldType) -> String {
  match ty {
    TString => "string"
    TInt | TDouble => "number"
    TBool => "boolean"
    TOptional(inner) => ts_type(inner) + " | null"
    TArray(inner) => ts_type(inner) + "[]"
    TNamed(name) => name
  }
}

///|
fn is_slot_patchable_type(schema : AppSchema, ty : FieldType) -> Bool {
  match ty {
    TString | TInt | TDouble | TBool => true
    TNamed(n) => is_enum_name(schema, n)
    _ => false
  }
}

///|
fn slot_enum_default_wire(schema : AppSchema, name : String) -> String {
  enum_first_case(schema, name).unwrap_or("")
}

///|
fn slot_js_default(schema : AppSchema, ty : FieldType) -> String {
  match ty {
    TString => "\"\""
    TInt => "0"
    TDouble => "0.0"
    TBool => "false"
    TOptional(_) => "null"
    TArray(_) => "[]"
    TNamed(n) =>
      if is_enum_name(schema, n) {
        "\"\{slot_enum_default_wire(schema, n)}\""
      } else {
        "{}"
      }
  }
}

///|
pub fn emit_slots_moonbit(schema : AppSchema) -> String {
  let mut out = "// Generated by dengui codegen --slots from \{schema.name}. DO NOT EDIT.\n\n"
  for e in schema.enums {
    out = out + "///|\n#derive(Eq, Debug)\npub(all) enum \{e.name} {\n"
    for c in e.cases {
      out = out + "  \{to_pascal_case(c)}\n"
    }
    out = out + "}\n\n"
    out = out +
      "///|\npub fn \{e.name}::as_wire(self : \{e.name}) -> String {\n  match self {\n"
    for c in e.cases {
      out = out + "    \{to_pascal_case(c)} => \"\{c}\"\n"
    }
    out = out + "  }\n}\n\n"
  }
  for svm in schema.slot_view_models {
    out = out +
      "///|\n#derive(Eq, Debug)\npub(all) struct \{svm.name}ViewModel {\n"
    for f in svm.fields {
      out = out + "  \{f.name} : \{mbt_type(f.ty)}\n"
    }
    out = out + "}\n\n"
    out = out +
      "///|\npub fn \{svm.name}ViewModel::slot_id() -> String {\n  \"\{svm.slot_id}\"\n}\n\n"
    out = out +
      "///|\npub fn \{svm.name}ViewModel::slice_name() -> String {\n  \"\{svm.slice}\"\n}\n\n"
    out = out +
      "///|\npub fn \{svm.name}ViewModel::to_json(self : \{svm.name}ViewModel) -> Json {\n"
    out = out + "  let obj : Map[String, Json] = Map([])\n"
    for f in svm.fields {
      let expr = match f.ty {
        TNamed(n) if is_enum_name(schema, n) =>
          "Json::string(self.\{f.name}.as_wire())"
        _ => mbt_json_expr(f.ty, "self.\{f.name}", 0)
      }
      out = out + "  obj[\"\{f.name}\"] = \{expr}\n"
    }
    out = out + "  Json::object(obj)\n}\n\n"
    out = out +
      "///|\n/// Compute a `$values` incremental patch when only flat scalar/enum fields changed,\n"
    out = out +
      "/// full `to_json()` when array/struct fields changed, or `None` when unchanged.\n"
    out = out +
      "pub fn \{svm.name}ViewModel::diff_values_patch(\n  self : \{svm.name}ViewModel,\n  prev : \{svm.name}ViewModel,\n) -> Json? {\n"
    out = out + "  if self == prev {\n    return None\n  }\n"
    for f in svm.fields {
      if !is_slot_patchable_type(schema, f.ty) {
        out = out +
          "  if self.\{f.name} != prev.\{f.name} {\n    return Some(self.to_json())\n  }\n"
      }
    }
    out = out + "  let patch : Map[String, Json] = Map([])\n"
    for f in svm.fields {
      if is_slot_patchable_type(schema, f.ty) {
        let expr = match f.ty {
          TNamed(n) if is_enum_name(schema, n) =>
            "Json::string(self.\{f.name}.as_wire())"
          _ => mbt_json_expr(f.ty, "self.\{f.name}", 0)
        }
        out = out +
          "  if self.\{f.name} != prev.\{f.name} {\n    patch[\"\{f.name}\"] = \{expr}\n  }\n"
      }
    }
    out = out +
      "  Some(Json::object({ \"$values\": Json::object(patch) }))\n}\n\n"
    if svm.triggers.length() > 0 {
      out = out +
        "///|\n#derive(Eq, Debug)\npub(all) enum \{svm.name}Trigger {\n"
      for tr in svm.triggers {
        if tr.fields.length() == 0 {
          out = out + "  \{to_pascal_case(tr.name)}\n"
        } else {
          let mut params = ""
          for i, f in tr.fields {
            if i > 0 {
              params = params + ", "
            }
            params = params + "\{mbt_type(f.ty)}"
          }
          out = out + "  \{to_pascal_case(tr.name)}(\{params})\n"
        }
      }
      out = out + "}\n\n"
    }
  }
  out
}

///|
fn swift_patch_extract_expr(schema : AppSchema, f : FieldDef) -> String {
  match f.ty {
    TString => "vals[\"\{f.name}\"] as? String"
    TInt => "(vals[\"\{f.name}\"] as? NSNumber)?.intValue"
    TDouble => "(vals[\"\{f.name}\"] as? NSNumber)?.doubleValue"
    TBool => "vals[\"\{f.name}\"] as? Bool"
    TNamed(n) if is_enum_name(schema, n) =>
      "(vals[\"\{f.name}\"] as? String).flatMap(\{n}.init(rawValue:))"
    _ => "nil"
  }
}

///|
pub fn emit_slots_swift(schema : AppSchema) -> String {
  let mut out = "// Generated by dengui codegen --slots from \{schema.name}. DO NOT EDIT.\nimport Foundation\n\n"
  for e in schema.enums {
    out = out +
      "enum \{e.name}: String, Codable, CaseIterable, Equatable, Sendable {\n"
    for c in e.cases {
      let ident = swift_escape_case_ident(to_camel_case(c))
      out = out + "  case \{ident} = \"\{c}\"\n"
    }
    out = out + "}\n\n"
  }
  for svm in schema.slot_view_models {
    out = out + "struct \{svm.name}ViewModel: Codable, Equatable, Sendable {\n"
    out = out + "  static let slotId = \"\{svm.slot_id}\"\n"
    out = out + "  static let sliceName = \"\{svm.slice}\"\n\n"
    for f in svm.fields {
      out = out + "  var \{to_camel_case(f.name)}: \{swift_type(f.ty)}\n"
    }
    out = out + "\n  static let empty = \{svm.name}ViewModel(\n"
    for i, f in svm.fields {
      let comma = if i + 1 < svm.fields.length() { "," } else { "" }
      out = out +
        "    \{to_camel_case(f.name)}: \{swift_default_expr(schema, f.ty)}\{comma}\n"
    }
    out = out + "  )\n\n"
    out = out +
      "  static func applySliceJSON(_ obj: [String: Any], onto current: Self) -> Self {\n"
    out = out + "    if let vals = obj[\"$values\"] as? [String: Any] {\n"
    out = out + "      var next = current\n"
    for f in svm.fields {
      if is_slot_patchable_type(schema, f.ty) {
        let cname = to_camel_case(f.name)
        out = out +
          "      if let v = \{swift_patch_extract_expr(schema, f)} { next.\{cname} = v }\n"
      }
    }
    out = out + "      return next\n"
    out = out + "    }\n"
    out = out +
      "    guard let data = try? JSONSerialization.data(withJSONObject: obj),\n"
    out = out +
      "          let decoded = try? JSONDecoder().decode(Self.self, from: data) else {\n"
    out = out + "      return current\n"
    out = out + "    }\n"
    out = out + "    return decoded\n"
    out = out + "  }\n}\n\n"
    if svm.triggers.length() > 0 {
      out = out + "enum \{svm.name}Trigger: Sendable {\n"
      for tr in svm.triggers {
        let cname = swift_escape_case_ident(capability_ident_camel(tr.name))
        if tr.fields.length() == 0 {
          out = out + "  case \{cname}\n"
        } else {
          let mut params = ""
          for i, f in tr.fields {
            if i > 0 {
              params = params + ", "
            }
            params = params + "\{to_camel_case(f.name)}: \{swift_type(f.ty)}"
          }
          out = out + "  case \{cname}(\{params})\n"
        }
      }
      out = out + "\n  func wireJSON() -> String {\n"
      out = out + "    let payload: [String: Any]\n"
      out = out + "    switch self {\n"
      for tr in svm.triggers {
        let cname = swift_escape_case_ident(capability_ident_camel(tr.name))
        let wire_tag = to_pascal_case(to_snake_case(tr.name))
        if tr.fields.length() == 0 {
          out = out + "    case .\{cname}:\n"
          out = out + "      payload = [\"event\": \"\{wire_tag}\"]\n"
        } else {
          let mut binds = ""
          let mut arr_items = "\"\{wire_tag}\""
          for i, f in tr.fields {
            let fn_name = to_camel_case(f.name)
            if i > 0 {
              binds = binds + ", "
            }
            binds = binds + "let \{fn_name}"
            let arg_expr = match f.ty {
              TNamed(n) if is_enum_name(schema, n) => "\{fn_name}.rawValue"
              _ => fn_name
            }
            arr_items = arr_items + ", \{arg_expr}"
          }
          out = out + "    case .\{cname}(\{binds}):\n"
          out = out + "      payload = [\"event\": [\{arr_items}]]\n"
        }
      }
      out = out + "    }\n"
      out = out +
        "    guard let data = try? JSONSerialization.data(withJSONObject: payload),\n"
      out = out +
        "          let str = String(data: data, encoding: .utf8) else { return \"{}\" }\n"
      out = out + "    return str\n"
      out = out + "  }\n}\n\n"
    }
  }
  out
}

///|
fn kotlin_patch_extract_expr(schema : AppSchema, f : FieldDef) -> String {
  let cname = to_camel_case(f.name)
  match f.ty {
    TString =>
      "if (vals.has(\"\{f.name}\")) vals.optString(\"\{f.name}\", current.\{cname}) else current.\{cname}"
    TInt =>
      "if (vals.has(\"\{f.name}\")) vals.optInt(\"\{f.name}\", current.\{cname}) else current.\{cname}"
    TDouble =>
      "if (vals.has(\"\{f.name}\")) vals.optDouble(\"\{f.name}\", current.\{cname}) else current.\{cname}"
    TBool =>
      "if (vals.has(\"\{f.name}\")) vals.optBoolean(\"\{f.name}\", current.\{cname}) else current.\{cname}"
    TNamed(n) if is_enum_name(schema, n) =>
      "if (vals.has(\"\{f.name}\")) \{n}.fromWire(vals.optString(\"\{f.name}\", current.\{cname}.wire)) else current.\{cname}"
    _ => "current.\{cname}"
  }
}

///|
pub fn emit_slots_kotlin(
  schema : AppSchema,
  package_name~ : String = "ai.dengui.android",
) -> String {
  let mut out = "// Generated by dengui codegen --slots from \{schema.name}. DO NOT EDIT.\n"
  out = out + "package \{package_name}\n\n"
  out = out + "import org.json.JSONArray\nimport org.json.JSONObject\n\n"
  for e in schema.enums {
    out = out + "enum class \{e.name}(val wire: String) {\n"
    for i, c in e.cases {
      let sep = if i + 1 < e.cases.length() { "," } else { ";" }
      out = out + "  \{to_pascal_case(c)}(\"\{c}\")\{sep}\n"
    }
    let fb = if e.cases.length() > 0 { to_pascal_case(e.cases[0]) } else { "" }
    out = out + "\n  companion object {\n"
    out = out +
      "    fun fromWire(wire: String): \{e.name} = entries.firstOrNull { it.wire == wire } ?: \{fb}\n"
    out = out + "  }\n}\n\n"
  }
  for svm in schema.slot_view_models {
    out = out + "data class \{svm.name}ViewModel(\n"
    for f in svm.fields {
      out = out + "  val \{to_camel_case(f.name)}: \{kotlin_type(f.ty)},\n"
    }
    out = out + ") {\n  companion object {\n"
    out = out + "    const val SLOT_ID = \"\{svm.slot_id}\"\n"
    out = out + "    const val SLICE_NAME = \"\{svm.slice}\"\n\n"
    out = out + "    val Empty = \{svm.name}ViewModel(\n"
    for f in svm.fields {
      out = out +
        "      \{to_camel_case(f.name)} = \{kotlin_default_expr(schema, f.ty)},\n"
    }
    out = out + "    )\n\n"
    out = out +
      "    fun fromJson(obj: JSONObject): \{svm.name}ViewModel = \{svm.name}ViewModel(\n"
    for f in svm.fields {
      let expr = match f.ty {
        TNamed(n) if is_enum_name(schema, n) =>
          "\{n}.fromWire(obj.optString(\"\{f.name}\", \"\{slot_enum_default_wire(schema, n)}\"))"
        _ => kotlin_decode_field_expr(schema, f.ty, f.name)
      }
      out = out + "      \{to_camel_case(f.name)} = \{expr},\n"
    }
    out = out + "    )\n\n"
    out = out +
      "    fun applySliceJson(obj: JSONObject, current: \{svm.name}ViewModel): \{svm.name}ViewModel {\n"
    out = out +
      "      val vals = obj.optJSONObject(\"\\$values\") ?: return fromJson(obj)\n"
    out = out + "      return current.copy(\n"
    for f in svm.fields {
      if is_slot_patchable_type(schema, f.ty) {
        out = out +
          "        \{to_camel_case(f.name)} = \{kotlin_patch_extract_expr(schema, f)},\n"
      }
    }
    out = out + "      )\n    }\n  }\n}\n\n"
    if svm.triggers.length() > 0 {
      out = out + "sealed interface \{svm.name}Trigger {\n"
      out = out + "  fun toWireJson(): JSONObject\n\n"
      for tr in svm.triggers {
        let tclass = to_pascal_case(to_snake_case(tr.name))
        if tr.fields.length() == 0 {
          out = out + "  data object \{tclass} : \{svm.name}Trigger {\n"
          out = out +
            "    override fun toWireJson(): JSONObject = JSONObject().put(\"event\", \"\{tclass}\")\n"
          out = out + "  }\n"
        } else {
          let mut params = ""
          let mut puts = "JSONArray().put(\"\{tclass}\")"
          for i, f in tr.fields {
            let cname = to_camel_case(f.name)
            if i > 0 {
              params = params + ", "
            }
            params = params + "val \{cname}: \{kotlin_type(f.ty)}"
            let arg_expr = match f.ty {
              TNamed(n) if is_enum_name(schema, n) => "\{cname}.wire"
              _ => cname
            }
            puts = puts + ".put(\{arg_expr})"
          }
          out = out +
            "  data class \{tclass}(\{params}) : \{svm.name}Trigger {\n"
          out = out +
            "    override fun toWireJson(): JSONObject = JSONObject().put(\"event\", \{puts})\n"
          out = out + "  }\n"
        }
      }
      out = out + "}\n\n"
    }
  }
  out
}

///|
pub fn emit_slots_js(schema : AppSchema) -> String {
  let mut out = "// Generated by dengui codegen --slots from \{schema.name}. DO NOT EDIT.\n\n"
  for svm in schema.slot_view_models {
    let upper = to_snake_case(svm.name).to_upper()
    out = out + "export const \{upper}_SLOT_ID = \"\{svm.slot_id}\";\n"
    out = out + "export const \{upper}_SLICE_NAME = \"\{svm.slice}\";\n\n"
    out = out + "export const EMPTY_\{upper} = Object.freeze({\n"
    for f in svm.fields {
      out = out + "  \{f.name}: \{slot_js_default(schema, f.ty)},\n"
    }
    out = out + "});\n\n"
    out = out + "const \{upper}_PATCHABLE_KEYS = new Set([\n"
    for f in svm.fields {
      if is_slot_patchable_type(schema, f.ty) {
        out = out + "  \"\{f.name}\",\n"
      }
    }
    out = out + "]);\n\n"
    out = out + "export function apply\{svm.name}Slice(current, next) {\n"
    out = out + "  if (!next || typeof next !== \"object\") return current;\n"
    out = out + "  if (next.$values && typeof next.$values === \"object\") {\n"
    out = out + "    const merged = { ...current };\n"
    out = out + "    for (const [k, v] of Object.entries(next.$values)) {\n"
    out = out + "      if (\{upper}_PATCHABLE_KEYS.has(k)) merged[k] = v;\n"
    out = out + "    }\n"
    out = out + "    return merged;\n"
    out = out + "  }\n"
    out = out + "  return { ...EMPTY_\{upper}, ...next };\n"
    out = out + "}\n\n"
    if svm.triggers.length() > 0 {
      out = out +
        "export function create\{svm.name}Triggers(core) {\n  return {\n"
      for tr in svm.triggers {
        let method_name = "emit\{to_pascal_case(to_snake_case(tr.name))}"
        let wire_tag = to_pascal_case(to_snake_case(tr.name))
        if tr.fields.length() == 0 {
          out = out +
            "    \{method_name}() {\n      core.dispatch({ event: \"\{wire_tag}\" });\n    },\n"
        } else {
          let mut params = ""
          for i, f in tr.fields {
            if i > 0 {
              params = params + ", "
            }
            params = params + to_camel_case(f.name)
          }
          out = out +
            "    \{method_name}(\{params}) {\n      core.dispatch({ event: [\"\{wire_tag}\", \{params}] });\n    },\n"
        }
      }
      out = out + "  };\n}\n\n"
    }
  }
  out
}

///|
pub fn emit_slots_dts(schema : AppSchema) -> String {
  let mut out = "// Generated by dengui codegen --slots from \{schema.name}. DO NOT EDIT.\n\n"
  for e in schema.enums {
    let mut union = ""
    for i, c in e.cases {
      if i > 0 {
        union = union + " | "
      }
      union = union + "\"\{c}\""
    }
    out = out + "export type \{e.name} = \{union};\n\n"
  }
  for svm in schema.slot_view_models {
    let upper = to_snake_case(svm.name).to_upper()
    out = out + "export declare const \{upper}_SLOT_ID: \"\{svm.slot_id}\";\n"
    out = out +
      "export declare const \{upper}_SLICE_NAME: \"\{svm.slice}\";\n\n"
    out = out + "export interface \{svm.name}ViewModel {\n"
    for f in svm.fields {
      out = out + "  \{f.name}: \{ts_type(f.ty)};\n"
    }
    out = out + "}\n\n"
    out = out +
      "export declare const EMPTY_\{upper}: Readonly<\{svm.name}ViewModel>;\n"
    out = out +
      "export declare function apply\{svm.name}Slice(current: \{svm.name}ViewModel, next: unknown): \{svm.name}ViewModel;\n"
    if svm.triggers.length() > 0 {
      out = out + "export interface \{svm.name}Triggers {\n"
      for tr in svm.triggers {
        let method_name = "emit\{to_pascal_case(to_snake_case(tr.name))}"
        let mut params = ""
        for i, f in tr.fields {
          if i > 0 {
            params = params + ", "
          }
          params = params + "\{to_camel_case(f.name)}: \{ts_type(f.ty)}"
        }
        out = out + "  \{method_name}(\{params}): void;\n"
      }
      out = out + "}\n"
      out = out +
        "export declare function create\{svm.name}Triggers(core: { dispatch(ev: unknown): void }): \{svm.name}Triggers;\n\n"
    }
  }
  out
}
