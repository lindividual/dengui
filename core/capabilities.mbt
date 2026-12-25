///|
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
  { code, message, retryable, }
}

///|
pub fn parse_capability_result(raw : Json) -> Result[Json, CapabilityError] {
  match raw {
    { "ok": true, "value": value, .. } => Ok(value)
    { "ok": true, .. } => Ok(Json::null())
    { "ok": false, "error": { "code": String(code), .. } as err_obj, .. } => {
      let message = match err_obj {
        { "message": String(msg), .. } => msg
        _ => code
      }
      let retryable = err_obj is { "retryable": true, .. }
      Err({ code: CapabilityErrorCode::from_wire(code), message, retryable, })
    }
    { "ok": false, "error": String(msg), .. } =>
      Err({ code: IoError, message: msg, retryable: false, })
    _ =>
      Err(
        CapabilityError::new(
          InvalidInput,
          "invalid capability response envelope",
        ),
      )
  }
}

///|
fn[Event] cap_effect_unit(
  kind : String,
  payload : Json,
  on_result : (Result[Unit, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect(
    kind,
    payload,
    on_result=Some(raw => on_result(parse_capability_result(raw).map(_ => ()))),
  )
}

///|
fn cap_stream_payload(
  url : String,
  method_ : String,
  headers : Map[String, String],
  body : String?,
) -> Json {
  let payload : Map[String, Json] = {
    "url": Json(url),
    "method": Json(method_),
    "headers": headers_to_json(headers),
  }
  if body is Some(b) {
    payload["body"] = Json(b)
  }
  Json::object(payload)
}

///|
pub fn[Event] effect_secure_storage_get(
  key : String,
  on_result : (Result[String?, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect(
    "secure_storage.get",
    { "key": Json(key) },
    on_result=Some(raw => {
      let parsed = parse_capability_result(raw).bind(val => {
        match val {
          { "found": true, "value": String(v), .. } => Ok(Some(v))
          { "found": false, .. } | Null => Ok(None)
          _ =>
            Err(
              CapabilityError::new(
                InvalidInput,
                "unexpected secure_storage.get payload",
              ),
            )
        }
      })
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
  cap_effect_unit(
    "secure_storage.set",
    { "key": Json(key), "value": Json(value) },
    on_result,
  )
}

///|
pub fn[Event] effect_secure_storage_remove(
  key : String,
  on_result : (Result[Unit, CapabilityError]) -> Event?,
) -> Effect[Event] {
  cap_effect_unit("secure_storage.remove", { "key": Json(key) }, on_result)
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
fn parse_permission_result(
  raw : Json,
) -> Result[PermissionStatus, CapabilityError] {
  parse_capability_result(raw).bind(val => {
    match val {
      { "status": String(status), .. } =>
        Ok(PermissionStatus::from_wire(status))
      _ =>
        Err(
          CapabilityError::new(
            InvalidInput,
            "unexpected permission response payload",
          ),
        )
    }
  })
}

///|
pub fn[Event] effect_permission_check(
  permission : String,
  on_result : (Result[PermissionStatus, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect(
    "permission.check",
    { "permission": Json(permission) },
    on_result=Some(raw => on_result(parse_permission_result(raw))),
  )
}

///|
pub fn[Event] effect_permission_request(
  permission : String,
  on_result : (Result[PermissionStatus, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect(
    "permission.request",
    { "permission": Json(permission) },
    on_result=Some(raw => on_result(parse_permission_result(raw))),
  )
}

///|
pub fn[Event] sub_http_stream(
  key : String,
  url : String,
  method_~ : String = "GET",
  headers~ : Map[String, String] = Map([]),
  body? : String,
  on_event : (Result[Json, CapabilityError]) -> Event?,
) -> Sub[Event] {
  sub_capability(
    key,
    "http.stream",
    cap_stream_payload(url, method_, headers, body),
    on_event,
  )
}

///|
pub fn[Event] effect_biometrics_authenticate(
  reason : String,
  allow_fallback~ : Bool = true,
  on_result : (Result[Bool, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect(
    "biometrics.authenticate",
    { "reason": Json(reason), "allow_fallback": Json(allow_fallback) },
    on_result=Some(raw => {
      let parsed = parse_capability_result(raw).bind(val => {
        match val {
          { "authenticated": true, .. } => Ok(true)
          { "authenticated": false, .. } => Ok(false)
          _ =>
            Err(
              CapabilityError::new(
                InvalidInput,
                "unexpected biometrics.authenticate payload",
              ),
            )
        }
      })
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
    payload["text"] = Json(t)
  }
  if url is Some(u) {
    payload["url"] = Json(u)
  }
  if title is Some(t) {
    payload["title"] = Json(t)
  }
  effect(
    "share.sheet",
    Json::object(payload),
    on_result=Some(raw => {
      on_result(
        parse_capability_result(raw).map(val => {
          !(val is { "shared": false, .. })
        }),
      )
    }),
  )
}

///|
pub fn[Event] effect_file_picker_pick(
  mime_types? : String,
  multiple~ : Bool = false,
  on_result : (Result[Json, CapabilityError]) -> Event?,
) -> Effect[Event] {
  let payload : Map[String, Json] = { "multiple": Json(multiple) }
  if mime_types is Some(m) {
    payload["mime_types"] = Json(m)
  }
  effect_capability("file_picker.pick", Json::object(payload), on_result)
}

///|
pub fn[Event] effect_notifications_schedule(
  id : String,
  title : String,
  body? : String,
  delay_ms~ : Int32 = 0,
  on_result : (Result[Unit, CapabilityError]) -> Event?,
) -> Effect[Event] {
  let payload : Map[String, Json] = {
    "id": Json(id),
    "title": Json(title),
    "delay_ms": Json(delay_ms.to_double()),
  }
  if body is Some(b) {
    payload["body"] = Json(b)
  }
  cap_effect_unit("notifications.schedule", Json::object(payload), on_result)
}

///|
pub fn[Event] effect_notifications_cancel(
  id : String,
  on_result : (Result[Unit, CapabilityError]) -> Event?,
) -> Effect[Event] {
  cap_effect_unit("notifications.cancel", { "id": Json(id) }, on_result)
}

///|
pub fn[Event] effect_capability(
  kind : String,
  payload : Json,
  on_result : (Result[Json, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect(
    kind,
    payload,
    on_result=Some(raw => on_result(parse_capability_result(raw))),
  )
}

///|
pub fn[Event] sub_capability(
  key : String,
  kind : String,
  payload : Json,
  on_event : (Result[Json, CapabilityError]) -> Event?,
) -> Sub[Event] {
  sub(key, kind, payload, raw => on_event(parse_capability_result(raw)))
}

///|
#derive(Eq, Debug)
pub(all) enum HttpStreamEvent {
  Message(event~ : String, data~ : String, id~ : String?)
  Done
}

///|
pub fn parse_http_stream_event(
  raw : Json,
) -> Result[HttpStreamEvent, CapabilityError] {
  parse_capability_result(raw).bind(val => {
    match val {
      { "done": true, .. } => Ok(Done)
      { "data": String(data), .. } as obj => {
        let event = match obj {
          { "event": String(ev), .. } if ev != "" => ev
          _ => "message"
        }
        let id = match obj {
          { "id": String(s), .. } => Some(s)
          _ => None
        }
        Ok(Message(event~, data~, id~))
      }
      _ =>
        Err(
          CapabilityError::new(
            InvalidInput,
            "unexpected http.stream event payload",
          ),
        )
    }
  })
}

///|
pub fn[Event] sub_http_stream_typed(
  key : String,
  url : String,
  method_~ : String = "GET",
  headers~ : Map[String, String] = Map([]),
  body? : String,
  on_event : (Result[HttpStreamEvent, CapabilityError]) -> Event?,
) -> Sub[Event] {
  sub(key, "http.stream", cap_stream_payload(url, method_, headers, body), raw => {
    on_event(parse_http_stream_event(raw))
  })
}

///|
#derive(Eq, Debug)
pub(all) struct PickedFile {
  name : String
  uri : String
  mime_type : String?
  size_bytes : Int64?
}

///|
fn parse_picked_files(raw : Json) -> Result[Array[PickedFile], CapabilityError] {
  parse_capability_result(raw).bind(val => {
    guard val is { "files": Array(items), .. } else {
      return Err(
        CapabilityError::new(
          InvalidInput,
          "unexpected file_picker.pick payload",
        ),
      )
    }
    let out : Array[PickedFile] = []
    for item in items {
      guard item is Object(obj) else {
        return Err(
          CapabilityError::new(
            InvalidInput,
            "invalid file entry in file_picker.pick payload",
          ),
        )
      }
      let name = match obj.get("name") {
        Some(String(s)) => s
        _ => ""
      }
      let uri = match obj.get("uri") {
        Some(String(s)) => s
        _ => ""
      }
      let mime_type = match obj.get("mime_type") {
        Some(String(s)) => Some(s)
        _ => None
      }
      let size_bytes = match obj.get("size_bytes") {
        Some(Number(n, ..)) if n >= 0.0 && n.is_finite() => Some(n.to_int64())
        _ => None
      }
      out.push({ name, uri, mime_type, size_bytes, })
    }
    Ok(out)
  })
}

///|
pub fn[Event] effect_file_picker_pick_typed(
  mime_types? : String,
  multiple~ : Bool = false,
  on_result : (Result[Array[PickedFile], CapabilityError]) -> Event?,
) -> Effect[Event] {
  let payload : Map[String, Json] = { "multiple": Json(multiple) }
  if mime_types is Some(m) {
    payload["mime_types"] = Json(m)
  }
  effect(
    "file_picker.pick",
    Json::object(payload),
    on_result=Some(raw => on_result(parse_picked_files(raw))),
  )
}

///|
pub fn[Event] effect_clipboard_read(
  on_result : (Result[String?, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect(
    "clipboard.read",
    Json::empty_object(),
    on_result=Some(raw => {
      let parsed = parse_capability_result(raw).bind(val => {
        match val {
          { "found": true, "text": String(t), .. }
          | { "text": String(t), .. } => Ok(Some(t))
          { "found": false, .. } | Null => Ok(None)
          _ =>
            Err(
              CapabilityError::new(
                InvalidInput,
                "unexpected clipboard.read payload",
              ),
            )
        }
      })
      on_result(parsed)
    }),
  )
}

///|
pub fn[Event] effect_open_url(
  url : String,
  on_result : (Result[Bool, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect(
    "url.open",
    { "url": Json(url) },
    on_result=Some(raw => {
      on_result(
        parse_capability_result(raw).map(val => {
          !(val is { "opened": false, .. })
        }),
      )
    }),
  )
}

///|
pub fn[Event] effect_apple_sign_in(
  on_result : (Result[Json, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect_capability("auth.apple_signin", Json::empty_object(), on_result)
}

///|
pub fn[Event] effect_google_sign_in(
  on_result : (Result[Json, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect_capability("auth.google_signin", Json::empty_object(), on_result)
}

///|
pub fn[Event] effect_photo_pick(
  on_result : (Result[Json, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect_capability("photos.pick", Json::empty_object(), on_result)
}

///|
pub fn[Event] effect_iap_purchase(
  product_id : String,
  on_result : (Result[Json, CapabilityError]) -> Event?,
) -> Effect[Event] {
  effect_capability(
    "iap.purchase",
    { "product_id": Json(product_id) },
    on_result,
  )
}
