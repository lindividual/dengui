///|
/// Declarative cross-host Semantic UI protocol schema model and JSON parser.
#derive(Eq, Debug)
pub(all) struct ProtocolEnumDef {
  name : String
  cases : Array[String]
  fallback : String?
  swift_public : Bool
  swift_hashable : Bool
  kotlin_error : String?
}

///|
#derive(Eq, Debug)
pub(all) struct ProtocolIconSpec {
  builtin : Array[String]
  svg_max_length : Int32
  asset_max_length : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct ProtocolDateSpec {
  min_year : Int32
  max_year : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct ProtocolPatchField {
  suffix : String
  target : String
  transform : String
}

///|
#derive(Eq, Debug)
pub(all) struct ProtocolPatchObjectField {
  source : String
  target : String
  transform : String
}

///|
#derive(Eq, Debug)
pub(all) struct ProtocolPatchItem {
  kinds : Array[String]
  fields : Array[ProtocolPatchField]
  object_fields : Array[ProtocolPatchObjectField]
}

///|
#derive(Eq, Debug)
pub(all) struct ProtocolValuesPatchSpec {
  screen_title_key : String
  items : Array[ProtocolPatchItem]
}

///|
#derive(Eq, Debug)
pub(all) struct ProtocolDtoField {
  name : String
  wire : String
  field_type : String
  default_value : Json?
  exact_int : Bool
  min_int : Int32?
  max_int : Int32?
  slot_id : Bool
  single_line : Bool
  non_empty : Bool
  swift_optional : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct ProtocolDtoDef {
  name : String
  fields : Array[ProtocolDtoField]
  kotlin_immutable : Bool
  kotlin_nullable_from_json : Bool
  swift_hashable : Bool
  swift_custom_init : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct ProtocolSchema {
  version : Int32
  name : String
  enums : Array[ProtocolEnumDef]
  icons : ProtocolIconSpec
  date_validation : ProtocolDateSpec
  values_patch : ProtocolValuesPatchSpec
  dtos : Array[ProtocolDtoDef]
}

///|
fn parse_exact_int(val : Json, context : String) -> Result[Int32, String] {
  match val {
    Number(n, ..) => {
      let i = n.to_int()
      if i.to_double() == n {
        Ok(i)
      } else {
        Err("\{context} must be an integer")
      }
    }
    _ => Err("\{context} must be an integer")
  }
}

///|
fn parse_non_empty_string_array(
  arr : Array[Json],
  context : String,
) -> Result[Array[String], String] {
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  for item in arr {
    guard item is String(s) && s != "" else {
      return Err("\{context} entries must be non-empty strings")
    }
    if seen.contains(s) {
      return Err("\{context} contains duplicate entry '\{s}'")
    }
    seen[s] = true
    out.push(s)
  }
  if out.length() == 0 {
    return Err("\{context} must not be empty")
  }
  Ok(out)
}

///|
fn is_valid_field_transform(t : String) -> Bool {
  match t {
    "raw" | "compact_text" | "compact_opt_text" | "opt_string" | "bool" => true
    _ => false
  }
}

///|
fn is_valid_object_field_transform(t : String) -> Bool {
  match t {
    "raw" | "compact_text" | "compact_opt_text" => true
    _ => false
  }
}

///|
fn parse_optional_bool(
  obj : Map[String, Json],
  key : String,
  context : String,
) -> Result[Bool, String] {
  match obj.get(key) {
    None => Ok(false)
    Some(True) => Ok(true)
    Some(False) => Ok(false)
    _ => Err("\{context}.\{key} must be a boolean")
  }
}

///|
fn parse_optional_string(
  obj : Map[String, Json],
  key : String,
  context : String,
) -> Result[String?, String] {
  match obj.get(key) {
    None | Some(Null) => Ok(None)
    Some(String(s)) if s != "" => Ok(Some(s))
    _ => Err("\{context}.\{key} must be a non-empty string")
  }
}

///|
fn parse_protocol_enum(item : Json) -> Result[ProtocolEnumDef, String] {
  guard item is Object(eobj) else { return Err("protocol enum must be an object") }
  let name = match eobj.get("name") {
    Some(String(s)) if s != "" => s
    _ => return Err("protocol enum missing name")
  }
  guard eobj.get("cases") is Some(Array(carr)) else {
    return Err("protocol enum \{name} missing cases")
  }
  let cases = match parse_non_empty_string_array(carr, "enum \{name}.cases") {
    Ok(cs) => cs
    Err(e) => return Err(e)
  }
  let seen_pascal : Map[String, Bool] = Map([])
  for c in cases {
    let p = to_pascal_case(c)
    if p == "" {
      return Err("protocol enum \{name} case '\{c}' has empty identifier")
    }
    if seen_pascal.contains(p) {
      return Err("protocol enum \{name} has colliding identifier '\{p}'")
    }
    seen_pascal[p] = true
  }
  let fallback = match parse_optional_string(eobj, "fallback", "enum \{name}") {
    Ok(fb) => fb
    Err(e) => return Err(e)
  }
  if fallback is Some(fb) && !cases.contains(fb) {
    return Err("protocol enum \{name} fallback '\{fb}' is not in cases")
  }
  let swift_public = match parse_optional_bool(eobj, "swift_public", "enum \{name}") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let swift_hashable = match parse_optional_bool(eobj, "swift_hashable", "enum \{name}") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let kotlin_error = match parse_optional_string(eobj, "kotlin_error", "enum \{name}") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({ name, cases, fallback, swift_public, swift_hashable, kotlin_error })
}

///|
fn parse_protocol_icons(val : Json) -> Result[ProtocolIconSpec, String] {
  guard val is Object(obj) else { return Err("icons must be an object") }
  guard obj.get("builtin") is Some(Array(barr)) else {
    return Err("icons missing builtin array")
  }
  let builtin = match parse_non_empty_string_array(barr, "icons.builtin") {
    Ok(bs) => bs
    Err(e) => return Err(e)
  }
  let svg_max_length = match obj.get("svg_max_length") {
    Some(v) =>
      match parse_exact_int(v, "icons.svg_max_length") {
        Ok(n) if n > 0 => n
        Ok(_) => return Err("icons.svg_max_length must be > 0")
        Err(e) => return Err(e)
      }
    None => return Err("icons missing svg_max_length")
  }
  let asset_max_length = match obj.get("asset_max_length") {
    Some(v) =>
      match parse_exact_int(v, "icons.asset_max_length") {
        Ok(n) if n > 0 => n
        Ok(_) => return Err("icons.asset_max_length must be > 0")
        Err(e) => return Err(e)
      }
    None => return Err("icons missing asset_max_length")
  }
  Ok({ builtin, svg_max_length, asset_max_length })
}

///|
fn parse_protocol_date_spec(val : Json) -> Result[ProtocolDateSpec, String] {
  guard val is Object(obj) else {
    return Err("date_validation must be an object")
  }
  let min_year = match obj.get("min_year") {
    Some(v) =>
      match parse_exact_int(v, "date_validation.min_year") {
        Ok(n) => n
        Err(e) => return Err(e)
      }
    None => return Err("date_validation missing min_year")
  }
  let max_year = match obj.get("max_year") {
    Some(v) =>
      match parse_exact_int(v, "date_validation.max_year") {
        Ok(n) => n
        Err(e) => return Err(e)
      }
    None => return Err("date_validation missing max_year")
  }
  if min_year < 1 || min_year > max_year || max_year > 9999 {
    return Err("date_validation requires 1 <= min_year <= max_year <= 9999")
  }
  Ok({ min_year, max_year })
}

///|
fn parse_protocol_patch_item(item : Json) -> Result[ProtocolPatchItem, String] {
  guard item is Object(obj) else {
    return Err("values_patch.items entry must be an object")
  }
  guard obj.get("kinds") is Some(Array(karr)) else {
    return Err("values_patch item missing kinds array")
  }
  let kinds = match parse_non_empty_string_array(karr, "values_patch.item.kinds") {
    Ok(ks) => ks
    Err(e) => return Err(e)
  }
  let fields : Array[ProtocolPatchField] = []
  match obj.get("fields") {
    None => ()
    Some(Array(farr)) =>
      for f in farr {
        guard f is Object(fobj) else {
          return Err("values_patch field must be an object")
        }
        let suffix = match fobj.get("suffix") {
          Some(String(s)) => s
          _ => return Err("values_patch field missing suffix string")
        }
        let target = match fobj.get("target") {
          Some(String(s)) if s != "" => s
          _ => return Err("values_patch field missing target")
        }
        let transform = match fobj.get("transform") {
          Some(String(s)) if is_valid_field_transform(s) => s
          Some(String(s)) =>
            return Err("invalid values_patch field transform '\{s}'")
          _ => return Err("values_patch field missing transform")
        }
        fields.push({ suffix, target, transform })
      }
    _ => return Err("values_patch.item.fields must be an array")
  }
  let object_fields : Array[ProtocolPatchObjectField] = []
  match obj.get("object_fields") {
    None => ()
    Some(Array(oarr)) =>
      for of in oarr {
        guard of is Object(ofobj) else {
          return Err("values_patch object_field must be an object")
        }
        let source = match ofobj.get("source") {
          Some(String(s)) if s != "" => s
          _ => return Err("values_patch object_field missing source")
        }
        let target = match ofobj.get("target") {
          Some(String(s)) if s != "" => s
          _ => return Err("values_patch object_field missing target")
        }
        let transform = match ofobj.get("transform") {
          Some(String(s)) if is_valid_object_field_transform(s) => s
          Some(String(s)) =>
            return Err("invalid values_patch object_field transform '\{s}'")
          _ => return Err("values_patch object_field missing transform")
        }
        object_fields.push({ source, target, transform })
      }
    _ => return Err("values_patch.item.object_fields must be an array")
  }
  if fields.length() == 0 && object_fields.length() == 0 {
    return Err("values_patch item must define fields or object_fields")
  }
  Ok({ kinds, fields, object_fields })
}

///|
fn parse_protocol_values_patch(
  val : Json,
) -> Result[ProtocolValuesPatchSpec, String] {
  guard val is Object(obj) else {
    return Err("values_patch must be an object")
  }
  let screen_title_key = match obj.get("screen_title_key") {
    Some(String(s)) if s != "" => s
    _ => return Err("values_patch missing screen_title_key")
  }
  guard obj.get("items") is Some(Array(iarr)) else {
    return Err("values_patch missing items array")
  }
  let items : Array[ProtocolPatchItem] = []
  for item in iarr {
    match parse_protocol_patch_item(item) {
      Ok(pi) => items.push(pi)
      Err(e) => return Err(e)
    }
  }
  if items.length() == 0 {
    return Err("values_patch.items must not be empty")
  }
  Ok({ screen_title_key, items })
}

///|
pub fn parse_protocol_schema(json_text : String) -> Result[ProtocolSchema, String] {
  let parsed = @json.parse(json_text) catch {
    err => return Err("invalid protocol schema JSON: \{err}")
  }
  guard parsed is Object(root) else {
    return Err("protocol schema root must be a JSON object")
  }
  let version = match root.get("version") {
    Some(v) =>
      match parse_exact_int(v, "version") {
        Ok(n) if n > 0 => n
        Ok(_) => return Err("version must be > 0")
        Err(e) => return Err(e)
      }
    None => return Err("protocol schema missing version")
  }
  let name = match root.get("name") {
    Some(String(s)) if s != "" => s
    _ => return Err("protocol schema missing name")
  }
  let enums : Array[ProtocolEnumDef] = []
  let seen_enums : Map[String, Bool] = Map([])
  guard root.get("enums") is Some(Array(earr)) else {
    return Err("protocol schema missing enums array")
  }
  for item in earr {
    match parse_protocol_enum(item) {
      Ok(e) => {
        if seen_enums.contains(e.name) {
          return Err("duplicate protocol enum '\{e.name}'")
        }
        seen_enums[e.name] = true
        enums.push(e)
      }
      Err(err) => return Err(err)
    }
  }
  let icons = match root.get("icons") {
    Some(v) =>
      match parse_protocol_icons(v) {
        Ok(ic) => ic
        Err(e) => return Err(e)
      }
    None => return Err("protocol schema missing icons")
  }
  let date_validation = match root.get("date_validation") {
    Some(v) =>
      match parse_protocol_date_spec(v) {
        Ok(dv) => dv
        Err(e) => return Err(e)
      }
    None => return Err("protocol schema missing date_validation")
  }
  let values_patch = match root.get("values_patch") {
    Some(v) =>
      match parse_protocol_values_patch(v) {
        Ok(vp) => vp
        Err(e) => return Err(e)
      }
    None => return Err("protocol schema missing values_patch")
  }
  let dtos : Array[ProtocolDtoDef] = []
  let seen_dtos : Map[String, Bool] = Map([])
  match root.get("dtos") {
    None => ()
    Some(Array(darr)) =>
      for item in darr {
        match parse_protocol_dto(item, seen_enums, seen_dtos) {
          Ok(dto) => {
            if seen_dtos.contains(dto.name) {
              return Err("duplicate protocol dto '\{dto.name}'")
            }
            seen_dtos[dto.name] = true
            dtos.push(dto)
          }
          Err(err) => return Err(err)
        }
      }
    _ => return Err("protocol schema dtos must be an array")
  }
  Ok({ version, name, enums, icons, date_validation, values_patch, dtos })
}

///|
fn is_valid_dto_base_type(
  t : String,
  seen_enums : Map[String, Bool],
  seen_dtos : Map[String, Bool],
) -> Bool {
  match t {
    "string"
    | "int"
    | "bool"
    | "double"
    | "DengUiText"
    | "DengUiIcon"
    | "DengUiAction"
    | "DengUiButton"
    | "DengUiSection" => true
    _ => seen_enums.contains(t) || seen_dtos.contains(t)
  }
}

///|
fn is_valid_dto_field_type(
  raw : String,
  seen_enums : Map[String, Bool],
  seen_dtos : Map[String, Bool],
) -> Bool {
  let inner = if raw.has_suffix("?") {
    raw[:raw.length() - 1].to_owned()
  } else {
    raw
  }
  if inner.has_prefix("[") && inner.has_suffix("]") {
    let elem = inner[1:inner.length() - 1].to_owned()
    return is_valid_dto_base_type(elem, seen_enums, seen_dtos)
  }
  is_valid_dto_base_type(inner, seen_enums, seen_dtos)
}

///|
fn parse_optional_exact_int(
  obj : Map[String, Json],
  key : String,
  context : String,
) -> Result[Int32?, String] {
  match obj.get(key) {
    None | Some(Null) => Ok(None)
    Some(v) =>
      match parse_exact_int(v, "\{context}.\{key}") {
        Ok(n) => Ok(Some(n))
        Err(e) => Err(e)
      }
  }
}

///|
fn parse_protocol_dto(
  item : Json,
  seen_enums : Map[String, Bool],
  seen_dtos : Map[String, Bool],
) -> Result[ProtocolDtoDef, String] {
  guard item is Object(obj) else { return Err("protocol dto must be an object") }
  let name = match obj.get("name") {
    Some(String(s)) if s != "" => s
    _ => return Err("protocol dto missing name")
  }
  let kotlin_immutable = match
    parse_optional_bool(obj, "kotlin_immutable", "dto \{name}") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let kotlin_nullable_from_json = match
    parse_optional_bool(obj, "kotlin_nullable_from_json", "dto \{name}") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let swift_hashable = match
    parse_optional_bool(obj, "swift_hashable", "dto \{name}") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let swift_custom_init = match
    parse_optional_bool(obj, "swift_custom_init", "dto \{name}") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard obj.get("fields") is Some(Array(farr)) && farr.length() > 0 else {
    return Err("protocol dto \{name} must define non-empty fields array")
  }
  let fields : Array[ProtocolDtoField] = []
  let seen_fields : Map[String, Bool] = Map([])
  for f in farr {
    guard f is Object(fobj) else {
      return Err("protocol dto \{name} field must be an object")
    }
    let fname = match fobj.get("name") {
      Some(String(s)) if s != "" => s
      _ => return Err("protocol dto \{name} field missing name")
    }
    if seen_fields.contains(fname) {
      return Err("protocol dto \{name} duplicate field '\{fname}'")
    }
    seen_fields[fname] = true
    let wire = match parse_optional_string(fobj, "wire", "dto \{name}.\{fname}") {
      Ok(Some(s)) => s
      Ok(None) => fname
      Err(e) => return Err(e)
    }
    let field_type = match fobj.get("type") {
      Some(String(s)) if is_valid_dto_field_type(s, seen_enums, seen_dtos) => s
      Some(String(s)) =>
        return Err("protocol dto \{name}.\{fname} has invalid type '\{s}'")
      _ => return Err("protocol dto \{name}.\{fname} missing type")
    }
    let default_value = fobj.get("default")
    let ctx = "dto \{name}.\{fname}"
    let exact_int = match parse_optional_bool(fobj, "exact_int", ctx) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let min_int = match parse_optional_exact_int(fobj, "min", ctx) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let max_int = match parse_optional_exact_int(fobj, "max", ctx) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let slot_id = match parse_optional_bool(fobj, "slot_id", ctx) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let single_line = match parse_optional_bool(fobj, "single_line", ctx) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let non_empty = match parse_optional_bool(fobj, "non_empty", ctx) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let swift_optional = match parse_optional_bool(fobj, "swift_optional", ctx) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    fields.push({
      name: fname,
      wire,
      field_type,
      default_value,
      exact_int,
      min_int,
      max_int,
      slot_id,
      single_line,
      non_empty,
      swift_optional,
    })
  }
  Ok({
    name,
    fields,
    kotlin_immutable,
    kotlin_nullable_from_json,
    swift_hashable,
    swift_custom_init,
  })
}
