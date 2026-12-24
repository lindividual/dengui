///|
pub(all) struct Effect[Event] {
  kind : String
  payload : Json
  on_result : ((Json) -> Event?)?
  cancel_key : String?
  timeout : (Int32, () -> Event?)?
  next_effect : ((Json) -> Effect[Event]?)?
}

///|
pub fn[A, B] Effect::map(self : Effect[A], f : (A) -> B) -> Effect[B] {
  let on_result = match self.on_result {
    Some(mapper) =>
      Some(fn(json) {
        match mapper(json) {
          Some(ev) => Some(f(ev))
          None => None
        }
      })
    None => None
  }
  let timeout = match self.timeout {
    Some((ms, on_to)) =>
      Some(
        (
          ms,
          fn() {
            match on_to() {
              Some(ev) => Some(f(ev))
              None => None
            }
          },
        ),
      )
    None => None
  }
  let next_effect = match self.next_effect {
    Some(next) =>
      Some(fn(res) {
        match next(res) {
          Some(follow) => Some(follow.map(f))
          None => None
        }
      })
    None => None
  }
  {
    kind: self.kind,
    payload: self.payload,
    on_result,
    cancel_key: self.cancel_key,
    timeout,
    next_effect,
  }
}

///|
pub fn[Event] Effect::with_key(
  self : Effect[Event],
  key : String,
) -> Effect[Event] {
  { ..self, cancel_key: Some(key), }
}

///|
pub fn[Event] Effect::with_timeout(
  self : Effect[Event],
  ms : Int32,
  on_timeout : () -> Event?,
) -> Effect[Event] {
  { ..self, timeout: Some((ms, on_timeout)), }
}

///|
pub fn[Event] Effect::then_effect(
  self : Effect[Event],
  next : (Json) -> Effect[Event]?,
) -> Effect[Event] {
  match self.next_effect {
    Some(prev) =>
      {
        ..self,
        next_effect: Some(fn(res) {
          match prev(res) {
            Some(follow) => Some(follow.then_effect(next))
            None => next(res)
          }
        }),
      }
    None => { ..self, next_effect: Some(next), }
  }
}

///|
pub fn[Event] effect_sequence(
  effects : Array[Effect[Event]],
  stop_on_error~ : Bool = true,
) -> Effect[Event]? {
  if effects.length() == 0 {
    return None
  }
  let mut chain = effects[effects.length() - 1]
  let mut idx = effects.length() - 2
  while idx >= 0 {
    let head = effects[idx]
    let tail = chain
    chain = head.then_effect(fn(res) {
      if stop_on_error {
        match res {
          Object(obj) =>
            match obj.get("ok") {
              Some(False) => return None
              _ => ()
            }
          _ => ()
        }
      }
      Some(tail)
    })
    idx = idx - 1
  }
  Some(chain)
}

///|
pub fn[Event] Effect::prefix_key(
  self : Effect[Event],
  prefix : String,
) -> Effect[Event] {
  if prefix == "" {
    return self
  }
  if self.kind == "effect.cancel_key" {
    if self.payload is Object(obj) {
      if obj.get("key") is Some(String(k)) {
        return {
          ..self,
          payload: Json::object({ "key": Json::string(prefix + ":" + k) }),
        }
      }
    }
    return self
  }
  let cancel_key = match self.cancel_key {
    Some(k) => Some(prefix + ":" + k)
    None => None
  }
  let next_effect = match self.next_effect {
    Some(next) =>
      Some(fn(res) {
        match next(res) {
          Some(follow) => Some(follow.prefix_key(prefix))
          None => None
        }
      })
    None => None
  }
  { ..self, cancel_key, next_effect, }
}

///|
pub(all) struct EffectRequest {
  id : Int32
  kind : String
  payload : Json
  expects_result : Bool
}

///|
pub(all) struct PendingEffectInfo {
  id : Int32
  kind : String
  payload : Json
}

///|
pub(all) struct UpdateResult[Model, Event] {
  model : Model
  effects : Array[Effect[Event]]
}

///|
pub fn[M1, M2, E1, E2] UpdateResult::map(
  self : UpdateResult[M1, E1],
  map_model : (M1) -> M2,
  map_event : (E1) -> E2,
) -> UpdateResult[M2, E2] {
  {
    model: map_model(self.model),
    effects: self.effects.map(fn(eff) { eff.map(map_event) }),
  }
}

///|
pub fn[Model, Event] UpdateResult::and_effect(
  self : UpdateResult[Model, Event],
  eff : Effect[Event],
) -> UpdateResult[Model, Event] {
  let effects = self.effects.copy()
  effects.push(eff)
  { model: self.model, effects, }
}

