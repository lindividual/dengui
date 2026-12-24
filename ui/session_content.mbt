///|
fn visible_content(raw : Json) -> Json {
  match raw {
    Object(obj) => {
      if obj.contains("event_json") {
        return Json::object({
          "requires_confirmation": Json(obj.get("confirm") is Some(Object(_))),
        })
      }
      let result : Map[String, Json] = Map([])
      let field = obj.get("kind") is Some(String("text_field" | "text_area"))
      for key, value in obj {
        if !field || key != "value" {
          result[key] = visible_content(value)
        }
      }
      Json::object(result)
    }
    Array(values) => Json::array(values.map(visible_content))
    _ => raw
  }
}

///|
fn UiSession::content(
  self : UiSession,
  input : Map[String, Json],
) -> Result[Json, String] {
  guard self.screen is Some(screen) else { return Err("no screen presented") }
  guard self.pending is None else { return Err("confirmation pending") }
  if input.get("rev") is Some(r) && r != Json(self.revision.to_double()) {
    return Err("stale UI revision")
  }
  guard row_number(input.get("offset").unwrap_or(0), 0, 2147483647)
    is Some(offset) &&
    row_number(input.get("limit").unwrap_or(20), 1, 100) is Some(limit) else {
    return Err("invalid content range")
  }
  let pane = match input.get("pane") {
    None => self.sheet
    Some(String("page")) if self.sheet is None || self.is_split() => None
    Some(String("detail")) if self.sheet is Some(_) => self.sheet
    _ => return Err("unknown or hidden pane")
  }
  let (title, sections) = match pane {
    None => (screen.title, screen.sections)
    Some(id) => {
      guard screen.sheets.iter().find_first(s => s.id == id) is Some(sheet) else {
        return Err("missing sheet")
      }
      (sheet.title, sheet.sections)
    }
  }
  let result = self.state()
  let items : Array[Json] = []
  let mut total = 0
  for section in sections {
    let n = section.items.length()
    if total + n > offset && items.length() < limit {
      let start = (offset - total).max(0)
      let end = start + (limit - items.length()).min(n - start)
      for index in start..<end {
        let item = section.items[index]
        items.push(
          Json::object({
            "section": Json(section.id),
            "header": opt_text_to_json(section.header),
            "footer": opt_text_to_json(section.footer),
            "item": match item {
              Graphic(g) => g.content()
              _ => visible_content(item.to_json_value())
            },
          }),
        )
      }
    }
    total += n
  }
  result["title"] = title.to_json_value()
  result["items"] = Json::array(items)
  result["offset"] = Json(offset)
  result["total"] = Json(total)
  Ok(Json::object(result))
}
