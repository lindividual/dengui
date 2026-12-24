///|
fn is_enum_name(schema : AppSchema, name : String) -> Bool {
  for e in schema.enums {
    if e.name == name {
      return true
    }
  }
  false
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
fn kotlin_decode_array_elem_nonnull(
  schema : AppSchema,
  ty : FieldType,
  arr_expr : String,
  idx : String,
  depth : Int32,
) -> String {
  match ty {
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
    TArray(inner) => {
      let arr_var = "arr" + depth.to_string()
      let loop_expr = kotlin_decode_array_expr(schema, inner, arr_var, depth)
      "\{arr_expr}.optJSONArray(\{idx})?.let { \{arr_var} -> \{loop_expr} }"
    }
    TOptional(inner) =>
      kotlin_decode_array_elem_nonnull(schema, inner, arr_expr, idx, depth)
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
        "\{name}.fromWire(\{arr_expr}.optString(\{idx}, \"\")) ?: \{name}.entries.first()"
      } else {
        "\{name}.fromJson(\{arr_expr}.optJSONObject(\{idx}) ?: JSONObject())"
      }
    TOptional(opt_inner) => {
      let nonnull = kotlin_decode_array_elem_nonnull(
        schema,
        opt_inner,
        arr_expr,
        idx,
        depth + 1,
      )
      "if (\{arr_expr}.isNull(\{idx})) null else \{nonnull}"
    }
    TArray(sub_inner) => {
      let arr_var = "arr" + (depth + 1).to_string()
      let sub_loop = kotlin_decode_array_expr(
        schema,
        sub_inner,
        arr_var,
        depth + 1,
      )
      "(\{arr_expr}.optJSONArray(\{idx}) ?: JSONArray()).let { \{arr_var} -> \{sub_loop} }"
    }
  }
  "(0 until \{arr_expr}.length()).map { \{idx} -> \{elem} }"
}

///|
fn kotlin_decode_optional_field_expr(
  schema : AppSchema,
  inner : FieldType,
  key : String,
  depth : Int32,
) -> String {
  match inner {
    TString => "if (obj.isNull(\"\{key}\")) null else obj.optString(\"\{key}\")"
    TInt => "if (obj.isNull(\"\{key}\")) null else obj.optInt(\"\{key}\")"
    TDouble => "if (obj.isNull(\"\{key}\")) null else obj.optDouble(\"\{key}\")"
    TBool => "if (obj.isNull(\"\{key}\")) null else obj.optBoolean(\"\{key}\")"
    TNamed(name) =>
      if is_enum_name(schema, name) {
        "if (obj.isNull(\"\{key}\")) null else \{name}.fromWire(obj.optString(\"\{key}\"))"
      } else {
        "obj.optJSONObject(\"\{key}\")?.let { \{name}.fromJson(it) }"
      }
    TArray(sub_inner) => {
      let arr_var = if depth == 0 { "arr" } else { "arr" + depth.to_string() }
      let loop_expr = kotlin_decode_array_expr(
        schema, sub_inner, arr_var, depth,
      )
      "obj.optJSONArray(\"\{key}\")?.let { \{arr_var} -> \{loop_expr} }"
    }
    TOptional(sub_inner) =>
      kotlin_decode_optional_field_expr(schema, sub_inner, key, depth)
  }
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
    TOptional(inner) => kotlin_decode_optional_field_expr(schema, inner, key, 0)
    TArray(inner) => {
      let loop_expr = kotlin_decode_array_expr(schema, inner, "arr", 0)
      "(obj.optJSONArray(\"\{key}\") ?: JSONArray()).let { arr -> \{loop_expr} }"
    }
    TNamed(name) =>
      if is_enum_name(schema, name) {
        "\{name}.fromWire(obj.optString(\"\{key}\", \"\")) ?: \{name}.entries.first()"
      } else {
        "\{name}.fromJson(obj.optJSONObject(\"\{key}\") ?: JSONObject())"
      }
  }
}

