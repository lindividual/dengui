///|
fn parse_capability_list(raw : Json) -> Result[Array[String], String] {
  guard raw is Array(items) else {
    return Err("expected array of capability strings")
  }
  let out : Array[String] = []
  for item in items {
    guard item is String(s) else { return Err("expected capability strings") }
    let trimmed = s.trim().to_owned()
    if trimmed != "" {
      out.push(trimmed)
    }
  }
  Ok(out)
}

///|
fn cap_ok(value : Json) -> Json {
  Json::object({ "ok": true, "value": value })
}

///|
fn cap_err(code : String, message : String, retryable~ : Bool = false) -> Json {
  Json::object({
    "ok": false,
    "error": Json::object({
      "code": Json::string(code),
      "message": Json::string(message),
      "retryable": Json::boolean(retryable),
    }),
  })
}

///|
fn is_valid_capability_url(raw : String) -> Bool {
  let trimmed = raw.trim().to_owned()
  let lower = trimmed.to_lower()
  lower.has_prefix("http://") ||
  lower.has_prefix("https://") ||
  lower.has_prefix("mailto:") ||
  lower.has_prefix("tel:")
}

///|
fn[Model, Event] Driver::capabilities_cmd(
  self : Driver[Model, Event],
  input : Json,
) -> Json {
  guard input is Object(fields) else {
    return self.error("expected capabilities object")
  }
  if fields.get("set") is Some(raw_caps) {
    let caps = match parse_capability_list(raw_caps) {
      Ok(list) => list
      Err(msg) => return self.error(msg)
    }
    let env = self.core.environment().with_capabilities(caps)
    if self.present(self.core.set_env(env)) is Err(msg) {
      return self.error(msg)
    }
  }
  if fields.get("permissions") is Some(raw_perms) {
    guard raw_perms is Object(perms) else {
      return self.error("expected permissions object")
    }
    for name, val in perms {
      guard val
        is String(
          "granted"
          | "denied"
          | "undetermined"
          | "restricted" as status,
        ) else {
        return self.error("invalid permission status for " + name)
      }
      self.mock_permissions[name] = status
    }
  }
  if fields.get("biometrics") is Some(raw_bio) {
    guard raw_bio
      is String(
        "authenticated"
        | "denied"
        | "cancelled"
        | "unavailable"
        | "unsupported" as mode,
      ) else {
      return self.error("invalid biometrics mock mode")
    }
    self.mock_biometrics = mode
  }
  if fields.contains("clipboard") {
    match fields.get("clipboard") {
      Some(Null) => self.mock_clipboard = None
      Some(String(text)) => self.mock_clipboard = Some(text)
      _ => return self.error("expected string or null for clipboard")
    }
  }
  let state = self.session.command({ "cmd": "state" })
  if state is Object(out) {
    out["capabilities"] = Json::array(
      self.core.environment().capabilities.map(Json::string),
    )
    out["biometrics"] = Json::string(self.mock_biometrics)
  }
  state
}

