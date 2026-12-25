///|
fn[Model, Event] Driver::summary(
  self : Driver[Model, Event],
  input : Json,
) -> Json {
  guard input is Object(fields) &&
    integer(fields.get("limit").unwrap_or(20), 1, 100) is Some(limit) else {
    return self.error("expected limit in 1..100")
  }
  let state = self.session.command({ "cmd": "state" })
  guard state is Object(out) else { return state }
  out["capabilities"] = Json::array(
    self.core.environment().capabilities.map(Json::string),
  )
  let confirm_pending = match out.get("confirm") {
    Some(Object(_)) => true
    _ => false
  }
  if !confirm_pending {
    let content = self.session.command({
      "cmd": "content",
      "offset": 0,
      "limit": Json(limit),
    })
    if content is Object(cobj) {
      if cobj.get("title") is Some(title) {
        out["title"] = title
      }
      if cobj.get("total") is Some(total) {
        out["content_total"] = total
      }
      if cobj.get("items") is Some(Array(items)) {
        let sections : Array[Json] = []
        let counts : Map[String, Int32] = Map([])
        for entry in items {
          if entry is { "section": String(sec), .. } {
            let n = counts.get(sec).unwrap_or(0)
            counts[sec] = n + 1
          }
        }
        for sec, count in counts {
          sections.push(
            Json::object({ "id": Json::string(sec), "items": Json(count) }),
          )
        }
        out["sections"] = Json::array(sections)
      }
    }
  }
  let reqs = self.requests({
    "cmd": "requests",
    "offset": 0,
    "limit": Json(limit),
  })
  if reqs is { "items": Array(ritems), "total": total, .. } {
    out["pending_requests"] = Json::array(ritems)
    out["pending_requests_total"] = total
  }
  let actions = @rows.command(self.session, self.core, {
    "cmd": "actions",
    "offset": 0,
    "limit": Json(limit),
  })
  if actions is { "items": Array(aitems), "total": total, .. } {
    out["actions"] = Json::array(aitems)
    out["actions_total"] = total
  }
  Json::object(out)
}

///|
fn[Model, Event] Driver::help(self : Driver[Model, Event]) -> Json {
  let state = self.session.command({ "cmd": "state" })
  guard state is Object(out) else { return state }
  out["commands"] = Json::array(
    [
      "state", "summary", "help", "content", "actions", "control", "rows", "row_control",
      "activate_row", "activate", "edit", "confirm", "cancel", "dismiss", "dismiss_popover",
      "pop", "drop", "layout", "viewport", "requests", "resolve", "clock", "advance",
      "flush_storage", "capabilities", "flush_capabilities", "restart", "contrast",
      "audit", "explore", "inspect", "simulate_host_var",
    ].map(Json::string),
  )
  out["revision_required"] = Json::array(
    [
      "activate", "edit", "confirm", "cancel", "dismiss", "dismiss_popover", "pop",
      "drop", "activate_row", "viewport", "resolve", "advance", "flush_storage",
      "capabilities", "flush_capabilities", "restart",
    ].map(Json::string),
  )
  out["matchers"] = Json::array(
    [
      "$exists", "$non_empty", "$contains", "$prefix", "$suffix", "$gte", "$lte",
      "$gt", "$lt", "$len", "$min_len", "$max_len", "$one_of",
    ].map(Json::string),
  )
  Json::object(out)
}
