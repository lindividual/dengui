///|
#derive(Eq, Debug)
pub(all) enum FieldType {
  TString
  TInt
  TDouble
  TBool
  TOptional(FieldType)
  TArray(FieldType)
  TNamed(String)
}

///|
#derive(Eq, Debug)
pub(all) struct FieldDef {
  name : String
  ty : FieldType
}

///|
#derive(Eq, Debug)
pub(all) struct EnumDef {
  name : String
  cases : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct EventDef {
  name : String
  fields : Array[FieldDef]
}

///|
#derive(Eq, Debug)
pub(all) struct SlotViewModelDef {
  name : String
  slot_id : String
  slice : String
  fields : Array[FieldDef]
  triggers : Array[EventDef]
}

///|
#derive(Eq, Debug)
pub(all) struct AppSchema {
  name : String
  enums : Array[EnumDef]
  slot_view_models : Array[SlotViewModelDef]
}

///|
priv suberror SchemaErr {
  SchemaErr(String)
}

///|
fn[T] run_schema(f : () -> T raise SchemaErr) -> Result[T, String] {
  Ok(f()) catch {
    SchemaErr(msg) => Err(msg)
  }
}

///|
fn[T] lift_s(res : Result[T, String]) -> T raise SchemaErr {
  match res {
    Ok(v) => v
    Err(e) => raise SchemaErr(e)
  }
}

///|
fn s_obj(raw : Json, ctx : String) -> Map[String, Json] raise SchemaErr {
  guard raw is Object(m) else { raise SchemaErr("\{ctx} must be an object") }
  m
}

///|
fn s_str(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> String raise SchemaErr {
  match obj.get(key) {
    Some(String(s)) if s != "" => s
    _ => raise SchemaErr("\{ctx} missing non-empty '\{key}'")
  }
}

///|
fn s_opt_bool(
  obj : Map[String, Json],
  key : String,
  ctx : String,
  default~ : Bool = false,
) -> Bool raise SchemaErr {
  match obj.get(key) {
    None => default
    Some(True) => true
    Some(False) => false
    _ => raise SchemaErr("\{ctx}.\{key} must be a boolean")
  }
}

///|
fn s_opt_str(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> String? raise SchemaErr {
  match obj.get(key) {
    None | Some(Null) => None
    Some(String(s)) if s != "" => Some(s)
    _ => raise SchemaErr("\{ctx}.\{key} must be a non-empty string")
  }
}

///|
fn s_exact_int(raw : Json, ctx : String) -> Int32 raise SchemaErr {
  match raw {
    Number(n, ..) => {
      let i = n.to_int()
      if i.to_double() == n {
        i
      } else {
        raise SchemaErr("\{ctx} must be an integer")
      }
    }
    _ => raise SchemaErr("\{ctx} must be an integer")
  }
}

///|
fn s_non_empty_strs(
  arr : Array[Json],
  ctx : String,
) -> Array[String] raise SchemaErr {
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  for item in arr {
    guard item is String(s) && s != "" else {
      raise SchemaErr("\{ctx} entries must be non-empty strings")
    }
    if seen.contains(s) {
      raise SchemaErr("\{ctx} contains duplicate entry '\{s}'")
    }
    seen[s] = true
    out.push(s)
  }
  if out.is_empty() {
    raise SchemaErr("\{ctx} must not be empty")
  }
  out
}

///|
fn split_words(s : String) -> Array[String] {
  let words : Array[String] = []
  let mut cur = ""
  for ch in s {
    if ch == '_' || ch == '-' || ch == ' ' {
      if cur != "" {
        words.push(cur)
        cur = ""
      }
    } else {
      cur = cur + ch.to_string()
    }
  }
  if cur != "" {
    words.push(cur)
  }
  words
}

///|
fn capitalize_word(w : String) -> String {
  if w == "" {
    return ""
  }
  let mut out = ""
  let mut first = true
  for ch in w {
    out = out + (if first { ch.to_string().to_upper() } else { ch.to_string() })
    first = false
  }
  out
}

///|
pub fn to_pascal_case(s : String) -> String {
  split_words(s).map(capitalize_word).join("")
}

///|
pub fn to_camel_case(s : String) -> String {
  let words = split_words(s)
  let mut out = ""
  for i, w in words {
    out = out + (if i == 0 { w.to_lower() } else { capitalize_word(w) })
  }
  out
}

///|
pub fn to_snake_case(s : String) -> String {
  let mut out = ""
  for i, ch in s {
    let c = ch.to_string()
    let lower = c.to_lower()
    out = out + (if c != lower && i > 0 { "_" + lower } else { lower })
  }
  out
}

///|
pub fn parse_field_type(raw : String) -> Result[FieldType, String] {
  let s = raw.trim().to_owned()
  match s {
    "" => Err("empty field type")
    "string" => Ok(TString)
    "int" => Ok(TInt)
    "double" => Ok(TDouble)
    "bool" => Ok(TBool)
    _ =>
      if s.has_prefix("optional<") && s.has_suffix(">") {
        parse_field_type(s[9:s.length() - 1].to_owned()).map(t => TOptional(t))
      } else if s.has_prefix("array<") && s.has_suffix(">") {
        parse_field_type(s[6:s.length() - 1].to_owned()).map(t => TArray(t))
      } else {
        Ok(TNamed(s))
      }
  }
}

///|
fn parse_fields_r(arr : Array[Json]) -> Array[FieldDef] raise SchemaErr {
  let out : Array[FieldDef] = []
  for item in arr {
    let obj = s_obj(item, "field")
    let name = s_str(obj, "name", "field")
    let ty_raw = match obj.get("type") {
      Some(String(s)) => s
      _ => raise SchemaErr("field \{name} missing type")
    }
    out.push({ name, ty: lift_s(parse_field_type(ty_raw)), })
  }
  out
}

///|
fn validate_field_type_r(
  ty : FieldType,
  known : Map[String, Bool],
  ctx : String,
) -> Unit raise SchemaErr {
  match ty {
    TString | TInt | TDouble | TBool => ()
    TOptional(inner) | TArray(inner) => validate_field_type_r(inner, known, ctx)
    TNamed(name) =>
      if !known.contains(name) {
        raise SchemaErr("unknown type '\{name}' in \{ctx}")
      }
  }
}

///|
pub fn parse_schema(json_text : String) -> Result[AppSchema, String] {
  run_schema(() => {
    let parsed = @json.parse(json_text) catch {
      err => raise SchemaErr("invalid schema JSON: \{err}")
    }
    let root = s_obj(parsed, "schema root")
    let name = s_str(root, "name", "schema")
    let enums : Array[EnumDef] = []
    let known : Map[String, Bool] = Map([])
    match root.get("enums") {
      None => ()
      Some(Array(earr)) =>
        for item in earr {
          let eobj = s_obj(item, "enum")
          let ename = s_str(eobj, "name", "enum")
          guard eobj.get("cases") is Some(Array(carr)) else {
            raise SchemaErr("enum \{ename} missing cases")
          }
          let cases = s_non_empty_strs(carr, "enum \{ename}.cases")
          let seen_pascal : Map[String, Bool] = Map([])
          for cs in cases {
            let pascal = to_pascal_case(cs)
            if pascal == "" {
              raise SchemaErr("enum \{ename} case '\{cs}' has empty identifier")
            }
            if seen_pascal.contains(pascal) {
              raise SchemaErr(
                "enum \{ename} has colliding case identifier '\{pascal}' for '\{cs}'",
              )
            }
            seen_pascal[pascal] = true
          }
          known[ename] = true
          enums.push({ name: ename, cases, })
        }
      _ => raise SchemaErr("enums must be an array")
    }
    let slot_view_models : Array[SlotViewModelDef] = []
    let seen_ids : Map[String, Bool] = Map([])
    let seen_slices : Map[String, Bool] = Map([])
    match root.get("slot_view_models") {
      None => ()
      Some(Array(slot_arr)) =>
        for item in slot_arr {
          let sobj = s_obj(item, "slot_view_model")
          let sname = s_str(sobj, "name", "slot_view_model")
          let slot_id = s_str(sobj, "slot_id", "slot_view_model \{sname}")
          let slice = s_str(sobj, "slice", "slot_view_model \{sname}")
          if seen_ids.contains(slot_id) {
            raise SchemaErr("duplicate slot_id: \{slot_id}")
          }
          seen_ids[slot_id] = true
          if seen_slices.contains(slice) {
            raise SchemaErr("duplicate slot slice: \{slice}")
          }
          seen_slices[slice] = true
          guard sobj.get("fields") is Some(Array(farr)) else {
            raise SchemaErr("slot_view_model \{sname} missing fields array")
          }
          let fields = parse_fields_r(farr)
          let triggers : Array[EventDef] = []
          match sobj.get("triggers") {
            None => ()
            Some(Array(tarr)) =>
              for t_item in tarr {
                let tobj = s_obj(t_item, "slot_view_model \{sname}: trigger")
                let tname = s_str(
                  tobj,
                  "name",
                  "slot_view_model \{sname}: trigger",
                )
                let tfields = match tobj.get("fields") {
                  None => []
                  Some(Array(tfarr)) => parse_fields_r(tfarr)
                  _ =>
                    raise SchemaErr(
                      "slot trigger \{sname}.\{tname} fields must be an array",
                    )
                }
                triggers.push({ name: tname, fields: tfields, })
              }
            _ =>
              raise SchemaErr(
                "slot_view_model \{sname}: triggers must be an array",
              )
          }
          slot_view_models.push({
            name: sname,
            slot_id,
            slice,
            fields,
            triggers,
          })
        }
      _ => raise SchemaErr("slot_view_models must be an array")
    }
    for svm in slot_view_models {
      for f in svm.fields {
        validate_field_type_r(
          f.ty,
          known,
          "slot_view_model \{svm.name}.\{f.name}",
        )
      }
      for tr in svm.triggers {
        for f in tr.fields {
          validate_field_type_r(
            f.ty,
            known,
            "slot_trigger \{svm.name}.\{tr.name}.\{f.name}",
          )
        }
      }
    }
    { name, enums, slot_view_models, }
  })
}
