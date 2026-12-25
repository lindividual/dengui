///|
fn integer(raw : Json, low : Int32, high : Int32) -> Int32? {
  guard raw is Number(n, ..) &&
    n >= low.to_double() &&
    n <= high.to_double() &&
    n.to_int().to_double() == n else {
    return None
  }
  Some(n.to_int())
}

///|
fn safe_http_method(payload : Json) -> String? {
  guard payload is { "method": String(raw), .. } else { return None }
  let upper = raw.trim().to_upper().to_owned()
  match upper {
    "GET" | "POST" | "PUT" | "PATCH" | "DELETE" | "HEAD" | "OPTIONS" =>
      Some(upper)
    _ => None
  }
}

///|
fn safe_duration_ms(payload : Json) -> Double? {
  guard payload is { "ms": Number(ms, ..), .. } && ms >= 0.0 && ms.is_finite() else {
    return None
  }
  Some(ms)
}

///|
fn safe_permission_name(payload : Json) -> String? {
  guard payload is { "permission": String(raw), .. } else { return None }
  let trimmed = raw.trim().to_owned()
  if trimmed.is_empty() || trimmed.length() > 64 {
    return None
  }
  for c in trimmed {
    guard c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9' | '.' | '_' | '-') else {
      return None
    }
  }
  Some(trimmed)
}

///|
fn safe_delay_ms(payload : Json) -> Double? {
  guard payload is { "delay_ms": Number(ms, ..), .. } &&
    ms >= 0.0 &&
    ms.is_finite() else {
    return None
  }
  Some(ms)
}

///|
fn[Model, Event] Driver::requests(
  self : Driver[Model, Event],
  input : Json,
) -> Json {
  guard input is Object(fields) &&
    integer(fields.get("offset").unwrap_or(0), 0, 2147483647) is Some(offset) &&
    integer(fields.get("limit").unwrap_or(20), 1, 100) is Some(limit) else {
    return self.error("expected nonnegative offset and limit in 1..100")
  }
  let type_filter = match fields.get("type") {
    None => None
    Some(String("effect" | "subscription" as t)) => Some(t)
    _ => return self.error("expected request type 'effect' or 'subscription'")
  }
  let kind_filter = match fields.get("kind") {
    None => None
    Some(String(k)) if k.trim() != "" => Some(k)
    _ => return self.error("expected a nonempty request kind")
  }
  let effects = self.core.pending_effects()
  let subs = self.core.active_subscriptions()
  let filtered : Array[Json] = []
  let mut e = 0
  let mut s = 0
  while e < effects.length() || s < subs.length() {
    if s == subs.length() ||
      (e < effects.length() && effects[e].id < subs[s].id) {
      let x = effects[e]
      e += 1
      if type_filter is Some("subscription") ||
        (kind_filter is Some(k) && x.kind != k) {
        continue
      }
      let entry : Map[String, Json] = {
        "id": Json(x.id),
        "kind": Json(x.kind),
        "type": "effect",
      }
      if self.core.request_timeout_id(x.id) is Some(tid) {
        entry["timeout_id"] = Json(tid)
      }
      if self.core.request_parent_id(x.id) is Some(pid) {
        entry["parent_id"] = Json(pid)
      }
      if x.kind == "timer.after" && safe_duration_ms(x.payload) is Some(ms) {
        entry["ms"] = Json(ms)
      }
      if x.kind is ("http.request" | "http.upload" | "http.download") &&
        safe_http_method(x.payload) is Some(http_method) {
        entry["method"] = Json(http_method)
      }
      if x.kind is ("permission.check" | "permission.request") &&
        safe_permission_name(x.payload) is Some(perm) {
        entry["permission"] = Json(perm)
      }
      if x.kind == "notifications.schedule" &&
        safe_delay_ms(x.payload) is Some(delay_ms) {
        entry["delay_ms"] = Json(delay_ms)
      }
      if x.kind == "file_picker.pick" &&
        x.payload is { "multiple": True | False as mult, .. } {
        entry["multiple"] = mult
      }
      filtered.push(Json::object(entry))
    } else {
      let x = subs[s]
      s += 1
      if type_filter is Some("effect") ||
        (kind_filter is Some(k) && x.kind != k) {
        continue
      }
      let entry : Map[String, Json] = {
        "id": Json(x.id),
        "kind": Json(x.kind),
        "type": "subscription",
      }
      if x.kind == "interval" && safe_duration_ms(x.payload) is Some(ms) {
        entry["ms"] = Json(ms)
      }
      if x.kind == "http.stream" &&
        safe_http_method(x.payload) is Some(http_method) {
        entry["method"] = Json(http_method)
      }
      filtered.push(Json::object(entry))
    }
  }
  let total = filtered.length()
  let items : Array[Json] = []
  let start = offset.min(total)
  let end = (start + limit).min(total)
  for idx in start..<end {
    items.push(filtered[idx])
  }
  let state = self.session.command({ "cmd": "state" })
  if state is Object(out) {
    out["items"] = Json::array(items)
    out["offset"] = Json(offset)
    out["total"] = Json(total)
    out["next_offset"] = if end < total { Json(end) } else { Json::null() }
  }
  state
}

///|
// Settled describes outstanding work, not historical safety. A conflict
fn[Model, Event] Driver::audit_fields(
  self : Driver[Model, Event],
  out : Map[String, Json],
) -> Unit {
  out["passed"] = Json(self.conflict_count == 0L)
  out["settled"] = Json(self.pending == 0)
  out["pending_effects"] = Json(self.pending)
  out["active_subscriptions"] = Json(self.subscriptions)
  out["conflict_count"] = Json(self.conflict_count.to_double())
  out["conflicts"] = Json(self.conflicts)
  let inspected = self.session.inspect_ui()
  if inspected is { "effects": Array(effects), .. } && !effects.is_empty() {
    out["effects"] = Json::array(effects)
  }
  if inspected is { "custom_slots": Array(slots), .. } && !slots.is_empty() {
    out["custom_slots"] = Json::array(slots)
    let mut missing = 0
    for slot in slots {
      if slot is { "has_fallback": false, .. } {
        missing += 1
      }
    }
    if missing > 0 {
      out["missing_custom_slot_fallbacks"] = Json(missing)
    }
  }
  if self.strings is Some(spec) {
    if self.core.slice_raw(self.key) is Some(raw) {
      let parsed = @json.parse(raw) catch { _ => Json::null() }
      if @ui.UiScreen::from_json_value(parsed) is Ok(screen) {
        let missing_keys : Array[String] = []
        for key in @ui.collect_i18n_keys(screen) {
          if spec.find_entry(key) is None && !missing_keys.contains(key) {
            missing_keys.push(key)
          }
        }
        if !missing_keys.is_empty() {
          missing_keys.sort_by(fn(a, b) { a.lexical_compare(b) })
          out["missing_i18n_keys"] = Json::array(missing_keys.map(Json::string))
          out["passed"] = Json(false)
        }
      }
    }
  }
}
