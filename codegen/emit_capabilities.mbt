///|
fn capability_ident_camel(ident : String) -> String {
  to_camel_case(to_snake_case(ident))
}

///|
fn capability_kind_camel(kind : String) -> String {
  to_camel_case(kind.replace(old=".", new="_"))
}

///|
fn capability_kind_upper_snake(kind : String) -> String {
  kind.replace(old=".", new="_").replace(old="-", new="_").to_upper()
}

///|
fn capability_swift_type(p : CapabilityParamDef) -> String {
  let base = match p.param_type {
    "string" => "String"
    "int" => "Int"
    "double" => "Double"
    "bool" => "Bool"
    "string_map" => "[String: String]"
    "string_array" => "[String]"
    _ => "JSONValue"
  }
  if p.required {
    base
  } else {
    "\{base}?"
  }
}

///|
fn capability_kotlin_type(p : CapabilityParamDef) -> String {
  let base = match p.param_type {
    "string" => "String"
    "int" => "Int"
    "double" => "Double"
    "bool" => "Boolean"
    "string_map" => "Map<String, String>"
    "string_array" => "List<String>"
    _ => "Any?"
  }
  if p.required || base.has_suffix("?") {
    base
  } else {
    "\{base}?"
  }
}

///|
fn capability_ts_type(p : CapabilityParamDef) -> String {
  match p.param_type {
    "string" => "string"
    "int" | "double" => "number"
    "bool" => "boolean"
    "string_map" => "Record<string, string>"
    "string_array" => "string[]"
    _ => "unknown"
  }
}

///|
fn capability_mbt_type(p : CapabilityParamDef) -> String {
  match p.param_type {
    "string" => "String"
    "int" => "Int32"
    "double" => "Double"
    "bool" => "Bool"
    "string_map" => "Map[String, String]"
    "string_array" => "Array[String]"
    _ => "Json"
  }
}

///|
fn capability_swift_decode_stmt(
  p : CapabilityParamDef,
  pname : String,
) -> String {
  let wire = p.wire
  match (p.param_type, p.required) {
    ("string", true) =>
      "      guard let \{pname} = payload[\"\{wire}\"]?.stringValue, !\{pname}.isEmpty else {\n        return HostCapabilities.error(code: .invalidInput, message: \"missing \{wire}\")\n      }\n"
    ("string", false) =>
      "      let \{pname} = payload[\"\{wire}\"]?.stringValue\n"
    ("int", true) =>
      "      guard let \{pname} = payload[\"\{wire}\"]?.doubleValue.map({ Int($0) }) else {\n        return HostCapabilities.error(code: .invalidInput, message: \"missing \{wire}\")\n      }\n"
    ("int", false) =>
      "      let \{pname} = payload[\"\{wire}\"]?.doubleValue.map({ Int($0) })\n"
    ("double", true) =>
      "      guard let \{pname} = payload[\"\{wire}\"]?.doubleValue, \{pname}.isFinite else {\n        return HostCapabilities.error(code: .invalidInput, message: \"missing \{wire}\")\n      }\n"
    ("double", false) =>
      "      let \{pname} = payload[\"\{wire}\"]?.doubleValue.flatMap({ $0.isFinite ? $0 : nil })\n"
    ("bool", true) =>
      "      guard let \{pname} = payload[\"\{wire}\"]?.boolValue else {\n        return HostCapabilities.error(code: .invalidInput, message: \"missing \{wire}\")\n      }\n"
    ("bool", false) => "      let \{pname} = payload[\"\{wire}\"]?.boolValue\n"
    ("string_map", true) =>
      "      guard let \{pname}Raw = payload[\"\{wire}\"]?.objectValue else {\n        return HostCapabilities.error(code: .invalidInput, message: \"missing \{wire}\")\n      }\n      let \{pname} = \{pname}Raw.compactMapValues { $0.stringValue }\n"
    ("string_map", false) =>
      "      let \{pname} = payload[\"\{wire}\"]?.objectValue?.compactMapValues { $0.stringValue }\n"
    ("string_array", true) =>
      "      guard let \{pname}Raw = payload[\"\{wire}\"]?.arrayValue else {\n        return HostCapabilities.error(code: .invalidInput, message: \"missing \{wire}\")\n      }\n      let \{pname} = \{pname}Raw.compactMap { $0.stringValue }\n"
    ("string_array", false) =>
      "      let \{pname} = payload[\"\{wire}\"]?.arrayValue?.compactMap { $0.stringValue }\n"
    (_, true) =>
      "      guard let \{pname} = payload[\"\{wire}\"] else {\n        return HostCapabilities.error(code: .invalidInput, message: \"missing \{wire}\")\n      }\n"
    (_, false) => "      let \{pname} = payload[\"\{wire}\"]\n"
  }
}

