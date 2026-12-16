///|
fn locale_tag_matches(locales : Array[String]) -> Map[String, String] {
  let result : Map[String, String] = Map([])
  for tag in locales {
    result[tag.to_lower()] = tag
  }
  for
    (script, region) in [
      ("hans", "cn"),
      ("hans", "sg"),
      ("hant", "tw"),
      ("hant", "hk"),
      ("hant", "mo"),
    ] {
    let short = "zh-" + region
    let parent = "zh-" + script
    let full = parent + "-" + region
    match (result.get(short), result.get(full), result.get(parent)) {
      (None, Some(locale), _) | (None, None, Some(locale)) =>
        result[short] = locale
      (Some(locale), None, _) => result[full] = locale
      _ => ()
    }
  }
  result
}

///|
/// Resolve a host locale tag against the catalog's declared locales, respecting
/// parent fallbacks and Chinese script/region aliases before falling back to
/// `self.default_locale`.
pub fn StringSpec::resolve_locale(self : StringSpec, tag : String) -> String {
  let matches = locale_tag_matches(self.locales)
  let mut candidate = tag
    .trim()
    .to_owned()
    .replace_all(old="_", new="-")
    .to_lower()
  while !candidate.is_empty() {
    if matches.get(candidate) is Some(locale) {
      return locale
    }
    guard candidate.rev_find("-") is Some(end) else { break }
    candidate = candidate[:end].to_owned()
  }
  self.default_locale
}

///|
/// Render a localized catalog entry with single-pass placeholder substitution.
/// User-provided argument values containing `{other}` are never re-interpolated.
/// Returns `None` if `key` is not in the catalog.
pub fn StringSpec::format(
  self : StringSpec,
  key : String,
  locale~ : String = "",
  args~ : Map[String, String] = Map([]),
) -> String? {
  guard self.find_entry(key) is Some(entry) else { return None }
  let resolved = self.resolve_locale(locale)
  let template = match entry.values.get(resolved) {
    Some(value) => value
    None =>
      match entry.values.get(self.default_locale) {
        Some(value) => value
        None => return None
      }
  }
  let buf = StringBuilder()
  let parsed = walk_template(template, ch => buf.write_char(ch), name => {
    match args.get(name) {
      Some(value) => buf.write_string(value)
      None => buf.write_string("{" + name + "}")
    }
  })
  match parsed {
    Ok(_) => Some(buf.to_string())
    Err(_) => Some(template)
  }
}
