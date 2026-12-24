///|
/// Standard error codes shared across all v1 host capabilities.
#derive(Eq, Debug)
pub(all) enum CapabilityErrorCode {
  Unsupported
  PermissionDenied
  Cancelled
  Unavailable
  Timeout
  InvalidInput
  IoError
}

///|
pub fn CapabilityErrorCode::as_wire(self : CapabilityErrorCode) -> String {
  match self {
    Unsupported => "unsupported"
    PermissionDenied => "permission_denied"
    Cancelled => "cancelled"
    Unavailable => "unavailable"
    Timeout => "timeout"
    InvalidInput => "invalid_input"
    IoError => "io_error"
  }
}

///|
pub fn CapabilityErrorCode::from_wire(code : String) -> CapabilityErrorCode {
  match code {
    "unsupported" => Unsupported
    "permission_denied" => PermissionDenied
    "cancelled" => Cancelled
    "unavailable" => Unavailable
    "timeout" => Timeout
    "invalid_input" => InvalidInput
    "io_error" => IoError
    _ => IoError
  }
}

///|
#derive(Eq, Debug)
pub(all) struct CapabilityError {
  code : CapabilityErrorCode
  message : String
  retryable : Bool
}

///|
pub fn CapabilityError::new(
  code : CapabilityErrorCode,
  message : String,
  retryable~ : Bool = false,
) -> CapabilityError {
  { code, message, retryable }
}

///|
/// Parse a v1 host capability response envelope:
/// - `{ "ok": true, "value": ... }`
/// - `{ "ok": false, "error": { "code": "...", "message": "...", "retryable": false } }`
pub fn parse_capability_result(raw : Json) -> Result[Json, CapabilityError] {
  match raw {
    { "ok": true, "value": value, .. } => Ok(value)
    { "ok": true, .. } => Ok(Json::null())
    { "ok": false, "error": { "code": String(code), .. } as err_obj, .. } => {
      let message = match err_obj {
        { "message": String(msg), .. } => msg
        _ => code
      }
      let retryable = match err_obj {
        { "retryable": true, .. } => true
        _ => false
      }
      Err({
        code: CapabilityErrorCode::from_wire(code),
        message,
        retryable,
      })
    }
    { "ok": false, "error": String(msg), .. } =>
      Err({ code: IoError, message: msg, retryable: false })
    _ =>
      Err({
        code: InvalidInput,
        message: "invalid capability response envelope",
        retryable: false,
      })
  }
}