///|
fn capability_kotlin_decode_stmt(
  p : CapabilityParamDef,
  pname : String,
) -> String {
  let wire = p.wire
  match (p.param_type, p.required) {
    ("string", true) =>
      "      val \{pname} = payload.optString(\"\{wire}\", \"\")\n      if (\{pname}.isEmpty()) return@register HostCapabilitiesEnvelope.error(DengCapabilityErrorCode.InvalidInput, \"missing \{wire}\")\n"
    ("string", false) =>
      "      val \{pname} = if (payload.has(\"\{wire}\") && !payload.isNull(\"\{wire}\")) payload.optString(\"\{wire}\") else null\n"
    ("int", true) =>
      "      if (!payload.has(\"\{wire}\") || payload.isNull(\"\{wire}\")) return@register HostCapabilitiesEnvelope.error(DengCapabilityErrorCode.InvalidInput, \"missing \{wire}\")\n      val \{pname} = payload.optInt(\"\{wire}\")\n"
    ("int", false) =>
      "      val \{pname} = if (payload.has(\"\{wire}\") && !payload.isNull(\"\{wire}\")) payload.optInt(\"\{wire}\") else null\n"
    ("double", true) =>
      "      if (!payload.has(\"\{wire}\") || payload.isNull(\"\{wire}\")) return@register HostCapabilitiesEnvelope.error(DengCapabilityErrorCode.InvalidInput, \"missing \{wire}\")\n      val \{pname} = payload.optDouble(\"\{wire}\")\n"
    ("double", false) =>
      "      val \{pname} = if (payload.has(\"\{wire}\") && !payload.isNull(\"\{wire}\")) payload.optDouble(\"\{wire}\") else null\n"
    ("bool", true) =>
      "      if (!payload.has(\"\{wire}\") || payload.isNull(\"\{wire}\")) return@register HostCapabilitiesEnvelope.error(DengCapabilityErrorCode.InvalidInput, \"missing \{wire}\")\n      val \{pname} = payload.optBoolean(\"\{wire}\")\n"
    ("bool", false) =>
      "      val \{pname} = if (payload.has(\"\{wire}\") && !payload.isNull(\"\{wire}\")) payload.optBoolean(\"\{wire}\") else null\n"
    ("string_map", true) =>
      "      val \{pname}Obj = payload.optJSONObject(\"\{wire}\") ?: return@register HostCapabilitiesEnvelope.error(DengCapabilityErrorCode.InvalidInput, \"missing \{wire}\")\n      val \{pname} = buildMap { val keys = \{pname}Obj.keys(); while (keys.hasNext()) { val k = keys.next(); put(k, \{pname}Obj.optString(k, \"\")) } }\n"
    ("string_map", false) =>
      "      val \{pname} = payload.optJSONObject(\"\{wire}\")?.let { obj -> buildMap { val keys = obj.keys(); while (keys.hasNext()) { val k = keys.next(); put(k, obj.optString(k, \"\")) } } }\n"
    ("string_array", true) =>
      "      val \{pname}Arr = payload.optJSONArray(\"\{wire}\") ?: return@register HostCapabilitiesEnvelope.error(DengCapabilityErrorCode.InvalidInput, \"missing \{wire}\")\n      val \{pname} = List(\{pname}Arr.length()) { i -> \{pname}Arr.optString(i, \"\") }\n"
    ("string_array", false) =>
      "      val \{pname} = payload.optJSONArray(\"\{wire}\")?.let { arr -> List(arr.length()) { i -> arr.optString(i, \"\") } }\n"
    (_, true) =>
      "      if (!payload.has(\"\{wire}\")) return@register HostCapabilitiesEnvelope.error(DengCapabilityErrorCode.InvalidInput, \"missing \{wire}\")\n      val \{pname}: Any? = if (payload.isNull(\"\{wire}\")) null else payload.get(\"\{wire}\")\n"
    (_, false) =>
      "      val \{pname}: Any? = if (payload.has(\"\{wire}\") && !payload.isNull(\"\{wire}\")) payload.get(\"\{wire}\") else null\n"
  }
}

