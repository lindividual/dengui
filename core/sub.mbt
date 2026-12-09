///|
/// Declarative long-lived host subscriptions (WebSockets, intervals, network
/// reachability, etc.). `AppSpec::subscriptions(model, env)` declares which
/// subscriptions should be active right now; the core reconciles them by `key`
/// and emits `SubOp::Start` / `SubOp::Stop` deltas on `StepResult`.
pub(all) struct Sub[Event] {
  key : String
  kind : String
  payload : Json
  on_event : (Json) -> Event?
}

///|
pub fn[A, B] Sub::map(self : Sub[A], f : (A) -> B) -> Sub[B] {
  let mapper = self.on_event
  {
    key: self.key,
    kind: self.kind,
    payload: self.payload,
    on_event: fn(json) {
      match mapper(json) {
        Some(ev) => Some(f(ev))
        None => None
      }
    },
  }
}

///|
/// Prefix a subscription's key (`prefix:key`) when lifting a child feature's
/// subscriptions into a parent core.
pub fn[Event] Sub::prefix_key(self : Sub[Event], prefix : String) -> Sub[Event] {
  if prefix == "" {
    self
  } else {
    { ..self, key: prefix + ":" + self.key, }
  }
}

///|
pub fn[Event] sub(
  key : String,
  kind : String,
  payload : Json,
  on_event : (Json) -> Event?,
) -> Sub[Event] {
  { key, kind, payload, on_event, }
}

///|
pub fn[Event] sub_websocket(
  key : String,
  url : String,
  headers~ : Map[String, String] = Map([]),
  on_event : (Json) -> Event?,
) -> Sub[Event] {
  let headers_obj : Map[String, Json] = Map([])
  for k, v in headers {
    headers_obj[k] = Json::string(v)
  }
  {
    key,
    kind: "ws",
    payload: Json::object({
      "url": Json::string(url),
      "headers": Json::object(headers_obj),
    }),
    on_event,
  }
}

///|
pub fn[Event] sub_interval(
  key : String,
  ms : Int32,
  on_event : (Json) -> Event?,
) -> Sub[Event] {
  {
    key,
    kind: "interval",
    payload: Json::object({ "ms": Json::number(ms.to_double()) }),
    on_event,
  }
}

///|
pub fn[Event] sub_network(
  key : String,
  on_event : (Json) -> Event?,
) -> Sub[Event] {
  { key, kind: "network", payload: Json::object(Map([])), on_event, }
}

///|
pub(all) enum SubOp {
  Start(id~ : Int32, key~ : String, kind~ : String, payload~ : Json)
  Stop(id~ : Int32, key~ : String)
}

///|
pub fn SubOp::to_json_value(self : SubOp) -> Json {
  match self {
    Start(id~, key~, kind~, payload~) =>
      Json::object({
        "op": Json::string("start"),
        "id": Json::number(id.to_double()),
        "key": Json::string(key),
        "kind": Json::string(kind),
        "payload": payload,
      })
    Stop(id~, key~) =>
      Json::object({
        "op": Json::string("stop"),
        "id": Json::number(id.to_double()),
        "key": Json::string(key),
      })
  }
}

///|
pub(all) struct ActiveSubInfo {
  id : Int32
  key : String
  kind : String
  payload : Json
}

///|
pub fn ActiveSubInfo::to_json_value(self : ActiveSubInfo) -> Json {
  Json::object({
    "id": Json::number(self.id.to_double()),
    "key": Json::string(self.key),
    "kind": Json::string(self.kind),
    "payload": self.payload,
  })
}
