///|
/// Declarative ViewModel & Event schema model and JSON parser.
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
pub(all) struct StructDef {
  name : String
  fields : Array[FieldDef]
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
  structs : Array[StructDef]
  enums : Array[EnumDef]
  view_model : Array[FieldDef]
  events : Array[EventDef]
  slot_view_models : Array[SlotViewModelDef]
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
    if first {
      out = out + ch.to_string().to_upper()
      first = false
    } else {
      out = out + ch.to_string()
    }
  }
  out
}

///|
pub fn to_pascal_case(s : String) -> String {
  let words = split_words(s)
  let mut out = ""
  for w in words {
    out = out + capitalize_word(w)
  }
  out
}

///|
pub fn to_camel_case(s : String) -> String {
  let words = split_words(s)
  let mut out = ""
  for i, w in words {
    if i == 0 {
      out = out + w.to_lower()
    } else {
      out = out + capitalize_word(w)
    }
  }
  out
}

///|
pub fn to_snake_case(s : String) -> String {
  let mut out = ""
  for i, ch in s {
    let c = ch.to_string()
    let lower = c.to_lower()
    if c != lower && i > 0 {
      out = out + "_" + lower
    } else {
      out = out + lower
    }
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
        let inner = s[9:s.length() - 1].to_owned()
        match parse_field_type(inner) {
          Ok(t) => Ok(TOptional(t))
          Err(e) => Err(e)
        }
      } else if s.has_prefix("array<") && s.has_suffix(">") {
        let inner = s[6:s.length() - 1].to_owned()
        match parse_field_type(inner) {
          Ok(t) => Ok(TArray(t))
          Err(e) => Err(e)
        }
      } else {
        Ok(TNamed(s))
      }
  }
}

///|
fn parse_fields(arr : Array[Json]) -> Result[Array[FieldDef], String] {
  let out : Array[FieldDef] = []
  for item in arr {
    guard item is Object(obj) else { return Err("field must be an object") }
    let name = match obj.get("name") {
      Some(String(s)) if s != "" => s
      _ => return Err("field missing name")
    }
    let ty_raw = match obj.get("type") {
      Some(String(s)) => s
      _ => return Err("field \{name} missing type")
    }
    match parse_field_type(ty_raw) {
      Ok(ty) => out.push({ name, ty, })
      Err(e) => return Err(e)
    }
  }
  Ok(out)
}