///|
pub fn emit_capabilities_swift(schema : CapabilitySchema) -> String {
  let mut out = "// Generated by dengui codegen --capabilities from \{schema.name} v\{schema.version}. DO NOT EDIT.\n"
  out = out + "import Foundation\n\n"
  out = out + "enum DengCapabilityErrorCode: String, CaseIterable, Sendable {\n"
  for code in schema.error_codes {
    let ident = swift_escape_case_ident(to_camel_case(code))
    out = out + "  case \{ident} = \"\{code}\"\n"
  }
  out = out + "}\n\n"
  out = out + "enum DengCapabilityKinds {\n"
  for plugin in schema.plugins {
    for m in plugin.methods {
      let ident = swift_escape_case_ident(capability_kind_camel(m.kind))
      out = out + "  static let \{ident} = \"\{m.kind}\"\n"
    }
  }
  for s in schema.streams {
    let ident = swift_escape_case_ident(capability_kind_camel(s.kind))
    out = out + "  static let \{ident} = \"\{s.kind}\"\n"
  }
  out = out + "}\n"
  for plugin in schema.plugins {
    out = out + "\nprotocol Deng\{plugin.name}: Sendable {\n"
    for m in plugin.methods {
      let mut params_str = ""
      for i, p in m.params {
        if i > 0 {
          params_str = params_str + ", "
        }
        let pname = swift_escape_case_ident(capability_ident_camel(p.name))
        params_str = params_str + "\{pname}: \{capability_swift_type(p)}"
      }
      let mname = swift_escape_case_ident(capability_ident_camel(m.name))
      out = out + "  func \{mname}(\{params_str}) async -> JSONValue\n"
    }
    out = out + "}\n"
  }
  out = out + "\nenum DengCapabilityRegistrar {\n"
  for plugin in schema.plugins {
    out = out +
      "  static func register\{plugin.name}(on runtime: EffectRuntime, plugin: (any Deng\{plugin.name})?) {\n"
    for m in plugin.methods {
      let kind_ident = swift_escape_case_ident(capability_kind_camel(m.kind))
      let mname = swift_escape_case_ident(capability_ident_camel(m.name))
      out = out +
        "    runtime.register(kind: DengCapabilityKinds.\{kind_ident}, supported: plugin != nil) { payload in\n"
      out = out + "      guard let plugin else {\n"
      out = out +
        "        return HostCapabilities.unsupported(DengCapabilityKinds.\{kind_ident})\n"
      out = out + "      }\n"
      let mut call_args = ""
      for i, p in m.params {
        let pname = swift_escape_case_ident(capability_ident_camel(p.name))
        out = out + capability_swift_decode_stmt(p, pname)
        if i > 0 {
          call_args = call_args + ", "
        }
        call_args = call_args + "\{pname}: \{pname}"
      }
      if m.params.is_empty() {
        out = out + "      _ = payload\n"
      }
      out = out + "      return await plugin.\{mname}(\{call_args})\n"
      out = out + "    }\n"
    }
    out = out + "  }\n"
  }
  out = out + "}\n"
  out
}