///|
pub fn[Model, Event] UpdateResult::and_effects(
  self : UpdateResult[Model, Event],
  effs : Array[Effect[Event]],
) -> UpdateResult[Model, Event] {
  let effects = self.effects.copy()
  for eff in effs {
    effects.push(eff)
  }
  { model: self.model, effects, }
}

///|
pub fn[Model, Event] UpdateResult::and_then(
  self : UpdateResult[Model, Event],
  f : (Model) -> UpdateResult[Model, Event],
) -> UpdateResult[Model, Event] {
  let next = f(self.model)
  self.and_effects_onto(next.model, next.effects)
}

///|
fn[Model, Event] UpdateResult::and_effects_onto(
  self : UpdateResult[Model, Event],
  next_model : Model,
  extra : Array[Effect[Event]],
) -> UpdateResult[Model, Event] {
  let effects = self.effects.copy()
  for eff in extra {
    effects.push(eff)
  }
  { model: next_model, effects, }
}

///|
pub fn[Model, Event] UpdateResult::when(
  self : UpdateResult[Model, Event],
  cond : Bool,
  f : (Model) -> UpdateResult[Model, Event],
) -> UpdateResult[Model, Event] {
  if cond {
    self.and_then(f)
  } else {
    self
  }
}

///|
pub fn[M1, M2, Event] UpdateResult::map_model(
  self : UpdateResult[M1, Event],
  f : (M1) -> M2,
) -> UpdateResult[M2, Event] {
  { model: f(self.model), effects: self.effects, }
}

///|
pub fn[Model, E1, E2] UpdateResult::map_event(
  self : UpdateResult[Model, E1],
  f : (E1) -> E2,
) -> UpdateResult[Model, E2] {
  { model: self.model, effects: self.effects.map(fn(eff) { eff.map(f) }), }
}

///|
pub fn[Parent, Child, ParentEvent, ChildEvent] scope_update(
  parent : Parent,
  get_child : (Parent) -> Child,
  set_child : (Parent, Child) -> Parent,
  child_update : (ChildEvent, Child) -> UpdateResult[Child, ChildEvent],
  child_event : ChildEvent,
  lift_event : (ChildEvent) -> ParentEvent,
  key_prefix~ : String = "",
) -> UpdateResult[Parent, ParentEvent] {
  let child_res = child_update(child_event, get_child(parent))
  {
    model: set_child(parent, child_res.model),
    effects: child_res.effects.map(fn(eff) {
      eff.prefix_key(key_prefix).map(lift_event)
    }),
  }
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
  {
    kind,
    payload,
    on_result,
    cancel_key: None,
    timeout: None,
    next_effect: None,
  }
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
    cancel_key: None,
    timeout: None,
    next_effect: None,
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
    cancel_key: None,
    timeout: None,
    next_effect: None,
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
    cancel_key: None,
    timeout: None,
    next_effect: None,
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
    cancel_key: None,
    timeout: None,
    next_effect: None,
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
    cancel_key: None,
    timeout: None,
    next_effect: None,
  }
}

///|
pub fn[Event] effect_http(
  http_method : String,
  url : String,
  headers~ : Map[String, String] = Map([]),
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
    cancel_key: None,
    timeout: None,
    next_effect: None,
  }
}

///|
pub fn[Event] effect_ws_send(
  sub_key : String,
  message : Json,
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  {
    kind: "ws.send",
    payload: Json::object({ "key": Json::string(sub_key), "message": message }),
    on_result,
    cancel_key: None,
    timeout: None,
    next_effect: None,
  }
}

///|
pub fn[Event] effect_db_query(
  sql : String,
  params~ : Array[Json] = [],
  on_result : (Json) -> Event?,
) -> Effect[Event] {
  {
    kind: "db.query",
    payload: Json::object({
      "sql": Json::string(sql),
      "params": Json::array(params),
    }),
    on_result: Some(on_result),
    cancel_key: None,
    timeout: None,
    next_effect: None,
  }
}

///|
pub fn[Event] effect_db_exec(
  sql : String,
  params~ : Array[Json] = [],
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  {
    kind: "db.exec",
    payload: Json::object({
      "sql": Json::string(sql),
      "params": Json::array(params),
    }),
    on_result,
    cancel_key: None,
    timeout: None,
    next_effect: None,
  }
}

///|
pub(all) struct DbStatement {
  sql : String
  params : Array[Json]
}

///|
pub fn db_stmt(sql : String, params~ : Array[Json] = []) -> DbStatement {
  { sql, params, }
}

///|
fn DbStatement::to_json_value(self : DbStatement) -> Json {
  Json::object({
    "sql": Json::string(self.sql),
    "params": Json::array(self.params),
  })
}