///|
pub fn parse_schema(json_text : String) -> Result[AppSchema, String] {
  let parsed = @json.parse(json_text) catch {
    err => return Err("invalid schema JSON: \{err}")
  }
  guard parsed is Object(root) else {
    return Err("schema root must be a JSON object")
  }
  let name = match root.get("name") {
    Some(String(s)) if s != "" => s
    _ => return Err("schema missing name")
  }
  let enums : Array[EnumDef] = []
  match root.get("enums") {
    Some(Array(earr)) =>
      for item in earr {
        guard item is Object(eobj) else { return Err("enum must be an object") }
        let ename = match eobj.get("name") {
          Some(String(s)) if s != "" => s
          _ => return Err("enum missing name")
        }
        let cases : Array[String] = []
        let seen_case_names : Map[String, Bool] = Map([])
        guard eobj.get("cases") is Some(Array(carr)) else {
          return Err("enum \{ename} missing cases")
        }
        for c in carr {
          guard c is String(cs) && cs != "" else {
            return Err("enum \{ename} cases must be non-empty strings")
          }
          let pascal = to_pascal_case(cs)
          if pascal == "" {
            return Err("enum \{ename} case '\{cs}' has empty identifier")
          }
          if seen_case_names.contains(pascal) {
            return Err(
              "enum \{ename} has colliding case identifier '\{pascal}' for '\{cs}'",
            )
          }
          seen_case_names[pascal] = true
          cases.push(cs)
        }
        if cases.length() == 0 {
          return Err("enum \{ename} must have at least one case")
        }
        enums.push({ name: ename, cases, })
      }
    None => ()
    _ => return Err("enums must be an array")
  }
  let structs : Array[StructDef] = []
  match root.get("structs") {
    Some(Array(sarr)) =>
      for item in sarr {
        guard item is Object(sobj) else {
          return Err("struct must be an object")
        }
        let sname = match sobj.get("name") {
          Some(String(s)) if s != "" => s
          _ => return Err("struct missing name")
        }
        guard sobj.get("fields") is Some(Array(farr)) else {
          return Err("struct \{sname} missing fields")
        }
        match parse_fields(farr) {
          Ok(fields) => structs.push({ name: sname, fields, })
          Err(e) => return Err(e)
        }
      }
    None => ()
    _ => return Err("structs must be an array")
  }
  let slot_view_models : Array[SlotViewModelDef] = []
  let seen_slot_ids : Map[String, Bool] = Map([])
  let seen_slot_slices : Map[String, Bool] = Map([])
  match root.get("slot_view_models") {
    Some(Array(slot_arr)) =>
      for item in slot_arr {
        guard item is Object(sobj) else {
          return Err("slot_view_model must be an object")
        }
        let sname = match sobj.get("name") {
          Some(String(s)) if s != "" => s
          _ => return Err("slot_view_model missing name")
        }
        let slot_id = match sobj.get("slot_id") {
          Some(String(s)) if s != "" => s
          _ => return Err("slot_view_model \{sname} missing slot_id")
        }
        let slice = match sobj.get("slice") {
          Some(String(s)) if s != "" => s
          _ => return Err("slot_view_model \{sname} missing slice")
        }
        if seen_slot_ids.contains(slot_id) {
          return Err("duplicate slot_id: \{slot_id}")
        }
        seen_slot_ids[slot_id] = true
        if seen_slot_slices.contains(slice) {
          return Err("duplicate slot slice: \{slice}")
        }
        seen_slot_slices[slice] = true
        let fields = match sobj.get("fields") {
          Some(Array(farr)) =>
            match parse_fields(farr) {
              Ok(fs) => fs
              Err(e) => return Err(e)
            }
          _ => return Err("slot_view_model \{sname} missing fields array")
        }
        let triggers : Array[EventDef] = []
        match sobj.get("triggers") {
          Some(Array(tarr)) =>
            for t_item in tarr {
              guard t_item is Object(tobj) else {
                return Err("slot_view_model \{sname}: trigger must be an object")
              }
              let tname = match tobj.get("name") {
                Some(String(s)) if s != "" => s
                _ => return Err("slot_view_model \{sname}: trigger missing name")
              }
              let tfields = match tobj.get("fields") {
                Some(Array(farr)) =>
                  match parse_fields(farr) {
                    Ok(fs) => fs
                    Err(e) => return Err(e)
                  }
                None => []
                _ => return Err("slot trigger \{sname}.\{tname} fields must be an array")
              }
              triggers.push({ name: tname, fields: tfields })
            }
          None => ()
          _ => return Err("slot_view_model \{sname}: triggers must be an array")
        }
        slot_view_models.push({ name: sname, slot_id, slice, fields, triggers })
      }
    None => ()
    _ => return Err("slot_view_models must be an array")
  }
  let view_model = match root.get("view_model") {
    Some(Array(farr)) =>
      match parse_fields(farr) {
        Ok(fields) => fields
        Err(e) => return Err(e)
      }
    None if slot_view_models.length() > 0 => []
    _ => return Err("schema missing view_model array")
  }
  let events : Array[EventDef] = []
  match root.get("events") {
    Some(Array(ev_arr)) =>
      for item in ev_arr {
        guard item is Object(eobj) else {
          return Err("event must be an object")
        }
        let ev_name = match eobj.get("name") {
          Some(String(s)) if s != "" => s
          _ => return Err("event missing name")
        }
        let fields = match eobj.get("fields") {
          Some(Array(farr)) =>
            match parse_fields(farr) {
              Ok(fs) => fs
              Err(e) => return Err(e)
            }
          None => []
          _ => return Err("event \{ev_name} fields must be an array")
        }
        events.push({ name: ev_name, fields, })
      }
    None => ()
    _ => return Err("events must be an array")
  }
  let known : Map[String, Bool] = Map([])
  for e in enums {
    known[e.name] = true
  }
  for s in structs {
    known[s.name] = true
  }
  for s in structs {
    for f in s.fields {
      match validate_field_type(f.ty, known, "struct \{s.name}.\{f.name}") {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
  }
  for f in view_model {
    match validate_field_type(f.ty, known, "view_model.\{f.name}") {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  for ev in events {
    for f in ev.fields {
      match validate_field_type(f.ty, known, "event \{ev.name}.\{f.name}") {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
  }
  for svm in slot_view_models {
    for f in svm.fields {
      match validate_field_type(f.ty, known, "slot_view_model \{svm.name}.\{f.name}") {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
    for tr in svm.triggers {
      for f in tr.fields {
        match validate_field_type(f.ty, known, "slot_trigger \{svm.name}.\{tr.name}.\{f.name}") {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
    }
  }
  Ok({ name, structs, enums, view_model, events, slot_view_models })
}

///|
fn validate_field_type(
  ty : FieldType,
  known : Map[String, Bool],
  context : String,
) -> Result[Unit, String] {
  match ty {
    TString | TInt | TDouble | TBool => Ok(())
    TOptional(inner) | TArray(inner) =>
      validate_field_type(inner, known, context)
    TNamed(name) =>
      if known.contains(name) {
        Ok(())
      } else {
        Err("unknown type '\{name}' in \{context}")
      }
  }
}
