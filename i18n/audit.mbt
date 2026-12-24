///|
#derive(Eq, Debug)
pub(all) struct AuditSummary {
  entry_count : Int32
  locale_count : Int32
}

///|
pub fn locale_to_android_values_dir(
  default_locale : String,
  locale : String,
) -> String {
  if locale == default_locale {
    return "values"
  }
  let parts : Array[String] = []
  let mut cur = ""
  for ch in locale {
    if ch == '-' {
      parts.push(cur)
      cur = ""
    } else {
      cur = cur + ch.to_string()
    }
  }
  parts.push(cur)
  if parts.length() == 1 {
    return "values-" + parts[0].to_lower()
  }
  let lang = parts[0].to_lower()
  let sub1 = parts[1]
  if parts.length() == 2 {
    if lang == "zh" && sub1 == "Hans" {
      return "values-zh-rCN"
    }
    if lang == "zh" && sub1 == "Hant" {
      return "values-zh-rTW"
    }
    if sub1.length() == 2 && is_ascii_alpha_str(sub1) {
      return "values-" + lang + "-r" + sub1.to_upper()
    }
    return "values-b+" + lang + "+" + sub1
  }
  if lang == "zh" && sub1 == "Hans" && parts[2].to_upper() == "CN" {
    return "values-zh-rCN"
  }
  if lang == "zh" && sub1 == "Hant" && parts[2].to_upper() == "TW" {
    return "values-zh-rTW"
  }
  if lang == "zh" && sub1 == "Hant" && parts[2].to_upper() == "HK" {
    return "values-zh-rHK"
  }
  let b_parts : Array[String] = [lang]
  for i in 1..<parts.length() {
    b_parts.push(parts[i])
  }
  "values-b+" + b_parts.join("+")
}