///|
pub fn emit_capabilities_kotlin(
  schema : CapabilitySchema,
  package_name~ : String = "ai.dengui.android",
) -> String {
  let mut out = "// Generated by dengui codegen --capabilities from \{schema.name} v\{schema.version}. DO NOT EDIT.\n"
  out = out + "package \{package_name}\n\n"
  out = out + "import org.json.JSONObject\n\n"
  out = out + "enum class DengCapabilityErrorCode(val wire: String) {\n"
  for i, code in schema.error_codes {
    let sep = if i + 1 < schema.error_codes.length() { "," } else { ";" }
    out = out + "  \{to_pascal_case(code)}(\"\{code}\")\{sep}\n"
  }
  out = out + "\n  companion object {\n"
  out = out +
    "    fun fromWire(wire: String): DengCapabilityErrorCode =\n      entries.firstOrNull { it.wire == wire } ?: IoError\n"
  out = out + "  }\n}\n\n"
  out = out + "object DengCapabilityKinds {\n"
  for plugin in schema.plugins {
    for m in plugin.methods {
      let ident = capability_kind_upper_snake(m.kind)
      out = out + "  const val \{ident} = \"\{m.kind}\"\n"
    }
  }
  for s in schema.streams {
    let ident = capability_kind_upper_snake(s.kind)
    out = out + "  const val \{ident} = \"\{s.kind}\"\n"
  }
  out = out + "}\n"
  for plugin in schema.plugins {
    out = out + "\ninterface Deng\{plugin.name} {\n"
    for m in plugin.methods {
      let mut params_str = ""
      for i, p in m.params {
        if i > 0 {
          params_str = params_str + ", "
        }
        let pname = capability_ident_camel(p.name)
        let opt_default = if p.required { "" } else { " = null" }
        params_str = params_str +
          "\{pname}: \{capability_kotlin_type(p)}\{opt_default}"
      }
      let mname = capability_ident_camel(m.name)
      out = out + "  suspend fun \{mname}(\{params_str}): JSONObject\n"
    }
    out = out + "}\n"
  }
  out = out + "\nprivate object HostCapabilitiesEnvelope {\n"
  out = out +
    "  fun error(code: DengCapabilityErrorCode, message: String, retryable: Boolean = false): JSONObject =\n"
  out = out + "    JSONObject()\n"
  out = out + "      .put(\"ok\", false)\n"
  out = out +
    "      .put(\"error\", JSONObject().put(\"code\", code.wire).put(\"message\", message).put(\"retryable\", retryable))\n"
  out = out + "}\n"
  out = out + "\nobject DengCapabilityRegistrar {\n"
  for plugin in schema.plugins {
    out = out +
      "  fun register\{plugin.name}(runtime: EffectRuntime, plugin: Deng\{plugin.name}?) {\n"
    for m in plugin.methods {
      let kind_ident = capability_kind_upper_snake(m.kind)
      let mname = capability_ident_camel(m.name)
      out = out +
        "    runtime.register(DengCapabilityKinds.\{kind_ident}, supported = plugin != null) { payload ->\n"
      out = out +
        "      if (plugin == null) return@register HostCapabilitiesEnvelope.error(DengCapabilityErrorCode.Unsupported, \"capability not registered: ${DengCapabilityKinds.\{kind_ident}}\")\n"
      let mut call_args = ""
      for i, p in m.params {
        let pname = capability_ident_camel(p.name)
        out = out + capability_kotlin_decode_stmt(p, pname)
        if i > 0 {
          call_args = call_args + ", "
        }
        call_args = call_args + pname
      }
      out = out + "      plugin.\{mname}(\{call_args})\n"
      out = out + "    }\n"
    }
    out = out + "  }\n"
  }
  out = out + "}\n"
  out
}

///|
pub fn emit_capabilities_ts(schema : CapabilitySchema) -> String {
  let mut out = "// Generated by dengui codegen --capabilities from \{schema.name} v\{schema.version}. DO NOT EDIT.\n\n"
  out = out + "export const DENG_CAPABILITY_ERROR_CODES = [\n"
  for code in schema.error_codes {
    out = out + "  \"\{code}\",\n"
  }
  out = out + "] as const;\n\n"
  out = out +
    "export type DengCapabilityErrorCode = (typeof DENG_CAPABILITY_ERROR_CODES)[number];\n\n"
  out = out + "export interface DengCapabilityError {\n"
  out = out + "  code: DengCapabilityErrorCode;\n"
  out = out + "  message: string;\n"
  out = out + "  retryable: boolean;\n"
  out = out + "}\n\n"
  out = out + "export type DengCapabilityEnvelope<T = unknown> =\n"
  out = out + "  | { ok: true; value: T }\n"
  out = out + "  | { ok: false; error: DengCapabilityError };\n\n"
  out = out + "export const DENG_CAPABILITY_KINDS = {\n"
  for plugin in schema.plugins {
    for m in plugin.methods {
      let ident = capability_kind_upper_snake(m.kind)
      out = out + "  \{ident}: \"\{m.kind}\",\n"
    }
  }
  for s in schema.streams {
    let ident = capability_kind_upper_snake(s.kind)
    out = out + "  \{ident}: \"\{s.kind}\",\n"
  }
  out = out + "} as const;\n\n"
  out = out +
    "export type DengCapabilityKind = (typeof DENG_CAPABILITY_KINDS)[keyof typeof DENG_CAPABILITY_KINDS];\n"
  for plugin in schema.plugins {
    out = out + "\nexport interface Deng\{plugin.name} {\n"
    for m in plugin.methods {
      let mut params_str = ""
      for i, p in m.params {
        if i > 0 {
          params_str = params_str + ", "
        }
        let pname = capability_ident_camel(p.name)
        let q = if p.required { "" } else { "?" }
        params_str = params_str + "\{pname}\{q}: \{capability_ts_type(p)}"
      }
      let mname = capability_ident_camel(m.name)
      out = out +
        "  \{mname}(\{params_str}): Promise<DengCapabilityEnvelope>;\n"
    }
    out = out + "}\n"
  }
  out = out + "\nexport interface DengCapabilityPluginRegistry {\n"
  for plugin in schema.plugins {
    out = out + "  \{plugin.name}?: Deng\{plugin.name};\n"
  }
  out = out + "}\n"
  out
}

