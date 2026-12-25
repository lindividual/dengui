///|
#derive(Eq, Debug)
pub(all) struct CapabilityParamDef {
  name : String
  wire : String
  param_type : String
  required : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct CapabilityMethodDef {
  name : String
  kind : String
  params : Array[CapabilityParamDef]
}

///|
#derive(Eq, Debug)
pub(all) struct CapabilityPluginDef {
  name : String
  methods : Array[CapabilityMethodDef]
}

///|
#derive(Eq, Debug)
pub(all) struct CapabilityStreamDef {
  name : String
  kind : String
  params : Array[CapabilityParamDef]
}

///|
#derive(Eq, Debug)
pub(all) struct CapabilitySchema {
  version : Int32
  name : String
  error_codes : Array[String]
  plugins : Array[CapabilityPluginDef]
  streams : Array[CapabilityStreamDef]
}

///|
fn is_valid_capability_param_type(t : String) -> Bool {
  t
  is ("string"
  | "int"
  | "double"
  | "bool"
  | "json"
  | "string_map"
  | "string_array")
}

///|
fn parse_capability_params_r(
  raw : Json,
  ctx : String,
) -> Array[CapabilityParamDef] raise SchemaErr {
  guard raw is Array(arr) else {
    raise SchemaErr("\{ctx}: 'params' must be an array")
  }
  let out : Array[CapabilityParamDef] = []
  for item in arr {
    let map = s_obj(item, "\{ctx}: param")
    let name = s_str(map, "name", "\{ctx}: param")
    let pctx = "\{ctx}.\{name}"
    let wire = s_opt_str(map, "wire", pctx).unwrap_or(name)
    let param_type = match map.get("type") {
      Some(String(s)) if is_valid_capability_param_type(s) => s
      _ =>
        raise SchemaErr(
          "\{pctx}: unsupported 'type' (expected string|int|double|bool|json|string_map|string_array)",
        )
    }
    let required = s_opt_bool(map, "required", pctx, default=true)
    out.push({ name, wire, param_type, required, })
  }
  out
}

///|
fn parse_cap_kind_and_params(
  raw : Json,
  ctx : String,
  seen_kinds : Map[String, Bool],
) -> (String, String, Array[CapabilityParamDef]) raise SchemaErr {
  let map = s_obj(raw, ctx)
  let name = s_str(map, "name", ctx)
  let kind = s_str(map, "kind", "\{ctx}.\{name}")
  if seen_kinds.contains(kind) {
    raise SchemaErr("duplicate capability kind: \{kind}")
  }
  seen_kinds[kind] = true
  let params = match map.get("params") {
    Some(p) => parse_capability_params_r(p, "\{ctx}.\{name}")
    None => []
  }
  (name, kind, params)
}

///|
pub fn parse_capability_schema(
  json_text : String,
) -> Result[CapabilitySchema, String] {
  run_schema(() => {
    let root = @json.parse(json_text) catch {
      err => raise SchemaErr("invalid JSON: \{err}")
    }
    let map = s_obj(root, "capability schema root")
    let version = s_req_int(map, "version", "capability schema")
    if version < 1 {
      raise SchemaErr("'version' must be >= 1")
    }
    let name = s_str(map, "name", "capability schema")
    let error_codes = match map.get("error_codes") {
      Some(Array(arr)) => s_non_empty_strs(arr, "error_codes")
      Some(_) => raise SchemaErr("'error_codes' must be an array")
      None => raise SchemaErr("missing 'error_codes'")
    }
    let seen_kinds : Map[String, Bool] = Map([])
    let plugins : Array[CapabilityPluginDef] = []
    match map.get("plugins") {
      Some(Array(arr)) if arr.length() > 0 =>
        for item in arr {
          let pm = s_obj(item, "plugin")
          let pname = s_str(pm, "name", "plugin")
          let methods : Array[CapabilityMethodDef] = []
          match pm.get("methods") {
            Some(Array(marr)) if marr.length() > 0 =>
              for m in marr {
                let (mname, kind, params) = parse_cap_kind_and_params(
                  m,
                  "plugin \{pname} method",
                  seen_kinds,
                )
                methods.push({ name: mname, kind, params, })
              }
            _ =>
              raise SchemaErr(
                "plugin \{pname}: 'methods' must be a non-empty array",
              )
          }
          plugins.push({ name: pname, methods, })
        }
      _ => raise SchemaErr("'plugins' must be a non-empty array")
    }
    let streams : Array[CapabilityStreamDef] = []
    match map.get("streams") {
      None => ()
      Some(Array(arr)) =>
        for item in arr {
          let (sname, kind, params) = parse_cap_kind_and_params(
            item, "stream", seen_kinds,
          )
          streams.push({ name: sname, kind, params, })
        }
      _ => raise SchemaErr("'streams' must be an array")
    }
    { version, name, error_codes, plugins, streams, }
  })
}
