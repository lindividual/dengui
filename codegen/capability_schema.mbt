///|
/// Declarative cross-host Capability / Plugin schema model and JSON parser.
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
  match t {
    "string" | "int" | "bool" | "json" | "string_map" => true
    _ => false
  }
}

///|
fn parse_capability_params(
  raw : Json,
  context : String,
) -> Result[Array[CapabilityParamDef], String] {
  match raw {
    Array(arr) => {
      let out : Array[CapabilityParamDef] = []
      for item in arr {
        match item {
          Object(map) => {
            let name = match map.get("name") {
              Some(String(s)) if s != "" => s
              _ => return Err("\{context}: param missing non-empty 'name'")
            }
            let wire = match map.get("wire") {
              Some(String(s)) if s != "" => s
              None => name
              _ => return Err("\{context}.\{name}: invalid 'wire'")
            }
            let param_type = match map.get("type") {
              Some(String(s)) if is_valid_capability_param_type(s) => s
              _ =>
                return Err(
                  "\{context}.\{name}: unsupported 'type' (expected string|int|bool|json|string_map)",
                )
            }
            let required = match map.get("required") {
              None => true
              Some(True) => true
              Some(False) => false
              _ => return Err("\{context}.\{name}.required must be a boolean")
            }
            out.push({ name, wire, param_type, required })
          }
          _ => return Err("\{context}: param must be an object")
        }
      }
      Ok(out)
    }
    _ => Err("\{context}: 'params' must be an array")
  }
}

///|
fn parse_capability_method(
  raw : Json,
  plugin_name : String,
  seen_kinds : Map[String, Bool],
) -> Result[CapabilityMethodDef, String] {
  match raw {
    Object(map) => {
      let name = match map.get("name") {
        Some(String(s)) if s != "" => s
        _ => return Err("plugin \{plugin_name}: method missing non-empty 'name'")
      }
      let kind = match map.get("kind") {
        Some(String(s)) if s != "" => s
        _ =>
          return Err(
            "plugin \{plugin_name}.\{name}: method missing non-empty 'kind'",
          )
      }
      if seen_kinds.contains(kind) {
        return Err("duplicate capability kind: \{kind}")
      }
      seen_kinds[kind] = true
      let params = match map.get("params") {
        Some(p) =>
          match parse_capability_params(p, "\{plugin_name}.\{name}") {
            Ok(list) => list
            Err(e) => return Err(e)
          }
        None => []
      }
      Ok({ name, kind, params })
    }
    _ => Err("plugin \{plugin_name}: method must be an object")
  }
}

///|
fn parse_capability_plugin(
  raw : Json,
  seen_kinds : Map[String, Bool],
) -> Result[CapabilityPluginDef, String] {
  match raw {
    Object(map) => {
      let name = match map.get("name") {
        Some(String(s)) if s != "" => s
        _ => return Err("plugin missing non-empty 'name'")
      }
      let methods : Array[CapabilityMethodDef] = []
      match map.get("methods") {
        Some(Array(arr)) if arr.length() > 0 =>
          for m in arr {
            match parse_capability_method(m, name, seen_kinds) {
              Ok(md) => methods.push(md)
              Err(e) => return Err(e)
            }
          }
        _ => return Err("plugin \{name}: 'methods' must be a non-empty array")
      }
      Ok({ name, methods })
    }
    _ => Err("plugin entry must be an object")
  }
}

///|
fn parse_capability_stream(
  raw : Json,
  seen_kinds : Map[String, Bool],
) -> Result[CapabilityStreamDef, String] {
  match raw {
    Object(map) => {
      let name = match map.get("name") {
        Some(String(s)) if s != "" => s
        _ => return Err("stream missing non-empty 'name'")
      }
      let kind = match map.get("kind") {
        Some(String(s)) if s != "" => s
        _ => return Err("stream \{name}: missing non-empty 'kind'")
      }
      if seen_kinds.contains(kind) {
        return Err("duplicate capability kind: \{kind}")
      }
      seen_kinds[kind] = true
      let params = match map.get("params") {
        Some(p) =>
          match parse_capability_params(p, "stream.\{name}") {
            Ok(list) => list
            Err(e) => return Err(e)
          }
        None => []
      }
      Ok({ name, kind, params })
    }
    _ => Err("stream entry must be an object")
  }
}

///|
pub fn parse_capability_schema(
  json_text : String,
) -> Result[CapabilitySchema, String] {
  let root = @json.parse(json_text) catch {
    err => return Err("invalid JSON: \{err}")
  }
  match root {
    Object(map) => {
      let version = match map.get("version") {
        Some(v) =>
          match parse_exact_int(v, "version") {
            Ok(n) if n >= 1 => n
            Ok(_) => return Err("'version' must be >= 1")
            Err(e) => return Err(e)
          }
        None => return Err("missing 'version'")
      }
      let name = match map.get("name") {
        Some(String(s)) if s != "" => s
        _ => return Err("missing non-empty 'name'")
      }
      let error_codes = match map.get("error_codes") {
        Some(Array(arr)) =>
          match parse_non_empty_string_array(arr, "error_codes") {
            Ok(list) => list
            Err(e) => return Err(e)
          }
        Some(_) => return Err("'error_codes' must be an array")
        None => return Err("missing 'error_codes'")
      }
      let seen_kinds : Map[String, Bool] = Map([])
      let plugins : Array[CapabilityPluginDef] = []
      match map.get("plugins") {
        Some(Array(arr)) if arr.length() > 0 =>
          for item in arr {
            match parse_capability_plugin(item, seen_kinds) {
              Ok(p) => plugins.push(p)
              Err(e) => return Err(e)
            }
          }
        _ => return Err("'plugins' must be a non-empty array")
      }
      let streams : Array[CapabilityStreamDef] = []
      match map.get("streams") {
        Some(Array(arr)) =>
          for item in arr {
            match parse_capability_stream(item, seen_kinds) {
              Ok(s) => streams.push(s)
              Err(e) => return Err(e)
            }
          }
        None => ()
        _ => return Err("'streams' must be an array")
      }
      Ok({ version, name, error_codes, plugins, streams })
    }
    _ => Err("capability schema root must be a JSON object")
  }
}