///|
fn is_ascii_alpha_str(s : String) -> Bool {
  if s == "" {
    return false
  }
  for ch in s {
    if !((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')) {
      return false
    }
  }
  true
}

///|
pub fn extract_placeholders(template : String) -> Result[Array[String], String] {
  let found : Array[String] = []
  walk_template(template, _ => (), name => found.push(name)).map(_ => found)
}

///|
fn walk_template(
  template : String,
  literal : (Char) -> Unit,
  parameter : (String) -> Unit,
) -> Result[Unit, String] {
  let chars = template.iter()
  while chars.next() is Some(ch) {
    match ch {
      '{' => {
        let first = chars.next()
        if first is Some('{') {
          literal('{')
          continue
        }
        let buf = StringBuilder()
        for next = first {
          match next {
            None => return Err("unclosed '{' placeholder")
            Some('{') => return Err("nested '{' inside placeholder")
            Some('}') => break
            Some(c) => {
              buf.write_char(c)
              continue chars.next()
            }
          }
        }
        let name = buf.to_string()
        if name == "" {
          return Err("empty '{}' placeholder")
        }
        if !is_valid_param_name(name) {
          return Err("invalid placeholder name '{\{name}}'")
        }
        parameter(name)
      }
      '}' => {
        guard chars.next() is Some('}') else {
          return Err("unmatched '}' in template")
        }
        literal('}')
      }
      _ => literal(ch)
    }
  }
  Ok(())
}

///|
fn audit_locales(
  spec : StringSpec,
  errors : Array[String],
) -> Map[String, Bool] {
  let valid_locales : Map[String, Bool] = Map([])
  if spec.locales.length() == 0 {
    errors.push("locales array must not be empty")
    return valid_locales
  }
  if !is_valid_locale_tag(spec.default_locale) {
    errors.push("invalid default_locale '\{spec.default_locale}'")
  }
  let android_dirs : Map[String, String] = Map([])
  let variants : Map[String, String] = Map([])
  let tags : Map[String, String] = Map([])
  for loc in spec.locales {
    if !is_valid_locale_tag(loc) {
      errors.push("invalid locale tag '\{loc}'")
      continue
    }
    if valid_locales.contains(loc) {
      errors.push("duplicate locale '\{loc}'")
      continue
    }
    valid_locales[loc] = true
    let tag = loc.to_lower()
    let variant = to_pascal_case(loc)
    if tags.get(tag) is Some(prev) {
      errors.push("locale '\{loc}' differs from '\{prev}' only by case")
    } else if variants.get(variant) is Some(prev) {
      errors.push(
        "locales '\{prev}' and '\{loc}' share MoonBit variant '\{variant}'",
      )
    }
    tags[tag] = loc
    variants[variant] = loc
    let dir = locale_to_android_values_dir(spec.default_locale, loc)
    match android_dirs.get(dir) {
      Some(prev) =>
        errors.push(
          "locales '\{prev}' and '\{loc}' map to the same Android resource directory '\{dir}'",
        )
      None => android_dirs[dir] = loc
    }
  }
  if !valid_locales.contains(spec.default_locale) {
    errors.push(
      "default_locale '\{spec.default_locale}' must be included in locales",
    )
  }
  valid_locales
}

///|
fn audit_entry_placeholders(
  entry : StringEntry,
  locale : String,
  text : String,
  declared : Map[String, Bool],
  errors : Array[String],
) -> Unit {
  let used_list = match extract_placeholders(text) {
    Ok(v) => v
    Err(msg) => {
      errors.push("entry '\{entry.key}' locale '\{locale}': \{msg}")
      return
    }
  }
  let used_set : Map[String, Bool] = Map([])
  for p in used_list {
    used_set[p] = true
    if !declared.contains(p) {
      errors.push(
        "entry '\{entry.key}' locale '\{locale}' uses undeclared placeholder '{\{p}}'",
      )
    }
  }
  for param in entry.params {
    if !used_set.contains(param.name) {
      errors.push(
        "entry '\{entry.key}' locale '\{locale}' is missing placeholder '{\{param.name}}'",
      )
    }
  }
}

///|
pub fn audit_strings(spec : StringSpec) -> Result[AuditSummary, Array[String]] {
  let errors : Array[String] = []
  let declared_locales = audit_locales(spec, errors)
  let seen_keys : Map[String, Bool] = Map([])
  let seen_android_ids : Map[String, String] = Map([])
  let seen_member_paths : Map[String, String] = Map([])
  let seen_mbt_variants : Map[String, String] = Map([])

  for i, entry in spec.entries {
    let key = entry.key
    if !is_valid_key(key) {
      errors.push("entries[\{i}] has invalid dot-path key '\{key}'")
      continue
    }
    if seen_keys.contains(key) {
      errors.push("duplicate entry key '\{key}'")
      continue
    }
    seen_keys[key] = true

    let res_id = android_res_id(key)
    match seen_android_ids.get(res_id) {
      Some(prev) =>
        errors.push(
          "entry '\{key}' collides with '\{prev}' on Android resource ID '\{res_id}'",
        )
      None => seen_android_ids[res_id] = key
    }

    let mpath = member_path(key)
    match seen_member_paths.get(mpath) {
      Some(prev) =>
        errors.push(
          "entry '\{key}' collides with '\{prev}' on generated member path '\{mpath}'",
        )
      None => seen_member_paths[mpath] = key
    }

    let mbt_var = to_pascal_case(key)
    match seen_mbt_variants.get(mbt_var) {
      Some(prev) =>
        errors.push(
          "entry '\{key}' collides with '\{prev}' on MoonBit enum variant '\{mbt_var}'",
        )
      None => seen_mbt_variants[mbt_var] = key
    }

    let declared_params : Map[String, Bool] = Map([])
    for p in entry.params {
      if declared_params.contains(p.name) {
        errors.push("entry '\{key}' has duplicate parameter '\{p.name}'")
      } else {
        declared_params[p.name] = true
      }
    }

    for loc in spec.locales {
      match entry.values.get(loc) {
        None =>
          errors.push("entry '\{key}' missing translation for locale '\{loc}'")
        Some(text) =>
          if text.trim() == "" {
            errors.push(
              "entry '\{key}' has empty translation for locale '\{loc}'",
            )
          } else {
            audit_entry_placeholders(entry, loc, text, declared_params, errors)
          }
      }
    }

    let extra_locales : Array[String] = []
    entry.values.each(fn(loc, _v) {
      if !declared_locales.contains(loc) {
        extra_locales.push(loc)
      }
    })
    for loc in extra_locales {
      errors.push(
        "entry '\{key}' has translation for undeclared locale '\{loc}'",
      )
    }
  }

  if errors.length() > 0 {
    Err(errors)
  } else {
    Ok({
      entry_count: spec.entries.length(),
      locale_count: spec.locales.length(),
    })
  }
}