///|
pub(all) struct DbMigration {
  version : Int32
  statements : Array[DbStatement]
}

///|
pub fn db_migration(
  version : Int32,
  statements : Array[DbStatement],
) -> DbMigration {
  { version, statements, }
}

///|
pub fn[Event] effect_db_batch(
  statements : Array[DbStatement],
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  {
    kind: "db.batch",
    payload: Json::object({
      "statements": Json::array(statements.map(fn(s) { s.to_json_value() })),
    }),
    on_result,
    cancel_key: None,
    timeout: None,
    next_effect: None,
  }
}

///|
pub fn[Event] effect_db_migrate(
  migrations : Array[DbMigration],
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  let sorted = migrations.copy()
  sorted.sort_by(fn(a, b) { a.version.compare(b.version) })
  {
    kind: "db.migrate",
    payload: Json::object({
      "migrations": Json::array(
        sorted.map(fn(m) {
          Json::object({
            "version": Json::number(m.version.to_double()),
            "statements": Json::array(
              m.statements.map(fn(s) { s.to_json_value() }),
            ),
          })
        }),
      ),
    }),
    on_result,
    cancel_key: None,
    timeout: None,
    next_effect: None,
  }
}

///|
pub fn[Event] effect_file_stat(
  path : String,
  on_result : (Json) -> Event?,
) -> Effect[Event] {
  {
    kind: "file.stat",
    payload: Json::object({ "path": Json::string(path) }),
    on_result: Some(on_result),
    cancel_key: None,
    timeout: None,
    next_effect: None,
  }
}

///|
pub fn[Event] effect_file_delete(
  path : String,
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  {
    kind: "file.delete",
    payload: Json::object({ "path": Json::string(path) }),
    on_result,
    cancel_key: None,
    timeout: None,
    next_effect: None,
  }
}

///|
pub fn[Event] effect_file_copy(
  src : String,
  dst : String,
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  {
    kind: "file.copy",
    payload: Json::object({ "src": Json::string(src), "dst": Json::string(dst) }),
    on_result,
    cancel_key: None,
    timeout: None,
    next_effect: None,
  }
}

///|
pub fn[Event] effect_http_upload(
  url : String,
  file_path : String,
  http_method~ : String = "POST",
  field_name~ : String = "file",
  headers~ : Map[String, String] = Map([]),
  on_result : (Json) -> Event?,
) -> Effect[Event] {
  let headers_obj : Map[String, Json] = Map([])
  for k, v in headers {
    headers_obj[k] = Json::string(v)
  }
  {
    kind: "http.upload",
    payload: Json::object({
      "method": Json::string(http_method),
      "url": Json::string(url),
      "file_path": Json::string(file_path),
      "field_name": Json::string(field_name),
      "headers": Json::object(headers_obj),
    }),
    on_result: Some(on_result),
    cancel_key: None,
    timeout: None,
    next_effect: None,
  }
}

///|
pub fn[Event] effect_http_download(
  url : String,
  dest_path : String,
  headers~ : Map[String, String] = Map([]),
  on_result : (Json) -> Event?,
) -> Effect[Event] {
  let headers_obj : Map[String, Json] = Map([])
  for k, v in headers {
    headers_obj[k] = Json::string(v)
  }
  {
    kind: "http.download",
    payload: Json::object({
      "url": Json::string(url),
      "dest_path": Json::string(dest_path),
      "headers": Json::object(headers_obj),
    }),
    on_result: Some(on_result),
    cancel_key: None,
    timeout: None,
    next_effect: None,
  }
}

///|
pub fn[Event] effect_haptic(style : String) -> Effect[Event] {
  {
    kind: "haptic.impact",
    payload: Json::object({ "style": Json::string(style) }),
    on_result: None,
    cancel_key: None,
    timeout: None,
    next_effect: None,
  }
}

///|
pub fn[Event] effect_cancel(effect_id : Int32) -> Effect[Event] {
  {
    kind: "effect.cancel",
    payload: Json::object({ "id": Json::number(effect_id.to_double()) }),
    on_result: None,
    cancel_key: None,
    timeout: None,
    next_effect: None,
  }
}

///|
pub fn[Event] effect_cancel_key(key : String) -> Effect[Event] {
  {
    kind: "effect.cancel_key",
    payload: Json::object({ "key": Json::string(key) }),
    on_result: None,
    cancel_key: None,
    timeout: None,
    next_effect: None,
  }
}

///|
pub fn[Event] effect_debounce(
  key : String,
  ms : Int32,
  on_fire : () -> Event?,
) -> Effect[Event] {
  effect_timer_after(ms, fn(_) { on_fire() }).with_key(key)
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