///|
fn capability_mbt_payload_expr(
  p : CapabilityParamDef,
  pname : String,
) -> String {
  match p.param_type {
    "string" => "Json::string(\{pname})"
    "int" => "Json::number(\{pname}.to_double())"
    "double" => "Json::number(\{pname})"
    "bool" => "Json::boolean(\{pname})"
    "string_map" => "Json::object(\{pname}.map(fn(_, v) { Json::string(v) }))"
    "string_array" => "Json::array(\{pname}.map(Json::string))"
    _ => pname
  }
}

///|
fn capability_mbt_encode_block(params : Array[CapabilityParamDef]) -> String {
  if params.is_empty() {
    return "  let payload = Json::empty_object()\n"
  }
  let mut out = "  let payload : Map[String, Json] = Map([])\n"
  for p in params {
    let pname = to_snake_case(p.name)
    if p.required {
      out = out +
        "  payload[\"\{p.wire}\"] = \{capability_mbt_payload_expr(p, pname)}\n"
    } else {
      let expr = capability_mbt_payload_expr(p, "v")
      out = out + "  if \{pname} is Some(v) {\n"
      out = out + "    payload[\"\{p.wire}\"] = \{expr}\n"
      out = out + "  }\n"
    }
  }
  out = out + "  let payload = Json::object(payload)\n"
  out
}

///|
fn capability_mbt_params_sig(params : Array[CapabilityParamDef]) -> String {
  let mut out = ""
  for p in params {
    let pname = to_snake_case(p.name)
    let ty = capability_mbt_type(p)
    if p.required {
      out = out + "  \{pname} : \{ty},\n"
    } else {
      out = out + "  \{pname}? : \{ty},\n"
    }
  }
  out
}

///|
pub fn emit_capabilities_moonbit(schema : CapabilitySchema) -> String {
  let mut out = "// Generated by dengui codegen --capabilities from \{schema.name} v\{schema.version}. DO NOT EDIT.\n\n"
  for plugin in schema.plugins {
    for m in plugin.methods {
      let const_name = "cap_" +
        m.kind.replace(old=".", new="_").replace(old="-", new="_")
      out = out + "///|\npub let \{const_name} : String = \"\{m.kind}\"\n\n"
    }
  }
  for s in schema.streams {
    let const_name = "cap_" +
      s.kind.replace(old=".", new="_").replace(old="-", new="_")
    out = out + "///|\npub let \{const_name} : String = \"\{s.kind}\"\n\n"
  }
  for plugin in schema.plugins {
    let plugin_snake = to_snake_case(plugin.name)
    for m in plugin.methods {
      let method_snake = to_snake_case(m.name)
      let fn_name = "effect_\{plugin_snake}_\{method_snake}"
      out = out + "///|\npub fn[Event] \{fn_name}(\n"
      out = out + capability_mbt_params_sig(m.params)
      out = out +
        "  on_result : (Result[Json, @core.CapabilityError]) -> Event?,\n) -> @core.Effect[Event] {\n"
      out = out + capability_mbt_encode_block(m.params)
      out = out +
        "  @core.effect_capability(\"\{m.kind}\", payload, on_result)\n}\n\n"
    }
  }
  for s in schema.streams {
    let stream_snake = to_snake_case(s.name)
    let fn_name = "sub_\{stream_snake}"
    out = out + "///|\npub fn[Event] \{fn_name}(\n  key : String,\n"
    out = out + capability_mbt_params_sig(s.params)
    out = out +
      "  on_event : (Result[Json, @core.CapabilityError]) -> Event?,\n) -> @core.Sub[Event] {\n"
    out = out + capability_mbt_encode_block(s.params)
    out = out +
      "  @core.sub_capability(key, \"\{s.kind}\", payload, on_event)\n}\n\n"
  }
  out
}
