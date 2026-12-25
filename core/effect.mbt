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
  {
    kind: self.kind,
    payload: self.payload,
    on_result: self.on_result.map(m => json => m(json).map(f)),
    cancel_key: self.cancel_key,
    timeout: self.timeout.map(t => (t.0, () => (t.1)().map(f))),
    next_effect: self.next_effect.map(next => {
      res => next(res).map(e => e.map(f))
    }),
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
  let cancel_key = self.cancel_key.map(k => prefix + ":" + k)
  let next_effect = self.next_effect.map(next => {
    res => next(res).map(f => f.prefix_key(prefix))
  })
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
fn headers_to_json(headers : Map[String, String]) -> Json {
  let obj : Map[String, Json] = Map([])
  for k, v in headers {
    obj[k] = Json::string(v)
  }
  Json::object(obj)
}

///|
pub fn[Event] effect_storage_get(
  key : String,
  on_result : (Json) -> Event?,
) -> Effect[Event] {
  effect("storage.get", { "key": Json(key) }, on_result=Some(on_result))
}

///|
pub fn[Event] effect_storage_set(
  key : String,
  value : String,
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  effect("storage.set", { "key": Json(key), "value": Json(value) }, on_result~)
}

///|
pub fn[Event] effect_storage_remove(
  key : String,
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  effect("storage.remove", { "key": Json(key) }, on_result~)
}

///|
pub fn[Event] effect_timer_after(
  ms : Int32,
  on_result : (Json) -> Event?,
) -> Effect[Event] {
  effect(
    "timer.after",
    { "ms": Json(ms.to_double()) },
    on_result=Some(on_result),
  )
}

///|
pub fn[Event] effect_clipboard_write(
  text : String,
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  effect("clipboard.write", { "text": Json(text) }, on_result~)
}

///|
pub fn[Event] effect_http(
  http_method : String,
  url : String,
  headers~ : Map[String, String] = Map([]),
  body~ : String? = None,
  on_result : (Json) -> Event?,
) -> Effect[Event] {
  let payload : Map[String, Json] = {
    "method": Json(http_method),
    "url": Json(url),
    "headers": headers_to_json(headers),
  }
  if body is Some(b) {
    payload["body"] = Json(b)
  }
  effect("http.request", Json::object(payload), on_result=Some(on_result))
}

///|
pub fn[Event] effect_ws_send(
  sub_key : String,
  message : Json,
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  effect("ws.send", { "key": Json(sub_key), "message": message }, on_result~)
}

///|
pub fn[Event] effect_db_query(
  sql : String,
  params~ : Array[Json] = [],
  on_result : (Json) -> Event?,
) -> Effect[Event] {
  effect(
    "db.query",
    { "sql": Json(sql), "params": Json::array(params) },
    on_result=Some(on_result),
  )
}

///|
pub fn[Event] effect_db_exec(
  sql : String,
  params~ : Array[Json] = [],
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  effect(
    "db.exec",
    { "sql": Json(sql), "params": Json::array(params) },
    on_result~,
  )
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
  { "sql": Json(self.sql), "params": Json::array(self.params) }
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
  effect(
    "db.batch",
    { "statements": Json::array(statements.map(s => s.to_json_value())) },
    on_result~,
  )
}

///|
pub fn[Event] effect_db_migrate(
  migrations : Array[DbMigration],
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  let sorted = migrations.copy()
  sorted.sort_by((a, b) => a.version.compare(b.version))
  effect(
    "db.migrate",
    {
      "migrations": Json::array(
        sorted.map(m => {
          "version": Json(m.version.to_double()),
          "statements": Json::array(m.statements.map(s => s.to_json_value())),
        }),
      ),
    },
    on_result~,
  )
}

///|
pub fn[Event] effect_file_stat(
  path : String,
  on_result : (Json) -> Event?,
) -> Effect[Event] {
  effect("file.stat", { "path": Json(path) }, on_result=Some(on_result))
}

///|
pub fn[Event] effect_file_delete(
  path : String,
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  effect("file.delete", { "path": Json(path) }, on_result~)
}

///|
pub fn[Event] effect_file_copy(
  src : String,
  dst : String,
  on_result~ : ((Json) -> Event?)? = None,
) -> Effect[Event] {
  effect("file.copy", { "src": Json(src), "dst": Json(dst) }, on_result~)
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
  effect(
    "http.upload",
    {
      "method": Json(http_method),
      "url": Json(url),
      "file_path": Json(file_path),
      "field_name": Json(field_name),
      "headers": headers_to_json(headers),
    },
    on_result=Some(on_result),
  )
}

///|
pub fn[Event] effect_http_download(
  url : String,
  dest_path : String,
  headers~ : Map[String, String] = Map([]),
  on_result : (Json) -> Event?,
) -> Effect[Event] {
  effect(
    "http.download",
    {
      "url": Json(url),
      "dest_path": Json(dest_path),
      "headers": headers_to_json(headers),
    },
    on_result=Some(on_result),
  )
}

///|
pub fn[Event] effect_haptic(style : String) -> Effect[Event] {
  effect("haptic.impact", { "style": Json(style) })
}

///|
pub fn[Event] effect_cancel(effect_id : Int32) -> Effect[Event] {
  effect("effect.cancel", { "id": Json(effect_id.to_double()) })
}

///|
pub fn[Event] effect_cancel_key(key : String) -> Effect[Event] {
  effect("effect.cancel_key", { "key": Json(key) })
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