///|
fn kotlin_encode_expr(
  schema : AppSchema,
  ty : FieldType,
  expr : String,
  depth : Int32,
) -> String {
  match ty {
    TString | TInt | TDouble | TBool => expr
    TNamed(name) =>
      if is_enum_name(schema, name) {
        "\{expr}.wireValue"
      } else {
        "\{expr}.toJson()"
      }
    TArray(inner) => {
      let item = if depth == 0 { "item" } else { "item" + depth.to_string() }
      let mapped = kotlin_encode_expr(schema, inner, item, depth + 1)
      if mapped == item {
        "JSONArray(\{expr})"
      } else {
        "JSONArray(\{expr}.map { \{item} -> \{mapped} })"
      }
    }
    TOptional(inner) => {
      let v = if depth == 0 { "v" } else { "v" + depth.to_string() }
      let inner_enc = kotlin_encode_expr(schema, inner, v, depth + 1)
      if inner_enc == v {
        "(\{expr} ?: JSONObject.NULL)"
      } else {
        "(\{expr}?.let { \{v} -> \{inner_enc} } ?: JSONObject.NULL)"
      }
    }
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
fn emit_kotlin_data_class(
  schema : AppSchema,
  name : String,
  fields : Array[FieldDef],
) -> String {
  let mut out = "data class \{name}(\n"
  for i, f in fields {
    let comma = if i + 1 < fields.length() { "," } else { "" }
    out = out + "  val \{to_camel_case(f.name)}: \{kotlin_type(f.ty)}\{comma}\n"
  }
  out = out + ") {\n"
  out = out + "  fun toJson(): JSONObject = JSONObject()\n"
  for f in fields {
    let val_expr = kotlin_encode_expr(schema, f.ty, to_camel_case(f.name), 0)
    out = out + "    .put(\"\{f.name}\", \{val_expr})\n"
  }
  out = out + "\n  companion object {\n"
  if fields.length() == 0 {
    out = out + "    val Empty: \{name} = \{name}()\n\n"
  } else {
    out = out + "    val Empty: \{name} = \{name}(\n"
    for i, f in fields {
      let comma = if i + 1 < fields.length() { "," } else { "" }
      let def_expr = kotlin_default_expr(schema, f.ty)
      out = out + "      \{to_camel_case(f.name)} = \{def_expr}\{comma}\n"
    }
    out = out + "    )\n\n"
  }
  out = out + "    fun fromJson(obj: JSONObject): \{name} = \{name}(\n"
  for i, f in fields {
    let comma = if i + 1 < fields.length() { "," } else { "" }
    let decode = kotlin_decode_field_expr(schema, f.ty, f.name)
    out = out + "      \{to_camel_case(f.name)} = \{decode}\{comma}\n"
  }
  out + "    )\n  }\n}\n"
}

///|
fn kotlin_enum_companion_name(case_names : Array[String]) -> String? {
  if !case_names.contains("Companion") {
    return None
  }
  let candidates = ["Wire", "Codec", "Factory", "DenguiCompanion"]
  for candidate in candidates {
    if !case_names.contains(candidate) {
      return Some(candidate)
    }
  }
  let mut suffix = 1
  while true {
    let candidate = "WireCodec" + suffix.to_string()
    if !case_names.contains(candidate) {
      return Some(candidate)
    }
    suffix = suffix + 1
  }
  None
}

///|
pub fn emit_kotlin(
  schema : AppSchema,
  package_name~ : String = "ai.dengui.generated",
) -> String {
  let mut out = "// Generated by dengui codegen from \{schema.name} schema.\n"
  out = out + "package \{package_name}\n\n"
  out = out + "import org.json.JSONArray\nimport org.json.JSONObject\n\n"
  for e in schema.enums {
    out = out + "enum class \{e.name}(val wireValue: String) {\n"
    let case_names : Array[String] = []
    for i, c in e.cases {
      let sep = if i + 1 < e.cases.length() { "," } else { ";" }
      let case_name = to_pascal_case(c)
      case_names.push(case_name)
      out = out + "  \{case_name}(\"\{c}\")\{sep}\n"
    }
    let comp_header = match kotlin_enum_companion_name(case_names) {
      Some(comp_name) => "  companion object \{comp_name} {\n"
      None => "  companion object {\n"
    }
    out = out +
      comp_header +
      "    fun fromWire(raw: String): \{e.name}? = entries.firstOrNull { it.wireValue == raw }\n  }\n}\n\n"
  }
  for s in schema.structs {
    out = out + emit_kotlin_data_class(schema, s.name, s.fields) + "\n"
  }
  out = out +
    emit_kotlin_data_class(schema, schema.name + "ViewModel", schema.view_model) +
    "\n"
  if schema.events.length() > 0 {
    let ev_iface = schema.name + "Event"
    out = out + "sealed interface \{ev_iface} {\n  fun toJson(): JSONObject\n\n"
    for ev in schema.events {
      let cname = to_pascal_case(ev.name)
      if ev.fields.length() == 0 {
        out = out +
          "  data object \{cname} : \{ev_iface} {\n    override fun toJson(): JSONObject = JSONObject().put(\"type\", \"\{ev.name}\")\n  }\n\n"
      } else {
        let params = ev.fields
          .map(fn(f) { "val \{to_camel_case(f.name)}: \{kotlin_type(f.ty)}" })
          .join(", ")
        out = out +
          "  data class \{cname}(\{params}) : \{ev_iface} {\n    override fun toJson(): JSONObject = JSONObject().put(\"type\", \"\{ev.name}\")\n"
        for f in ev.fields {
          let val_expr = kotlin_encode_expr(
            schema,
            f.ty,
            to_camel_case(f.name),
            0,
          )
          out = out + "      .put(\"\{f.name}\", \{val_expr})\n"
        }
        out = out + "  }\n\n"
      }
    }
    out = out + "}\n"
  }
  out
}

///|
pub fn emit_kotlin_compose(
  schema : AppSchema,
  package_name~ : String = "ai.dengui.generated",
) -> String {
  let vm_name = schema.name + "ViewModel"
  let slices_name = schema.name + "Slices"
  let struct_fields : Array[(FieldDef, String)] = []
  for f in schema.view_model {
    match f.ty {
      TNamed(tname) if !is_enum_name(schema, tname) =>
        struct_fields.push((f, tname))
      _ => ()
    }
  }
  let mut out = "// Generated by dengui codegen from \{schema.name} schema.\n"
  out = out + "package \{package_name}\n\n"
  out = out + "import ai.dengui.android.DengCore\n"
  out = out + "import androidx.compose.runtime.Composable\n"
  out = out + "import androidx.compose.runtime.Immutable\n"
  out = out + "import androidx.compose.runtime.collectAsState\n"
  out = out + "import androidx.compose.runtime.getValue\n"
  out = out + "import androidx.compose.runtime.remember\n\n"
  if struct_fields.length() == 0 {
    out = out + "@Immutable\nclass \{slices_name}\n\n"
    out = out +
      "@Composable\nfun remember\{slices_name}(core: DengCore<\{vm_name}>): \{slices_name} =\n  remember(core) { \{slices_name}() }\n"
    return out
  }
  out = out + "@Immutable\ndata class \{slices_name}(\n"
  for i, pair in struct_fields {
    let (f, tname) = pair
    let comma = if i + 1 < struct_fields.length() { "," } else { "" }
    out = out + "  val \{to_camel_case(f.name)}: \{tname}\{comma}\n"
  }
  out = out + ")\n\n"
  out = out +
    "@Composable\nfun remember\{slices_name}(core: DengCore<\{vm_name}>): \{slices_name} {\n"
  for pair in struct_fields {
    let (f, tname) = pair
    let prop = to_camel_case(f.name)
    out = out +
      "  val \{prop} by remember(core) { core.sliceFlow(\"\{f.name}\", \{tname}.Empty, \{tname}::fromJson) }.collectAsState()\n"
  }
  out = out + "  return \{slices_name}(\n"
  for i, pair in struct_fields {
    let (f, _) = pair
    let prop = to_camel_case(f.name)
    let comma = if i + 1 < struct_fields.length() { "," } else { "" }
    out = out + "    \{prop} = \{prop}\{comma}\n"
  }
  out = out + "  )\n}\n"
  out
}
