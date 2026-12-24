///|
pub fn Environment::match_locale(
  self : Environment,
  supported : Array[String],
) -> String? {
  fn normalize(tag : String) -> String {
    tag.trim().to_owned().replace_all(old="_", new="-").to_lower()
  }
  let mut candidate = normalize(self.locale)
  while !candidate.is_empty() {
    for tag in supported {
      if normalize(tag) == candidate {
        return Some(tag)
      }
    }
    guard candidate.rev_find("-") is Some(end) else { break }
    candidate = candidate[:end].to_owned()
  }
  None
}

///|
pub fn preferred_locale(
  tags : Array[String],
  supported : Array[String],
) -> String? {
  let env = Environment::default()
  for locale in tags {
    let candidate = { ..env, locale, }
    if candidate.match_locale(supported) is Some(tag) {
      return Some(tag)
    }
  }
  None
}
