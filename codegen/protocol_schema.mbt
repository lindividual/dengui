///|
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
fn s_req_int(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Int32 raise SchemaErr {
  match obj.get(key) {
    Some(v) => s_exact_int(v, "\{ctx}.\{key}")
    None => raise SchemaErr("\{ctx} missing \{key}")
  }
}

///|
fn s_opt_int(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Int32? raise SchemaErr {
  match obj.get(key) {
    None | Some(Null) => None
    Some(v) => Some(s_exact_int(v, "\{ctx}.\{key}"))
  }
}

///|
fn is_valid_field_transform(t : String) -> Bool {
  t is ("raw" | "compact_text" | "compact_opt_text" | "opt_string" | "bool")
}

///|
fn is_valid_object_field_transform(t : String) -> Bool {
  t is ("raw" | "compact_text" | "compact_opt_text")
}

///|
fn parse_protocol_enum_r(item : Json) -> ProtocolEnumDef raise SchemaErr {
  let eobj = s_obj(item, "protocol enum")
  let name = s_str(eobj, "name", "protocol enum")
  let ctx = "enum \{name}"
  guard eobj.get("cases") is Some(Array(carr)) else {
    raise SchemaErr("protocol enum \{name} missing cases")
  }
  let cases = s_non_empty_strs(carr, "\{ctx}.cases")
  let seen_pascal : Map[String, Bool] = Map([])
  for c in cases {
    let p = to_pascal_case(c)
    if p == "" {
      raise SchemaErr("protocol enum \{name} case '\{c}' has empty identifier")
    }
    if seen_pascal.contains(p) {
      raise SchemaErr("protocol enum \{name} has colliding identifier '\{p}'")
    }
    seen_pascal[p] = true
  }
  let fallback = s_opt_str(eobj, "fallback", ctx)
  if fallback is Some(fb) && !cases.contains(fb) {
    raise SchemaErr("protocol enum \{name} fallback '\{fb}' is not in cases")
  }
  {
    name,
    cases,
    fallback,
    swift_public: s_opt_bool(eobj, "swift_public", ctx),
    swift_hashable: s_opt_bool(eobj, "swift_hashable", ctx),
    kotlin_error: s_opt_str(eobj, "kotlin_error", ctx),
  }
}

///|
fn parse_protocol_icons_r(val : Json) -> ProtocolIconSpec raise SchemaErr {
  let obj = s_obj(val, "icons")
  guard obj.get("builtin") is Some(Array(barr)) else {
    raise SchemaErr("icons missing builtin array")
  }
  let builtin = s_non_empty_strs(barr, "icons.builtin")
  let svg_max_length = s_req_int(obj, "svg_max_length", "icons")
  if svg_max_length <= 0 {
    raise SchemaErr("icons.svg_max_length must be > 0")
  }
  let asset_max_length = s_req_int(obj, "asset_max_length", "icons")
  if asset_max_length <= 0 {
    raise SchemaErr("icons.asset_max_length must be > 0")
  }
  { builtin, svg_max_length, asset_max_length, }
}

///|
fn parse_protocol_date_spec_r(val : Json) -> ProtocolDateSpec raise SchemaErr {
  let obj = s_obj(val, "date_validation")
  let min_year = s_req_int(obj, "min_year", "date_validation")
  let max_year = s_req_int(obj, "max_year", "date_validation")
  if min_year < 1 || min_year > max_year || max_year > 9999 {
    raise SchemaErr(
      "date_validation requires 1 <= min_year <= max_year <= 9999",
    )
  }
  { min_year, max_year, }
}

///|
fn parse_protocol_patch_item_r(
  item : Json,
) -> ProtocolPatchItem raise SchemaErr {
  let obj = s_obj(item, "values_patch.items entry")
  guard obj.get("kinds") is Some(Array(karr)) else {
    raise SchemaErr("values_patch item missing kinds array")
  }
  let kinds = s_non_empty_strs(karr, "values_patch.item.kinds")
  let fields : Array[ProtocolPatchField] = []
  match obj.get("fields") {
    None => ()
    Some(Array(farr)) =>
      for f in farr {
        let fobj = s_obj(f, "values_patch field")
        let suffix = match fobj.get("suffix") {
          Some(String(s)) => s
          _ => raise SchemaErr("values_patch field missing suffix string")
        }
        let target = s_str(fobj, "target", "values_patch field")
        let transform = match fobj.get("transform") {
          Some(String(s)) if is_valid_field_transform(s) => s
          Some(String(s)) =>
            raise SchemaErr("invalid values_patch field transform '\{s}'")
          _ => raise SchemaErr("values_patch field missing transform")
        }
        fields.push({ suffix, target, transform, })
      }
    _ => raise SchemaErr("values_patch.item.fields must be an array")
  }
  let object_fields : Array[ProtocolPatchObjectField] = []
  match obj.get("object_fields") {
    None => ()
    Some(Array(oarr)) =>
      for of in oarr {
        let ofobj = s_obj(of, "values_patch object_field")
        let source = s_str(ofobj, "source", "values_patch object_field")
        let target = s_str(ofobj, "target", "values_patch object_field")
        let transform = match ofobj.get("transform") {
          Some(String(s)) if is_valid_object_field_transform(s) => s
          Some(String(s)) =>
            raise SchemaErr(
              "invalid values_patch object_field transform '\{s}'",
            )
          _ => raise SchemaErr("values_patch object_field missing transform")
        }
        object_fields.push({ source, target, transform, })
      }
    _ => raise SchemaErr("values_patch.item.object_fields must be an array")
  }
  if fields.is_empty() && object_fields.is_empty() {
    raise SchemaErr("values_patch item must define fields or object_fields")
  }
  { kinds, fields, object_fields, }
}

///|
fn parse_protocol_values_patch_r(
  val : Json,
) -> ProtocolValuesPatchSpec raise SchemaErr {
  let obj = s_obj(val, "values_patch")
  let screen_title_key = s_str(obj, "screen_title_key", "values_patch")
  guard obj.get("items") is Some(Array(iarr)) else {
    raise SchemaErr("values_patch missing items array")
  }
  let items : Array[ProtocolPatchItem] = []
  for item in iarr {
    items.push(parse_protocol_patch_item_r(item))
  }
  if items.is_empty() {
    raise SchemaErr("values_patch.items must not be empty")
  }
  { screen_title_key, items, }
}

///|
fn is_valid_dto_base_type(
  t : String,
  seen_enums : Map[String, Bool],
  seen_dtos : Map[String, Bool],
) -> Bool {
  t
  is ("string"
  | "int"
  | "bool"
  | "double"
  | "DengUiText"
  | "DengUiIcon"
  | "DengUiAction"
  | "DengUiButton"
  | "DengUiSection") ||
  seen_enums.contains(t) ||
  seen_dtos.contains(t)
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
    is_valid_dto_base_type(
      inner[1:inner.length() - 1].to_owned(),
      seen_enums,
      seen_dtos,
    )
  } else {
    is_valid_dto_base_type(inner, seen_enums, seen_dtos)
  }
}

///|
fn parse_protocol_dto_r(
  item : Json,
  seen_enums : Map[String, Bool],
  seen_dtos : Map[String, Bool],
) -> ProtocolDtoDef raise SchemaErr {
  let obj = s_obj(item, "protocol dto")
  let name = s_str(obj, "name", "protocol dto")
  let dctx = "dto \{name}"
  guard obj.get("fields") is Some(Array(farr)) && farr.length() > 0 else {
    raise SchemaErr("protocol dto \{name} must define non-empty fields array")
  }
  let fields : Array[ProtocolDtoField] = []
  let seen_fields : Map[String, Bool] = Map([])
  for f in farr {
    let fobj = s_obj(f, "protocol dto \{name} field")
    let fname = s_str(fobj, "name", "protocol dto \{name} field")
    if seen_fields.contains(fname) {
      raise SchemaErr("protocol dto \{name} duplicate field '\{fname}'")
    }
    seen_fields[fname] = true
    let ctx = "dto \{name}.\{fname}"
    let wire = s_opt_str(fobj, "wire", ctx).unwrap_or(fname)
    let field_type = match fobj.get("type") {
      Some(String(s)) if is_valid_dto_field_type(s, seen_enums, seen_dtos) => s
      Some(String(s)) =>
        raise SchemaErr("protocol dto \{name}.\{fname} has invalid type '\{s}'")
      _ => raise SchemaErr("protocol dto \{name}.\{fname} missing type")
    }
    fields.push({
      name: fname,
      wire,
      field_type,
      default_value: fobj.get("default"),
      exact_int: s_opt_bool(fobj, "exact_int", ctx),
      min_int: s_opt_int(fobj, "min", ctx),
      max_int: s_opt_int(fobj, "max", ctx),
      slot_id: s_opt_bool(fobj, "slot_id", ctx),
      single_line: s_opt_bool(fobj, "single_line", ctx),
      non_empty: s_opt_bool(fobj, "non_empty", ctx),
      swift_optional: s_opt_bool(fobj, "swift_optional", ctx),
    })
  }
  {
    name,
    fields,
    kotlin_immutable: s_opt_bool(obj, "kotlin_immutable", dctx),
    kotlin_nullable_from_json: s_opt_bool(
      obj, "kotlin_nullable_from_json", dctx,
    ),
    swift_hashable: s_opt_bool(obj, "swift_hashable", dctx),
    swift_custom_init: s_opt_bool(obj, "swift_custom_init", dctx),
  }
}

///|
pub fn parse_protocol_schema(
  json_text : String,
) -> Result[ProtocolSchema, String] {
  run_schema(() => {
    let parsed = @json.parse(json_text) catch {
      err => raise SchemaErr("invalid protocol schema JSON: \{err}")
    }
    let root = s_obj(parsed, "protocol schema root")
    let version = s_req_int(root, "version", "protocol schema")
    if version <= 0 {
      raise SchemaErr("version must be > 0")
    }
    let name = s_str(root, "name", "protocol schema")
    let enums : Array[ProtocolEnumDef] = []
    let seen_enums : Map[String, Bool] = Map([])
    guard root.get("enums") is Some(Array(earr)) else {
      raise SchemaErr("protocol schema missing enums array")
    }
    for item in earr {
      let e = parse_protocol_enum_r(item)
      if seen_enums.contains(e.name) {
        raise SchemaErr("duplicate protocol enum '\{e.name}'")
      }
      seen_enums[e.name] = true
      enums.push(e)
    }
    guard root.get("icons") is Some(iv) else {
      raise SchemaErr("protocol schema missing icons")
    }
    let icons = parse_protocol_icons_r(iv)
    guard root.get("date_validation") is Some(dv) else {
      raise SchemaErr("protocol schema missing date_validation")
    }
    let date_validation = parse_protocol_date_spec_r(dv)
    guard root.get("values_patch") is Some(vp) else {
      raise SchemaErr("protocol schema missing values_patch")
    }
    let values_patch = parse_protocol_values_patch_r(vp)
    let dtos : Array[ProtocolDtoDef] = []
    let seen_dtos : Map[String, Bool] = Map([])
    match root.get("dtos") {
      None => ()
      Some(Array(darr)) =>
        for item in darr {
          let dto = parse_protocol_dto_r(item, seen_enums, seen_dtos)
          if seen_dtos.contains(dto.name) {
            raise SchemaErr("duplicate protocol dto '\{dto.name}'")
          }
          seen_dtos[dto.name] = true
          dtos.push(dto)
        }
      _ => raise SchemaErr("protocol schema dtos must be an array")
    }
    { version, name, enums, icons, date_validation, values_patch, dtos, }
  })
}
