///|
/// Outbound effect descriptor emitted by `init` or `update`.
///
/// The core never runs side effects directly; instead it emits typed
/// requests with an optional callback that maps the host's JSON result back
/// into an application event.
pub(all) struct Effect[Event] {
  kind : String
  payload : Json
  on_result : ((Json) -> Event?)?
}

///|
/// Wire representation of a newly emitted effect assigned a correlation `id`.
pub(all) struct EffectRequest {
  id : Int32
  kind : String
  payload : Json
  expects_result : Bool
}

///|
/// Diagnostic snapshot of an effect currently awaiting `resolve`.
pub(all) struct PendingEffectInfo {
  id : Int32
  kind : String
  payload : Json
}

///|
/// Pure return value of `init` and `update`: the next model plus any
/// outbound effects for the host shell to execute.
pub(all) struct UpdateResult[Model, Event] {
  model : Model
  effects : Array[Effect[Event]]
}

///|
pub fn[Model, Event] pure(model : Model) -> UpdateResult[Model, Event] {
  { model, effects: [], }
}

///|
pub fn[Model, Event] with_effects(
  model : Model,
  effects : Array[Effect[Event]],
) -> UpdateResult[Model, Event] {
  { model, effects, }
}

///|
pub fn[Model, Event] with_effect(
  model : Model,
  effect : Effect[Event],
) -> UpdateResult[Model, Event] {
  { model, effects: [effect], }
}

///|
pub fn[Event] effect(
  kind : String,
  payload : Json,
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  { kind, payload, on_result, }
}

///|
pub fn[Event] effect_storage_get(
  key : String,
  on_result : (Json) -> Event?,
) -> Effect[Event] {
  {
    kind: "storage.get",
    payload: Json::object({ "key": Json::string(key) }),
    on_result: Some(on_result),
  }
}

///|
pub fn[Event] effect_storage_set(
  key : String,
  value : String,
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  {
    kind: "storage.set",
    payload: Json::object({
      "key": Json::string(key),
      "value": Json::string(value),
    }),
    on_result,
  }
}

///|
pub fn[Event] effect_storage_remove(
  key : String,
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  {
    kind: "storage.remove",
    payload: Json::object({ "key": Json::string(key) }),
    on_result,
  }
}

///|
pub fn[Event] effect_timer_after(
  ms : Int32,
  on_result : (Json) -> Event?,
) -> Effect[Event] {
  {
    kind: "timer.after",
    payload: Json::object({ "ms": Json::number(ms.to_double()) }),
    on_result: Some(on_result),
  }
}

///|
pub fn[Event] effect_clipboard_write(
  text : String,
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  {
    kind: "clipboard.write",
    payload: Json::object({ "text": Json::string(text) }),
    on_result,
  }
}

///|
pub fn[Event] effect_http(
  http_method : String,
  url : String,
  headers~ : Map[String, String] = {},
  body~ : String? = None,
  on_result : (Json) -> Event?,
) -> Effect[Event] {
  let headers_obj : Map[String, Json] = Map([])
  for k, v in headers {
    headers_obj[k] = Json::string(v)
  }
  let payload : Map[String, Json] = {
    "method": Json::string(http_method),
    "url": Json::string(url),
    "headers": Json::object(headers_obj),
  }
  match body {
    Some(b) => payload["body"] = Json::string(b)
    None => ()
  }
  {
    kind: "http.request",
    payload: Json::object(payload),
    on_result: Some(on_result),
  }
}

///|
pub fn EffectRequest::to_json_value(self : EffectRequest) -> Json {
  Json::object({
    "id": Json::number(self.id.to_double()),
    "kind": Json::string(self.kind),
    "payload": self.payload,
    "expects_result": Json::boolean(self.expects_result),
  })
}

///|
pub fn PendingEffectInfo::to_json_value(self : PendingEffectInfo) -> Json {
  Json::object({
    "id": Json::number(self.id.to_double()),
    "kind": Json::string(self.kind),
    "payload": self.payload,
  })
}