///|
pub fn[Event] effect_secure_storage_get(
  key : String,
  on_result : (Result[String?, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect(
    "secure_storage.get",
    Json::object({ "key": Json::string(key) }),
    on_result=Some(fn(raw) {
      let parsed = match parse_capability_result(raw) {
        Ok({ "found": true, "value": String(v), .. }) => Ok(Some(v))
        Ok({ "found": false, .. }) => Ok(None)
        Ok(Null) => Ok(None)
        Ok(_) =>
          Err(
            CapabilityError::new(
              InvalidInput,
              "unexpected secure_storage.get payload",
            ),
          )
        Err(err) => Err(err)
      }
      on_result(parsed)
    }),
  )
}

///|
pub fn[Event] effect_secure_storage_set(
  key : String,
  value : String,
  on_result : (Result[Unit, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect(
    "secure_storage.set",
    Json::object({ "key": Json::string(key), "value": Json::string(value) }),
    on_result=Some(fn(raw) {
      match parse_capability_result(raw) {
        Ok(_) => on_result(Ok(()))
        Err(err) => on_result(Err(err))
      }
    }),
  )
}

///|
pub fn[Event] effect_secure_storage_remove(
  key : String,
  on_result : (Result[Unit, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect(
    "secure_storage.remove",
    Json::object({ "key": Json::string(key) }),
    on_result=Some(fn(raw) {
      match parse_capability_result(raw) {
        Ok(_) => on_result(Ok(()))
        Err(err) => on_result(Err(err))
      }
    }),
  )
}

///|
#derive(Eq, Debug)
pub(all) enum PermissionStatus {
  Granted
  Denied
  Undetermined
  Restricted
}

///|
pub fn PermissionStatus::from_wire(raw : String) -> PermissionStatus {
  match raw {
    "granted" => Granted
    "denied" => Denied
    "restricted" => Restricted
    _ => Undetermined
  }
}

///|
fn parse_permission_result(raw : Json) -> Result[PermissionStatus, CapabilityError] {
  match parse_capability_result(raw) {
    Ok({ "status": String(status), .. }) =>
      Ok(PermissionStatus::from_wire(status))
    Ok(_) =>
      Err(
        CapabilityError::new(
          InvalidInput,
          "unexpected permission response payload",
        ),
      )
    Err(err) => Err(err)
  }
}

///|
pub fn[Event] effect_permission_check(
  permission : String,
  on_result : (Result[PermissionStatus, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect(
    "permission.check",
    Json::object({ "permission": Json::string(permission) }),
    on_result=Some(fn(raw) { on_result(parse_permission_result(raw)) }),
  )
}

///|
pub fn[Event] effect_permission_request(
  permission : String,
  on_result : (Result[PermissionStatus, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect(
    "permission.request",
    Json::object({ "permission": Json::string(permission) }),
    on_result=Some(fn(raw) { on_result(parse_permission_result(raw)) }),
  )
}

///|
/// Declarative SSE / streaming HTTP subscription using the unified v1 envelope.
pub fn[Event] sub_http_stream(
  key : String,
  url : String,
  method_~ : String = "GET",
  headers~ : Map[String, String] = Map([]),
  body? : String,
  on_event : (Result[Json, CapabilityError]) -> Event?,
) -> Sub[Event] {
  let hdr_json : Map[String, Json] = Map([])
  for k, v in headers {
    hdr_json[k] = Json::string(v)
  }
  let payload : Map[String, Json] = {
    "url": Json::string(url),
    "method": Json::string(method_),
    "headers": Json::object(hdr_json),
  }
  if body is Some(b) {
    payload["body"] = Json::string(b)
  }
  sub(key, "http.stream", Json::object(payload), fn(raw) {
    on_event(parse_capability_result(raw))
  })
}

///|
pub fn[Event] effect_biometrics_authenticate(
  reason : String,
  allow_fallback~ : Bool = true,
  on_result : (Result[Bool, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect(
    "biometrics.authenticate",
    Json::object({
      "reason": Json::string(reason),
      "allow_fallback": Json::boolean(allow_fallback),
    }),
    on_result=Some(fn(raw) {
      let parsed = match parse_capability_result(raw) {
        Ok({ "authenticated": true, .. }) => Ok(true)
        Ok({ "authenticated": false, .. }) => Ok(false)
        Ok(_) =>
          Err(
            CapabilityError::new(
              InvalidInput,
              "unexpected biometrics.authenticate payload",
            ),
          )
        Err(err) => Err(err)
      }
      on_result(parsed)
    }),
  )
}

///|
pub fn[Event] effect_share(
  text? : String,
  url? : String,
  title? : String,
  on_result : (Result[Bool, CapabilityError]) -> Event?,
) -> Effect[Event] {
  let payload : Map[String, Json] = Map([])
  if text is Some(t) {
    payload["text"] = Json::string(t)
  }
  if url is Some(u) {
    payload["url"] = Json::string(u)
  }
  if title is Some(t) {
    payload["title"] = Json::string(t)
  }
  effect(
    "share.sheet",
    Json::object(payload),
    on_result=Some(fn(raw) {
      let parsed = match parse_capability_result(raw) {
        Ok({ "shared": true, .. }) => Ok(true)
        Ok({ "shared": false, .. }) => Ok(false)
        Ok(_) => Ok(true)
        Err(err) => Err(err)
      }
      on_result(parsed)
    }),
  )
}

///|
pub fn[Event] effect_file_picker_pick(
  mime_types? : String,
  multiple~ : Bool = false,
  on_result : (Result[Json, CapabilityError]) -> Event?,
) -> Effect[Event] {
  let payload : Map[String, Json] = { "multiple": Json::boolean(multiple) }
  if mime_types is Some(m) {
    payload["mime_types"] = Json::string(m)
  }
  effect(
    "file_picker.pick",
    Json::object(payload),
    on_result=Some(fn(raw) { on_result(parse_capability_result(raw)) }),
  )
}

///|
pub fn[Event] effect_notifications_schedule(
  id : String,
  title : String,
  body? : String,
  delay_ms~ : Int = 0,
  on_result : (Result[Unit, CapabilityError]) -> Event?,
) -> Effect[Event] {
  let payload : Map[String, Json] = {
    "id": Json::string(id),
    "title": Json::string(title),
    "delay_ms": Json::number(delay_ms.to_double()),
  }
  if body is Some(b) {
    payload["body"] = Json::string(b)
  }
  effect(
    "notifications.schedule",
    Json::object(payload),
    on_result=Some(fn(raw) {
      match parse_capability_result(raw) {
        Ok(_) => on_result(Ok(()))
        Err(err) => on_result(Err(err))
      }
    }),
  )
}

///|
pub fn[Event] effect_notifications_cancel(
  id : String,
  on_result : (Result[Unit, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect(
    "notifications.cancel",
    Json::object({ "id": Json::string(id) }),
    on_result=Some(fn(raw) {
      match parse_capability_result(raw) {
        Ok(_) => on_result(Ok(()))
        Err(err) => on_result(Err(err))
      }
    }),
  )
}
