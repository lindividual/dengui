///|
// Emit a command for the public session protocol. Never derive a command
// from the application's event or copy a field's current value into it.
fn action_entry(
  role : String,
  label : UiText?,
  command : Map[String, Json],
  selected? : Bool,
  confirm? : UiConfirm,
  destructive? : Bool,
) -> Json {
  let result : Map[String, Json] = {
    "role": Json(role),
    "label": opt_text_to_json(label),
    "command": Json::object(command),
  }
  if selected is Some(value) {
    result["selected"] = Json(value)
  }
  if confirm is Some(dialog) {
    result["requires_confirmation"] = true
    result["destructive"] = Json(dialog.destructive)
  } else if destructive is Some(value) {
    result["destructive"] = Json(value)
  }
  if command.get("cmd") == Some("edit") {
    result["needs_value"] = true
  }
  Json::object(result)
}

///|
// Discovery and execution use the same rule. A selected toggle or
// destination can still act, while selecting the same option is a no-op.
fn Target::unavailable(self : Target) -> String? {
  if self.disabled {
    Some("disabled control: ")
  } else if self.role == "option" && self.selected == Some(true) {
    Some("option already selected: ")
  } else {
    None
  }
}

///|
fn Target::entry(
  self : Target,
  id : String,
  option : String?,
  rev : Json,
) -> Json {
  let command : Map[String, Json] = { "id": Json(id), "rev": rev }
  if option is Some(value) {
    command["option"] = Json(value)
  }
  let confirm = match self.binding {
    Trigger(action) => {
      command["cmd"] = "activate"
      action.confirm
    }
    Input(_) => {
      command["cmd"] = "edit"
      None
    }
  }
  action_entry(
    self.role,
    Some(self.label),
    command,
    selected?=self.selected,
    confirm?,
  )
}

///|
// Keep action discovery independent of the size of indexed data. Explicit
// source requests take the bounded page path and retain source offsets.
fn UiSession::actions(
  self : UiSession,
  input : Map[String, Json],
  read_page : ((String, Int32, Int32, Int32?) -> Result[Json, String])?,
) -> Result[Json, String] {
  guard self.screen is Some(_) else { return Err("no screen presented") }
  let rev = Json(self.revision.to_double())
  if input.get("rev") is Some(given) && given != rev {
    return Err("stale UI revision")
  }
  if input.contains("key") {
    if input.contains("role") || input.contains("id") {
      return Err("row actions use source offsets without control filters")
    }
    return self.row_page(input, read_page, actions=true)
  }
  if input.contains("generation") {
    return Err("row generation requires a source key")
  }
  guard row_number(input.get("offset").unwrap_or(0), 0, 2147483647)
    is Some(offset) &&
    row_number(input.get("limit").unwrap_or(20), 1, 100) is Some(limit) else {
    return Err("invalid action range")
  }
  let role = input.get("role")
  let id = input.get("id")
  for filter in [role, id] {
    if filter is Some(value) {
      guard value is String(s) && s.trim() != "" else {
        return Err("expected a nonempty action filter")
      }
    }
  }
  let items : Array[Json] = []
  let mut total = 0
  let in_range = fn(kind : String, name : String?) -> Bool {
    if (role is Some(r) && r != Json(kind)) ||
      (id is Some(v) && v != opt_to_json(name)) {
      return false
    }
    total += 1
    total > offset && items.length() < limit
  }
  let labels = match self.layout {
    Some(page) => page.labels
    None => None
  }
  if self.pending is Some({ action: { confirm: Some(dialog), .. }, .. }) {
    if in_range("cancel", None) {
      let cancel = match dialog.cancel_label {
        Some(_) as label => label
        None => labels.map(l => UiText::Literal(l.cancel))
      }
      items.push(
        action_entry("cancel", cancel, { "cmd": "cancel", "rev": rev }),
      )
    }
    if in_range("confirm", None) {
      items.push(
        action_entry(
          "confirm",
          Some(dialog.confirm_label),
          { "cmd": "confirm", "rev": rev },
          destructive=dialog.destructive,
        ),
      )
    }
  } else {
    if self.sheet is Some(_) && in_range("dismiss", None) {
      items.push(
        action_entry("dismiss", labels.map(l => UiText::Literal(l.done)), {
          "cmd": "dismiss",
          "rev": rev,
        }),
      )
    }
    if self.sheet is None && self.layout is Some({ popover: Some(_), .. }) &&
      in_range("dismiss_popover", None) {
      items.push(
        action_entry(
          "dismiss_popover",
          labels.map(l => UiText::Literal(l.done)),
          { "cmd": "dismiss_popover", "rev": rev },
        ),
      )
    }
    if self.sheet is None &&
      self.layout is Some({ popover: None, nav_stack: Some(ns), .. }) &&
      !ns.entries.is_empty() &&
      in_range("pop", None) {
      items.push(
        action_entry("pop", Some(UiText::key("app.back")), {
          "cmd": "pop",
          "rev": rev,
        }),
      )
    }
    for key, target in self.targets {
      if target.unavailable() is None && in_range(target.role, Some(key.0)) {
        items.push(target.entry(key.0, key.1, rev))
      }
    }
  }
  let out = self.state()
  out["items"] = Json::array(items)
  out["offset"] = Json(offset)
  out["total"] = Json(total)
  let end = offset + items.length()
  out["next_offset"] = if end < total { Json(end) } else { Json::null() }
  Ok(Json::object(out))
}
