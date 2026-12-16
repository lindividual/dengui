///|
fn localize_json(
  spec : @i18n.StringSpec,
  locale : String,
  value : Json,
) -> Json {
  match value {
    Object(obj) => {
      if obj.get("kind") == Some(Json::string("key")) &&
        obj.get("key") is Some(String(key)) {
        let args : Map[String, String] = Map([])
        if obj.get("args") is Some(Object(raw_args)) {
          for arg_key, arg_val in raw_args {
            if arg_val is String(s) {
              args[arg_key] = s
            }
          }
        }
        if !obj.contains("text") &&
          spec.format(key, locale~, args~) is Some(text) {
          let copy = obj.copy()
          copy["text"] = Json(text)
          return Json::object(copy)
        }
        return value
      }
      let out : Map[String, Json] = Map([])
      for k, v in obj {
        out[k] = localize_json(spec, locale, v)
      }
      Json::object(out)
    }
    Array(items) =>
      Json::array(items.map(item => localize_json(spec, locale, item)))
    _ => value
  }
}

///|
fn[Model, Event] Driver::localize(
  self : Driver[Model, Event],
  value : Json,
) -> Json {
  match self.strings {
    Some(spec) => localize_json(spec, self.core.environment().locale, value)
    None => value
  }
}