///|
fn[Model, Event] Driver::simulate_capability_reply(
  self : Driver[Model, Event],
  kind : String,
  payload : Json,
) -> Json? {
  let declared = self.core.environment().capabilities
  let handled_kind = kind
    is ("secure_storage.get"
    | "secure_storage.set"
    | "secure_storage.remove"
    | "permission.check"
    | "permission.request"
    | "biometrics.authenticate"
    | "clipboard.read"
    | "url.open"
    | "share.sheet"
    | "notifications.schedule"
    | "notifications.cancel")
  if !handled_kind {
    return None
  }
  if !declared.is_empty() && !declared.contains(kind) {
    return Some(
      cap_err("unsupported", "capability not enabled in driver: " + kind),
    )
  }
  match kind {
    "secure_storage.get" =>
      match payload {
        { "key": String(k), .. } if !k.is_empty() =>
          match self.secure_records.get(k) {
            Some(v) =>
              Some(
                cap_ok(
                  Json::object({ "found": true, "value": Json::string(v) }),
                ),
              )
            None =>
              Some(
                cap_ok(Json::object({ "found": false, "value": Json::null() })),
              )
          }
        _ => Some(cap_err("invalid_input", "missing key"))
      }
    "secure_storage.set" =>
      match payload {
        { "key": String(k), "value": String(v), .. } if !k.is_empty() => {
          self.secure_records[k] = v
          Some(cap_ok(Json::object({ "saved": true })))
        }
        _ => Some(cap_err("invalid_input", "missing key or value"))
      }
    "secure_storage.remove" =>
      match payload {
        { "key": String(k), .. } if !k.is_empty() => {
          self.secure_records.remove(k)
          Some(cap_ok(Json::object({ "removed": true })))
        }
        _ => Some(cap_err("invalid_input", "missing key"))
      }
    "permission.check" | "permission.request" =>
      match payload {
        { "permission": String(name), .. } if !name.is_empty() => {
          let status = self.mock_permissions.get(name).unwrap_or("undetermined")
          Some(cap_ok(Json::object({ "status": Json::string(status) })))
        }
        _ => Some(cap_err("invalid_input", "missing permission"))
      }
    "biometrics.authenticate" =>
      match self.mock_biometrics {
        "authenticated" => Some(cap_ok(Json::object({ "authenticated": true })))
        "denied" =>
          Some(cap_err("permission_denied", "biometrics authentication denied"))
        "cancelled" =>
          Some(cap_err("cancelled", "biometrics authentication cancelled"))
        "unavailable" => Some(cap_err("unavailable", "biometrics unavailable"))
        _ => Some(cap_err("unsupported", "biometrics unsupported"))
      }
    "clipboard.read" =>
      match self.mock_clipboard {
        Some(text) =>
          Some(
            cap_ok(Json::object({ "found": true, "text": Json::string(text) })),
          )
        None =>
          Some(cap_ok(Json::object({ "found": false, "text": Json::null() })))
      }
    "url.open" =>
      match payload {
        { "url": String(url), .. } if is_valid_capability_url(url) =>
          Some(cap_ok(Json::object({ "opened": true })))
        _ => Some(cap_err("invalid_input", "unsupported or invalid url scheme"))
      }
    "share.sheet" => Some(cap_ok(Json::object({ "shared": true })))
    "notifications.schedule" =>
      match payload {
        { "id": String(id), "title": String(title), .. } if !id.is_empty() &&
          !title.is_empty() => Some(cap_ok(Json::object({ "scheduled": true })))
        _ => Some(cap_err("invalid_input", "missing id or title"))
      }
    "notifications.cancel" =>
      match payload {
        { "id": String(id), .. } if !id.is_empty() =>
          Some(cap_ok(Json::object({ "cancelled": true })))
        _ => Some(cap_err("invalid_input", "missing id"))
      }
    _ => None
  }
}

///|
fn[Model, Event] Driver::flush_capabilities(
  self : Driver[Model, Event],
  input : Json,
) -> Json {
  guard input is Object(fields) &&
    integer(fields.get("max_steps").unwrap_or(1000), 1, 10000) is Some(limit) else {
    return self.error("expected max_steps in 1..10000")
  }
  let mut processed = 0
  while processed < limit {
    let pending = self.core.pending_effects()
    let mut picked : @core.PendingEffectInfo? = None
    for eff in pending {
      if self.simulate_capability_reply(eff.kind, eff.payload) is Some(_) {
        picked = Some(eff)
        break
      }
    }
    guard picked is Some(eff) else { break }
    let reply = match self.simulate_capability_reply(eff.kind, eff.payload) {
      Some(r) => r
      None => break
    }
    let step = match self.core.resolve_checked(eff.id, kind=eff.kind, reply) {
      Ok(s) => s
      Err(msg) => return self.error(msg)
    }
    processed += 1
    if self.present(step, resolved=eff.id) is Err(msg) {
      return self.error(msg)
    }
  }
  let state = self.session.command({ "cmd": "state" })
  if state is Object(out) {
    out["processed"] = Json(processed)
  }
  state
}
